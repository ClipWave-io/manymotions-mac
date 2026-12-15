import AVFoundation
import CoreVideo
import Foundation

/// Magic masks segmented by the ManyMotions server (`manymotions/smart-mask/video`, contract §4a): any object named
/// by a prompt, tracked through the clip. The source span is uploaded, the server returns a black-and-white mask
/// video (white = object), and it becomes an ordinary mask version (same files as an on-device mask).
enum CloudSmartMask {
    static let modelId = "manymotions/smart-mask/video"
    static let maxSeconds = 60.0
    static let timescale: CMTimeScale = 600

    enum Failure: LocalizedError {
        case unavailable, tooLong(Double), failed(String), noResult
        var errorDescription: String? {
            switch self {
            case .unavailable: "Cloud masks aren't offered by the ManyMotions server right now."
            case .tooLong(let seconds): "Cloud masks take at most \(Int(CloudSmartMask.maxSeconds)) s of video; this clip uses \(Int(seconds.rounded())) s."
            case .failed(let message): message
            case .noResult: "The cloud mask finished without a result."
            }
        }
    }

    /// Credits per second of source, from the catalogue entry when it is there.
    @MainActor
    static var model: VideoModelConfig? { VideoModelConfig.allModels.first { $0.id == modelId } }

    static func run(
        sourceURL: URL,
        startSeconds: Double,
        endSeconds: Double,
        prompt: String,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> MagicMaskFrames {
        let span = endSeconds - startSeconds
        guard span <= maxSeconds + 0.5 else { throw Failure.tooLong(span) }
        progress(0.02)
        let excerpt = try await exportSpan(sourceURL: sourceURL, start: startSeconds, end: endSeconds)
        defer { try? FileManager.default.removeItem(at: excerpt) }
        let uploaded = try await GenerationBackend.uploadReference(fileURL: excerpt, contentType: "video/mp4")
        progress(0.1)
        let params = VideoGenerationParams(
            prompt: prompt, duration: max(1, Int(span.rounded(.up))), aspectRatio: "", resolution: nil,
            sourceVideoDuration: span, sourceVideoURL: uploaded.url, generateAudio: false
        )
        let jobId = try await GenerationBackend.submit(model: modelId, params: .video(params))
        let resultURL = try await waitForResult(jobId: jobId, progress: progress)
        let (download, _) = try await URLSession.shared.download(from: resultURL)
        defer { try? FileManager.default.removeItem(at: download) }
        let maskVideo = download.deletingPathExtension().appendingPathExtension("mp4")
        try? FileManager.default.removeItem(at: maskVideo)
        try FileManager.default.moveItem(at: download, to: maskVideo)
        defer { try? FileManager.default.removeItem(at: maskVideo) }
        progress(0.95)
        return try await frames(fromMaskVideo: maskVideo, offsetSeconds: startSeconds)
    }

    private static func waitForResult(jobId: String, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let started = ContinuousClock.now
        var tick = 0.0
        while true {
            try Task.checkCancellation()
            let job = try await GenerationBackend.job(id: jobId)
            switch job.status {
            case .succeeded:
                guard let first = GenerationService.resultURLs(of: job).first, let url = URL(string: first) else { throw Failure.noResult }
                return url
            case .failed:
                throw Failure.failed(job.errorMessage ?? "The cloud mask failed.")
            case .queued, .running:
                tick = min(0.9, tick + 0.02)
                progress(0.1 + tick * 0.85)
                let elapsed = started.duration(to: .now)
                guard elapsed < .seconds(900) else { throw Failure.failed("The cloud mask took too long.") }
                try await Task.sleep(for: elapsed < .seconds(120) ? .seconds(2) : .seconds(5))
            }
        }
    }

    /// The clip's source span as a 720p H.264 file, so uploads stay small.
    @concurrent
    static func exportSpan(sourceURL: URL, start: Double, end: Double) async throws -> URL {
        let asset = AVURLAsset(url: sourceURL)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPreset1280x720) else {
            throw Failure.failed("This clip can't be prepared for a cloud mask.")
        }
        session.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: timescale),
                                        end: CMTime(seconds: end, preferredTimescale: timescale))
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("smart-mask-\(UUID().uuidString).mp4")
        try await session.export(to: output, as: .mp4)
        return output
    }

    /// Reads a black-and-white mask video into mask frames keyed by source time (`offsetSeconds` + frame time).
    @concurrent
    static func frames(fromMaskVideo url: URL, offsetSeconds: Double) async throws -> MagicMaskFrames {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw Failure.noResult }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ])
        reader.add(output)
        guard reader.startReading() else { throw Failure.failed(reader.error?.localizedDescription ?? "Unreadable mask video.") }
        var result: MagicMaskFrames?
        while let sample = output.copyNextSampleBuffer() {
            guard let buffer = CMSampleBufferGetImageBuffer(sample) else { continue }
            let seconds = CMSampleBufferGetPresentationTimeStamp(sample).seconds + offsetSeconds
            CVPixelBufferLockBaseAddress(buffer, .readOnly)
            let width = CVPixelBufferGetWidth(buffer)
            let height = CVPixelBufferGetHeight(buffer)
            let stride = CVPixelBufferGetBytesPerRow(buffer)
            var bytes = [UInt8](repeating: 0, count: width * height)
            if let base = CVPixelBufferGetBaseAddress(buffer)?.assumingMemoryBound(to: UInt8.self) {
                for y in 0..<height {
                    let row = base + y * stride
                    for x in 0..<width { bytes[y * width + x] = row[x * 4 + 1] }  // green of BGRA = luma of a grey frame
                }
            }
            CVPixelBufferUnlockBaseAddress(buffer, .readOnly)
            if result == nil { result = MagicMaskFrames(width: width, height: height, timescale: timescale, isStill: false) }
            try result?.set(bytes, at: CMTimeValue((seconds * Double(timescale)).rounded()))
        }
        guard let result, !result.frames.isEmpty else { throw Failure.noResult }
        return result
    }
}
