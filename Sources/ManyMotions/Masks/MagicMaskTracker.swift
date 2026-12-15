import AVFoundation
import CoreImage
import ImageIO
import Vision

/// On-device subject masks with Apple Vision, tracked frame by frame. Runs off the main actor, one job at a time.
enum MagicMaskTracker {
    struct Job: Sendable {
        var sourceURL: URL
        var isImage: Bool
        var target: SubjectMask.Target
        var pass: SubjectMask.Pass?
        var parent: MagicMaskFrames?
        var strokes: [MaskStroke]
    }

    enum TrackError: LocalizedError {
        case noVideoTrack, unreadable, nothingToTrack, noSubject

        var errorDescription: String? {
            switch self {
            case .noVideoTrack: "The source has no video track."
            case .unreadable: "The source could not be read."
            case .nothingToTrack: "Nothing to track: the range is empty."
            case .noSubject: "No subject found at that point."
            }
        }
    }

    static let maximumMaskDimension = 960
    private static let gate = AsyncSemaphore(value: 1)

    @concurrent
    static func run(_ job: Job, progress: @escaping @Sendable (Double) -> Void) async throws -> MagicMaskFrames {
        try await gate.wait()
        defer { Task { await gate.signal() } }
        try Task.checkCancellation()
        var frames: MagicMaskFrames
        if let pass = job.pass {
            frames = job.isImage
                ? try trackImage(job, pass: pass)
                : try await trackVideo(job, pass: pass, progress: progress)
        } else if let parent = job.parent {
            frames = parent
        } else {
            throw TrackError.nothingToTrack
        }
        if !job.strokes.isEmpty {
            try applyStrokes(job.strokes, to: &frames)
        }
        progress(1)
        return frames
    }

    // MARK: - Candidates

