import AVFoundation
import CoreVideo
import Foundation

/// A shot change inside a source file: where the new shot starts, in source seconds.
struct SceneCut: Codable, Sendable, Equatable {
    enum Transition: String, Codable, Sendable { case cut, dissolve }
    let seconds: Double
    let transition: Transition
    let confidence: Double
}

struct SceneAnalysis: Codable, Sendable, Equatable {
    let cuts: [SceneCut]
    let duration: Double
}

/// On-device shot detection from frame-to-frame color histogram differences, cached per source file.
enum SceneDetector {
    enum DetectError: Error, LocalizedError {
        case noVideoTrack
        case readFailed(String)

        var errorDescription: String? {
            switch self {
            case .noVideoTrack: "The file has no video track."
            case .readFailed(let reason): "Couldn't decode the video: \(reason)"
            }
        }
    }

    struct Parameters: Sendable {
        /// Half the L1 histogram distance (0…1) a single frame step needs to count as a hard cut.
        var cutThreshold = 0.3
        /// Distance between the ends of a gradual change that counts as a dissolve.
        var dissolveThreshold = 0.4
        var minimumShotSeconds = 0.4
        var dissolveSeconds = 0.6
    }

    static let binsPerChannel = 4
    static let analysisWidth = 96

    // MARK: - Pure detection

    /// Normalized RGB histogram of a BGRA buffer, sampling every other pixel.
    static func histogram(bgra base: UnsafePointer<UInt8>, width: Int, height: Int, bytesPerRow: Int) -> [Float] {
        let bins = binsPerChannel
        var counts = [Float](repeating: 0, count: bins * bins * bins)
        var total: Float = 0
        for y in stride(from: 0, to: height, by: 2) {
            let row = base + y * bytesPerRow
            for x in stride(from: 0, to: width, by: 2) {
                let p = row + x * 4
                let b = Int(p[0]) * bins / 256, g = Int(p[1]) * bins / 256, r = Int(p[2]) * bins / 256
                counts[(r * bins + g) * bins + b] += 1
                total += 1
            }
        }
        guard total > 0 else { return counts }
        return counts.map { $0 / total }
    }

    static func distance(_ a: [Float], _ b: [Float]) -> Double {
        guard a.count == b.count else { return 1 }
        var sum: Float = 0
        for i in a.indices { sum += abs(a[i] - b[i]) }
        return Double(sum) / 2
    }

    /// Cuts from per-frame histograms at `times` (seconds, ascending).
    static func cuts(histograms: [[Float]], times: [Double], parameters: Parameters = .init()) -> [SceneCut] {
        guard histograms.count >= 2, histograms.count == times.count else { return [] }
        let steps = (1..<histograms.count).map { distance(histograms[$0 - 1], histograms[$0]) }
        let frameSeconds = max(1e-3, (times.last! - times.first!) / Double(max(1, times.count - 1)))
        var found: [SceneCut] = []

        func accept(_ cut: SceneCut) {
            if let last = found.last, cut.seconds - last.seconds < parameters.minimumShotSeconds {
                if cut.confidence > last.confidence { found[found.count - 1] = cut }
                return
            }
            found.append(cut)
        }

        let window = 8
        for (index, step) in steps.enumerated() where step >= parameters.cutThreshold {
            let neighbors = steps[max(0, index - window)..<min(steps.count, index + window + 1)]
                .enumerated().filter { $0.offset + max(0, index - window) != index }.map(\.element).sorted()
            let median = neighbors.isEmpty ? 0 : neighbors[neighbors.count / 2]
            guard step >= 2.5 * median + 0.05 else { continue }
            let confidence = min(1, 0.5 + 0.5 * (step - parameters.cutThreshold) / max(1e-6, 1 - parameters.cutThreshold))
            accept(SceneCut(seconds: times[index + 1], transition: .cut, confidence: confidence))
        }

        let span = max(3, Int((parameters.dissolveSeconds / frameSeconds).rounded()))
        var index = 0
        while index + span < histograms.count {
            let gradual = steps[index..<(index + span)]
            let endToEnd = distance(histograms[index], histograms[index + span])
            let isGradual = (gradual.max() ?? 0) < parameters.cutThreshold
                && endToEnd >= parameters.dissolveThreshold
                && gradual.filter { $0 > 0.01 }.count >= span * 2 / 3
            if isGradual {
                // Grow to the whole gradual run so one dissolve reports once, at its middle.
                var first = index
                while first > 0, steps[first - 1] > 0.01, steps[first - 1] < parameters.cutThreshold { first -= 1 }
                var last = index + span - 1
                while last + 1 < steps.count, steps[last + 1] > 0.01, steps[last + 1] < parameters.cutThreshold { last += 1 }
                let middle = times[(first + last + 1) / 2]
                let nearCut = found.contains { abs($0.seconds - middle) < parameters.minimumShotSeconds }
                if !nearCut {
                    let change = distance(histograms[first], histograms[last + 1])
                    accept(SceneCut(seconds: middle, transition: .dissolve, confidence: min(1, change / 0.8)))
                }
                index = last + 1
            } else {
                index += 1
            }
        }
        return found.sorted { $0.seconds < $1.seconds }
    }

