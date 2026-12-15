import AVFoundation
import CoreVideo
import Foundation

/// Per-frame 8-bit subject masks keyed by source presentation time; the editable source of a mask version.
struct MagicMaskFrames: Sendable {
    struct Frame: Sendable {
        /// lz4-compressed `width × height` bytes, row 0 at the top.
        var compressed: Data
        /// Normalized centroid of the covered area, nil when empty.
        var centroid: MaskPoint?
        var coverage: Double
    }

    enum FormatError: Error { case malformed, decompressionFailed }

    let width: Int
    let height: Int
    let timescale: CMTimeScale
    /// A still image: one frame that holds for the whole clip.
    let isStill: Bool
    var frames: [CMTimeValue: Frame] = [:]

    init(width: Int, height: Int, timescale: CMTimeScale, isStill: Bool) {
        self.width = width
        self.height = height
        self.timescale = timescale
        self.isStill = isStill
    }

    var sortedTimes: [CMTimeValue] { frames.keys.sorted() }

    mutating func set(_ bytes: [UInt8], at time: CMTimeValue) throws {
        frames[time] = try Self.frame(bytes, width: width, height: height)
    }

    func bytes(at time: CMTimeValue) throws -> [UInt8]? {
        guard let frame = frames[time] else { return nil }
        return try Self.decompress(frame.compressed, count: width * height)
    }

    /// Nearest stored frame to `seconds`.
    func nearestTime(toSeconds seconds: Double) -> CMTimeValue? {
        let target = CMTimeValue((seconds * Double(timescale)).rounded())
        return frames.keys.min { abs($0 - target) < abs($1 - target) }
    }

    static func frame(_ bytes: [UInt8], width: Int, height: Int) throws -> Frame {
        var sum = 0.0, sx = 0.0, sy = 0.0
        let step = 4
        bytes.withUnsafeBufferPointer { p in
            for y in stride(from: 0, to: height, by: step) {
                let row = y * width
                for x in stride(from: 0, to: width, by: step) {
                    let v = Double(p[row + x]) / 255
                    guard v > 0.02 else { continue }
                    sum += v; sx += v * Double(x); sy += v * Double(y)
                }
            }
        }
        let samples = Double(((width + step - 1) / step) * ((height + step - 1) / step))
        let centroid = sum > 0 ? MaskPoint(x: sx / sum / Double(width), y: sy / sum / Double(height)) : nil
        let data = Data(bytes)
        guard let compressed = try? (data as NSData).compressed(using: .lz4) as Data else { throw FormatError.malformed }
        return Frame(compressed: compressed, centroid: centroid, coverage: sum / max(1, samples))
    }

    static func decompress(_ data: Data, count: Int) throws -> [UInt8] {
        guard let raw = try? (data as NSData).decompressed(using: .lz4) as Data, raw.count == count else {
            throw FormatError.decompressionFailed
        }
        return [UInt8](raw)
    }

    // MARK: - Sidecar file

    private struct Header: Codable {
        struct Entry: Codable { var time: Int64; var offset: Int; var length: Int; var cx: Double?; var cy: Double?; var coverage: Double }
        var width: Int
        var height: Int
        var timescale: Int32
        var isStill: Bool
        var entries: [Entry]
    }

    private static let magic = Data("MMSK".utf8)

    func encoded() throws -> Data {
        var blob = Data()
        var entries: [Header.Entry] = []
        for time in sortedTimes {
            guard let frame = frames[time] else { continue }
            entries.append(.init(time: time, offset: blob.count, length: frame.compressed.count,
                                 cx: frame.centroid?.x, cy: frame.centroid?.y, coverage: frame.coverage))
            blob.append(frame.compressed)
        }
        let header = try JSONEncoder().encode(Header(width: width, height: height, timescale: timescale, isStill: isStill, entries: entries))
        var out = Self.magic
        var length = UInt32(header.count).littleEndian
        out.append(Data(bytes: &length, count: 4))
        out.append(header)
        out.append(blob)
        return out
    }

    static func decode(_ data: Data) throws -> MagicMaskFrames {
        guard data.count >= 8, data.prefix(4) == magic else { throw FormatError.malformed }
        let length = data.subdata(in: 4..<8).withUnsafeBytes { Int(UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self))) }
        guard data.count >= 8 + length else { throw FormatError.malformed }
        let header = try JSONDecoder().decode(Header.self, from: data.subdata(in: 8..<(8 + length)))
        guard header.width > 0, header.height > 0, header.timescale > 0 else { throw FormatError.malformed }
        var result = MagicMaskFrames(width: header.width, height: header.height, timescale: header.timescale, isStill: header.isStill)
        let base = 8 + length
        for entry in header.entries {
            let start = base + entry.offset
            guard entry.offset >= 0, entry.length >= 0, start + entry.length <= data.count else { throw FormatError.malformed }
            let centroid = entry.cx.flatMap { x in entry.cy.map { MaskPoint(x: x, y: $0) } }
            result.frames[entry.time] = Frame(compressed: data.subdata(in: start..<(start + entry.length)),
                                              centroid: centroid, coverage: entry.coverage)
        }
        return result
    }

    // MARK: - Mask video

    enum WriteError: Error { case writerSetupFailed, appendFailed, empty }

    /// Grayscale HEVC in source time: frame times match the source so the composition maps it like the clip.
    func writeVideo(to url: URL) async throws {
        let times = sortedTimes
        guard !times.isEmpty else { throw WriteError.empty }
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoQualityKey: 0.92],
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
        ])
        guard writer.canAdd(input) else { throw WriteError.writerSetupFailed }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? WriteError.writerSetupFailed }
        writer.startSession(atSourceTime: .zero)

        func append(_ bytes: [UInt8]?, at time: CMTime) async throws {
            while !input.isReadyForMoreMediaData {
                try Task.checkCancellation()
                try await Task.sleep(for: .milliseconds(2))
            }
            guard let pool = adaptor.pixelBufferPool else { throw WriteError.writerSetupFailed }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
            guard let buffer else { throw WriteError.appendFailed }
            fill(buffer, with: bytes)
            guard adaptor.append(buffer, withPresentationTime: time) else { throw writer.error ?? WriteError.appendFailed }
        }

        do {
            if times[0] > 0 { try await append(nil, at: .zero) }
            for time in times {
                try Task.checkCancellation()
                try await append(try bytes(at: time), at: CMTime(value: time, timescale: timescale))
            }
        } catch {
            writer.cancelWriting()
            throw error
        }
        let last = CMTime(value: times[times.count - 1], timescale: timescale)
        input.markAsFinished()
        writer.endSession(atSourceTime: isStill ? CMTime(seconds: 1800, preferredTimescale: 600) : last + CMTime(value: 1, timescale: 60))
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? WriteError.writerSetupFailed }
    }

    private func fill(_ buffer: CVPixelBuffer, with bytes: [UInt8]?) {
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return }
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        let pixels = base.assumingMemoryBound(to: UInt32.self)
        let rowWords = rowBytes / 4
        guard let bytes else {
            for y in 0..<height { (pixels + y * rowWords).update(repeating: 0xFF00_0000, count: width) }
            return
        }
        bytes.withUnsafeBufferPointer { p in
            for y in 0..<height {
                let row = pixels + y * rowWords
                let src = y * width
                for x in 0..<width {
                    let v = UInt32(p[src + x])
                    row[x] = 0xFF00_0000 | (v << 16) | (v << 8) | v
                }
            }
        }
    }
}