    /// Candidate masks for one frame at the mask size, row 0 at the top.
    private struct Segmenter {
        let target: SubjectMask.Target
        let pickInstances: Bool
        let width: Int
        let height: Int
        let context = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull(), .cacheIntermediates: false])
        let segmentation: VNGeneratePersonSegmentationRequest = {
            let request = VNGeneratePersonSegmentationRequest()
            request.qualityLevel = .accurate
            request.outputPixelFormat = kCVPixelFormatType_OneComponent8
            return request
        }()
        let personInstances = VNGeneratePersonInstanceMaskRequest()
        let foreground = VNGenerateForegroundInstanceMaskRequest()

        func candidates(_ buffer: CVPixelBuffer) throws -> [[UInt8]] {
            let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up)
            switch (target, pickInstances) {
            case (.person, false):
                try handler.perform([segmentation])
                guard let mask = segmentation.results?.first?.pixelBuffer else { return [] }
                return [render(mask)]
            case (.person, true):
                try handler.perform([personInstances])
                return try instanceMasks(personInstances.results?.first, handler: handler)
            case (.subject, let pick):
                try handler.perform([foreground])
                guard let observation = foreground.results?.first else { return [] }
                if pick { return try instanceMasks(observation, handler: handler) }
                let all = observation.allInstances
                guard !all.isEmpty else { return [] }
                return [render(try observation.generateScaledMaskForImage(forInstances: all, from: handler))]
            }
        }

        private func instanceMasks(_ observation: VNInstanceMaskObservation?, handler: VNImageRequestHandler) throws -> [[UInt8]] {
            guard let observation else { return [] }
            return try observation.allInstances.map {
                render(try observation.generateScaledMaskForImage(forInstances: IndexSet(integer: $0), from: handler))
            }
        }

        func render(_ mask: CVPixelBuffer) -> [UInt8] {
            MagicMaskTracker.rasterize(mask, width: width, height: height, context: context)
        }
    }

    /// Follows selected instances by overlap with their previous masks.
    private struct InstanceTracker {
        var previous: [[UInt8]] = []
        var smoothed: [UInt8]?

        static func union(_ masks: [[UInt8]], count: Int) -> [UInt8] {
            guard masks.count != 1 else { return masks[0] }
            var out = [UInt8](repeating: 0, count: count)
            out.withUnsafeMutableBufferPointer { o in
                for mask in masks {
                    mask.withUnsafeBufferPointer { m in
                        for i in 0..<min(count, m.count) where m[i] > o[i] { o[i] = m[i] }
                    }
                }
            }
            return out
        }

        static func overlap(_ a: [UInt8], _ b: [UInt8]) -> Double {
            var inter = 0, uni = 0
            a.withUnsafeBufferPointer { pa in
                b.withUnsafeBufferPointer { pb in
                    for i in stride(from: 0, to: min(pa.count, pb.count), by: 7) {
                        let x = pa[i] > 127, y = pb[i] > 127
                        if x && y { inter += 1 }
                        if x || y { uni += 1 }
                    }
                }
            }
            return uni == 0 ? 0 : Double(inter) / Double(uni)
        }

        static func pick(_ candidates: [[UInt8]], at points: [MaskPoint], width: Int, height: Int) -> [[UInt8]] {
            var picked: [Int] = []
            for point in points {
                let x = min(width - 1, max(0, Int(point.x * Double(width))))
                let y = min(height - 1, max(0, Int(point.y * Double(height))))
                var best: (index: Int, score: Int)?
                for (index, mask) in candidates.enumerated() {
                    // Strongest coverage in a small neighborhood, so a click near an edge still lands.
                    var score = 0
                    for dy in stride(from: -6, through: 6, by: 3) {
                        for dx in stride(from: -6, through: 6, by: 3) {
                            let px = min(width - 1, max(0, x + dx)), py = min(height - 1, max(0, y + dy))
                            score += Int(mask[py * width + px])
                        }
                    }
                    if score > (best?.score ?? 0) { best = (index, score) }
                }
                if let best, !picked.contains(best.index) { picked.append(best.index) }
            }
            return picked.map { candidates[$0] }
        }

        mutating func step(_ candidates: [[UInt8]], count: Int) -> [UInt8] {
            var next: [[UInt8]] = []
            var used = Set<Int>()
            for prev in previous {
                var best: (index: Int, score: Double)?
                for (index, candidate) in candidates.enumerated() where !used.contains(index) {
                    let score = Self.overlap(prev, candidate)
                    if score > max(0.12, best?.score ?? 0) { best = (index, score) }
                }
                if let best {
                    used.insert(best.index)
                    next.append(candidates[best.index])
                } else {
                    next.append(prev)
                }
            }
            if !next.isEmpty { previous = next }
            return smooth(Self.union(next.isEmpty ? [] : next, count: count))
        }

        mutating func smooth(_ current: [UInt8]) -> [UInt8] {
            defer { smoothed = current }
            guard let smoothed, smoothed.count == current.count else { return current }
            var out = current
            out.withUnsafeMutableBufferPointer { o in
                smoothed.withUnsafeBufferPointer { p in
                    for i in 0..<o.count { o[i] = UInt8((UInt16(o[i]) * 7 + UInt16(p[i]) * 3) / 10) }
                }
            }
            return out
        }
    }

    // MARK: - Video

    private static func trackVideo(_ job: Job, pass: SubjectMask.Pass, progress: @escaping @Sendable (Double) -> Void) async throws -> MagicMaskFrames {
        let asset = AVURLAsset(url: job.sourceURL)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw TrackError.noVideoTrack }
        let (naturalSize, timescale, frameRate, preferred) = try await track.load(
            .naturalSize, .naturalTimeScale, .nominalFrameRate, .preferredTransform)
        let rawW = abs(naturalSize.width), rawH = abs(naturalSize.height)
        guard rawW >= 2, rawH >= 2 else { throw TrackError.unreadable }
        let size = maskSize(width: rawW, height: rawH)
        var frames = job.parent.flatMap { $0.width == size.width && $0.height == size.height ? $0 : nil }
            ?? MagicMaskFrames(width: size.width, height: size.height, timescale: timescale, isStill: false)

        let start = pass.direction == .forward ? pass.seedSeconds : pass.startSeconds
        let end = pass.direction == .backward ? pass.seedSeconds + 0.5 / Double(max(1, frameRate)) : pass.endSeconds
        guard end > start else { throw TrackError.nothingToTrack }
        let points = pass.points.map { rawPoint($0, preferred: preferred, natural: naturalSize) }
        let segmenter = Segmenter(target: job.target, pickInstances: !points.isEmpty, width: size.width, height: size.height)

        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600),
                                       end: CMTime(seconds: end, preferredTimescale: 600))
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw TrackError.unreadable }
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? TrackError.unreadable }
        defer { if reader.status == .reading { reader.cancelReading() } }

        let expected = max(1.0, (end - start) * Double(max(1, frameRate)))
        let seedValue = CMTimeValue((pass.seedSeconds * Double(timescale)).rounded())
        let count = size.width * size.height
        var tracker = InstanceTracker()
        var seeded = false
        var before: [(time: CMTimeValue, candidates: [Data])] = []
        var processed = 0.0
        var lastReported = -1.0

        while let sample = output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            guard let buffer = CMSampleBufferGetImageBuffer(sample) else { continue }
            let time = CMSampleBufferGetPresentationTimeStamp(sample).convertScale(timescale, method: .roundHalfAwayFromZero).value
            let candidates = try autoreleasepool { try segmenter.candidates(buffer) }
            if points.isEmpty {
                try frames.set(tracker.smooth(InstanceTracker.union(candidates, count: count)), at: time)
            } else if !seeded && time + CMTimeValue(timescale) / 120 < seedValue {
                before.append((time, try candidates.map { try compress($0) }))
            } else {
                if !seeded {
                    tracker.previous = InstanceTracker.pick(candidates, at: points, width: size.width, height: size.height)
                    guard !tracker.previous.isEmpty else { throw TrackError.noSubject }
                    seeded = true
                    try frames.set(tracker.smooth(InstanceTracker.union(tracker.previous, count: count)), at: time)
                } else {
                    try frames.set(tracker.step(candidates, count: count), at: time)
                }
            }
            processed += 1
            let fraction = min(0.99, processed / expected)
            if fraction - lastReported >= 0.01 { lastReported = fraction; progress(fraction) }
        }
        guard reader.status != .failed else { throw reader.error ?? TrackError.unreadable }

        if !points.isEmpty, !before.isEmpty {
            // Walk back from the seed using the candidates collected on the way in.
            if !seeded, let last = before.popLast() {
                let candidates = try last.candidates.map { try MagicMaskFrames.decompress($0, count: count) }
                tracker.previous = InstanceTracker.pick(candidates, at: points, width: size.width, height: size.height)
                guard !tracker.previous.isEmpty else { throw TrackError.noSubject }
                try frames.set(InstanceTracker.union(tracker.previous, count: count), at: last.time)
            }
            let seedMasks = tracker.previous
            tracker = InstanceTracker(previous: seedMasks)
            for entry in before.reversed() {
                try Task.checkCancellation()
                let candidates = try entry.candidates.map { try MagicMaskFrames.decompress($0, count: count) }
                try frames.set(tracker.step(candidates, count: count), at: entry.time)
            }
        }
        guard !frames.frames.isEmpty else { throw TrackError.nothingToTrack }
        return frames
    }

    // MARK: - Image

    private static func trackImage(_ job: Job, pass: SubjectMask.Pass) throws -> MagicMaskFrames {
        guard let source = CGImageSourceCreateWithURL(job.sourceURL as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw TrackError.unreadable }
        let size = maskSize(width: CGFloat(image.width), height: CGFloat(image.height))
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, image.width, image.height, kCVPixelFormatType_32BGRA,
                            [kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()] as CFDictionary, &buffer)
        guard let buffer else { throw TrackError.unreadable }
        CIContext().render(CIImage(cgImage: image), to: buffer)
        let points = pass.points
        let segmenter = Segmenter(target: job.target, pickInstances: !points.isEmpty, width: size.width, height: size.height)
        let candidates = try segmenter.candidates(buffer)
        let chosen = points.isEmpty ? candidates : InstanceTracker.pick(candidates, at: points, width: size.width, height: size.height)
        guard !chosen.isEmpty else { throw TrackError.noSubject }
        var frames = MagicMaskFrames(width: size.width, height: size.height, timescale: 600, isStill: true)
        try frames.set(InstanceTracker.union(chosen, count: size.width * size.height), at: 0)
        return frames
    }

    /// Scales a Vision mask to `width × height` bytes, top row first like the source buffers.
    static func rasterize(_ mask: CVPixelBuffer, width: Int, height: Int, context: CIContext) -> [UInt8] {
        let image = CIImage(cvPixelBuffer: mask)
        let sx = CGFloat(width) / image.extent.width, sy = CGFloat(height) / image.extent.height
        let scaled = image.transformed(by: CGAffineTransform(scaleX: sx, y: sy))
        var out = [UInt8](repeating: 0, count: width * height)
        context.render(scaled, toBitmap: &out, rowBytes: width, bounds: CGRect(x: 0, y: 0, width: width, height: height),
                       format: .R8, colorSpace: nil)
        return out
    }

    // MARK: - Hover preview

    struct PreviewCandidate: Sendable {
        let target: SubjectMask.Target
        let width: Int
        let height: Int
        /// Coverage bytes in the displayed frame, row 0 at the top.
        let bytes: [UInt8]

        func contains(_ point: MaskPoint) -> Bool {
            let x = min(width - 1, max(0, Int(point.x * Double(width))))
            let y = min(height - 1, max(0, Int(point.y * Double(height))))
            return bytes[y * width + x] > 127
        }
    }

    /// People and foreground objects in one displayed frame, people first, for hover hit-testing.
    @concurrent
    static func previewCandidates(sourceURL: URL, isImage: Bool, seconds: Double) async throws -> [PreviewCandidate] {
        try await gate.wait()
        defer { Task { await gate.signal() } }
        let image: CGImage
        if isImage {
            guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
                  let decoded = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw TrackError.unreadable }
            image = decoded
        } else {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: sourceURL))
            generator.appliesPreferredTrackTransform = true
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero
            generator.maximumSize = CGSize(width: 1024, height: 1024)
            image = try await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image
        }
        try Task.checkCancellation()
        let size = maskSize(width: CGFloat(image.width), height: CGFloat(image.height))
        let scale = min(1, 480 / CGFloat(max(size.width, size.height)))
        let w = max(2, Int(CGFloat(size.width) * scale)), h = max(2, Int(CGFloat(size.height) * scale))
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, image.width, image.height, kCVPixelFormatType_32BGRA,
                            [kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()] as CFDictionary, &buffer)
        guard let buffer else { throw TrackError.unreadable }
        CIContext().render(CIImage(cgImage: image), to: buffer)
        let people = try Segmenter(target: .person, pickInstances: true, width: w, height: h).candidates(buffer)
        let objects = try Segmenter(target: .subject, pickInstances: true, width: w, height: h).candidates(buffer)
        return people.map { PreviewCandidate(target: .person, width: w, height: h, bytes: $0) }
            + objects.map { PreviewCandidate(target: .subject, width: w, height: h, bytes: $0) }
    }

    // MARK: - Brush

    /// Strokes follow the subject: each frame shifts a stroke by the centroid motion since the painted frame.
    static func applyStrokes(_ strokes: [MaskStroke], to frames: inout MagicMaskFrames) throws {
        let w = frames.width, h = frames.height
        // Anchor on the tracked centroids, not ones already shifted by earlier strokes.
        let centroids = frames.frames.mapValues(\.centroid)
        let anchors = strokes.map { stroke in frames.nearestTime(toSeconds: stroke.sourceSeconds).flatMap { centroids[$0] ?? nil } }
        for time in frames.sortedTimes {
            try Task.checkCancellation()
            guard var bytes = try frames.bytes(at: time) else { continue }
            let here = centroids[time] ?? nil
            bytes.withUnsafeMutableBytes { raw in
                guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
                ctx.setLineCap(.round)
                ctx.setLineJoin(.round)
                for (stroke, anchor) in zip(strokes, anchors) {
                    let dx = (here?.x ?? 0) - (anchor?.x ?? here?.x ?? 0)
                    let dy = (here?.y ?? 0) - (anchor?.y ?? here?.y ?? 0)
                    let mapped = stroke.points.map { CGPoint(x: ($0.x + dx) * Double(w), y: Double(h) - ($0.y + dy) * Double(h)) }
                    guard let first = mapped.first else { continue }
                    ctx.setStrokeColor(gray: stroke.erase ? 0 : 1, alpha: 1)
                    ctx.setLineWidth(max(1, stroke.radius * 2 * Double(h)))
                    ctx.beginPath()
                    ctx.move(to: first)
                    for point in mapped.dropFirst() { ctx.addLine(to: point) }
                    if mapped.count == 1 { ctx.addLine(to: first) }
                    ctx.strokePath()
                }
            }
            try frames.set(bytes, at: time)
        }
    }

    // MARK: - Helpers

    static func maskSize(width: CGFloat, height: CGFloat) -> (width: Int, height: Int) {
        let scale = min(1, CGFloat(maximumMaskDimension) / max(width, height))
        func even(_ v: CGFloat) -> Int { max(2, Int((v * scale).rounded()) / 2 * 2) }
        return (even(width), even(height))
    }

    /// Displayed-frame normalized point → raw buffer normalized point through the inverse preferred transform.
    private static func rawPoint(_ p: MaskPoint, preferred: CGAffineTransform, natural: CGSize) -> MaskPoint {
        guard !preferred.isIdentity else { return p }
        let raw = CGRect(origin: .zero, size: CGSize(width: abs(natural.width), height: abs(natural.height)))
        let box = raw.applying(preferred)
        let toDisplay = preferred.concatenating(CGAffineTransform(translationX: -box.minX, y: -box.minY))
        let mapped = CGPoint(x: p.x * abs(box.width), y: p.y * abs(box.height)).applying(toDisplay.inverted())
        return MaskPoint(x: min(1, max(0, mapped.x / raw.width)), y: min(1, max(0, mapped.y / raw.height)))
    }

    private static func compress(_ bytes: [UInt8]) throws -> Data {
        guard let data = try? (Data(bytes) as NSData).compressed(using: .lz4) as Data else { throw MagicMaskFrames.FormatError.malformed }
        return data
    }
}