    // MARK: - Decoding and caching

    static let cache = DiskCache(named: "SceneAnalysis")
    private static let pipelineGate = AsyncSemaphore(value: 1)

    @concurrent
    static func analysis(for sourceURL: URL, mediaRef: String) async throws -> SceneAnalysis {
        let fileTag = DiskCache.sizeMtimeTag(for: sourceURL)
        let cacheURL = cache.directory.appendingPathComponent("\(mediaRef)_\(fileTag)_scenes.json")
        if let data = try? Data(contentsOf: cacheURL),
           let cached = try? JSONDecoder().decode(SceneAnalysis.self, from: data) {
            return cached
        }
        try await pipelineGate.wait()
        defer { Task { await pipelineGate.signal() } }
        let analysis = try await detect(in: sourceURL)
        let fm = FileManager.default
        if let stale = try? fm.contentsOfDirectory(at: cache.directory, includingPropertiesForKeys: nil) {
            for entry in stale where entry.lastPathComponent.hasPrefix("\(mediaRef)_") { try? fm.removeItem(at: entry) }
        }
        if let data = try? JSONEncoder().encode(analysis) { try? data.write(to: cacheURL, options: .atomic) }
        return analysis
    }

    @concurrent
    static func detect(in url: URL, parameters: Parameters = .init()) async throws -> SceneAnalysis {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw DetectError.noVideoTrack }
        let duration = try await asset.load(.duration).seconds
        let natural = try await track.load(.naturalSize)
        let width = analysisWidth
        let height = max(2, Int((Double(width) * Double(abs(natural.height)) / Double(max(1, abs(natural.width)))).rounded()))

        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
        ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        guard reader.startReading() else {
            throw DetectError.readFailed(reader.error?.localizedDescription ?? "reader did not start")
        }
        var histograms: [[Float]] = []
        var times: [Double] = []
        while let sample = output.copyNextSampleBuffer() {
            if Task.isCancelled {
                reader.cancelReading()
                throw CancellationError()
            }
            guard let buffer = CMSampleBufferGetImageBuffer(sample) else { continue }
            CVPixelBufferLockBaseAddress(buffer, .readOnly)
            if let base = CVPixelBufferGetBaseAddress(buffer) {
                histograms.append(histogram(
                    bgra: base.assumingMemoryBound(to: UInt8.self),
                    width: CVPixelBufferGetWidth(buffer),
                    height: CVPixelBufferGetHeight(buffer),
                    bytesPerRow: CVPixelBufferGetBytesPerRow(buffer)
                ))
                times.append(CMSampleBufferGetPresentationTimeStamp(sample).seconds)
            }
            CVPixelBufferUnlockBaseAddress(buffer, .readOnly)
        }
        if reader.status == .failed {
            throw DetectError.readFailed(reader.error?.localizedDescription ?? "unknown")
        }
        return SceneAnalysis(cuts: cuts(histograms: histograms, times: times, parameters: parameters), duration: duration)
    }
}
