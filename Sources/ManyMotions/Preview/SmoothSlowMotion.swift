import AVFoundation
import CoreImage
import VideoToolbox

/// Interpolated high-frame-rate copies of source video, so slowed clips play unique frames.
/// Uses VideoToolbox frame rate conversion on Apple silicon; frame blending where it is unavailable.
enum SmoothSlowMotion {
    static let cache = DiskCache(named: "SmoothSlowMotion")
    static let frameMultiplier = 4
    static let maximumSourceSeconds: Double = 600

    enum Method: String, Sendable {
        case frameRateConversion = "frame_rate_conversion"
        case frameBlending = "frame_blending"
    }

    static var method: Method {
        VTFrameRateConversionConfiguration.isSupported ? .frameRateConversion : .frameBlending
    }

    enum RenderError: LocalizedError {
        case noVideoTrack
        case sourceTooLong(seconds: Double)
        case readerSetupFailed
        case writerSetupFailed
        case interpolationFailed
        case appendFailed

        var errorDescription: String? {
            switch self {
            case .noVideoTrack: "The source has no video track."
            case .sourceTooLong(let seconds):
                "Smooth slow motion supports sources up to \(Int(SmoothSlowMotion.maximumSourceSeconds / 60)) minutes (this one is \(Int(seconds)) s)."
            case .readerSetupFailed: "The source video could not be read."
            case .writerSetupFailed: "The interpolated video could not be written."
            case .interpolationFailed: "Frame interpolation failed."
            case .appendFailed: "Writing interpolated frames failed."
            }
        }
    }

    @concurrent
    static func cachedVideo(for sourceURL: URL, mediaRef: String) async -> URL? {
        let url = outputURL(for: sourceURL, mediaRef: mediaRef)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    private static let renderGate = AsyncSemaphore(value: 1)

    @concurrent
    static func render(sourceURL: URL, mediaRef: String) async throws -> URL {
        try await renderGate.wait()
        defer { Task { await renderGate.signal() } }
        let outputURL = outputURL(for: sourceURL, mediaRef: mediaRef)
        let fm = FileManager.default
        if fm.fileExists(atPath: outputURL.path) { return outputURL }

        let asset = AVURLAsset(url: sourceURL)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw RenderError.noVideoTrack }
        let duration = try await asset.load(.duration)
        guard duration.seconds <= maximumSourceSeconds else { throw RenderError.sourceTooLong(seconds: duration.seconds) }
        let (naturalSize, transform, formats) = try await track.load(.naturalSize, .preferredTransform, .formatDescriptions)
        let width = Int(abs(naturalSize.width)), height = Int(abs(naturalSize.height))
        guard width >= 2, height >= 2 else { throw RenderError.readerSetupFailed }

        let interpolator: any FrameInterpolator = (try? OpticalFlowInterpolator(width: width, height: height))
            ?? BlendInterpolator(width: width, height: height)

        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: interpolator.sourceAttributes)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw RenderError.readerSetupFailed }
        reader.add(output)

        try? fm.createDirectory(at: cache.directory, withIntermediateDirectories: true)
        let tempURL = cache.directory.appendingPathComponent(".writing-\(UUID().uuidString).mov")
        defer { try? fm.removeItem(at: tempURL) }
        let writer = try AVAssetWriter(outputURL: tempURL, fileType: .mov)
        var settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoQualityKey: 0.85],
        ]
        if let colorProperties = formats.first.flatMap(colorProperties(of:)) {
            settings[AVVideoColorPropertiesKey] = colorProperties
        }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false
        input.transform = transform
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        guard writer.canAdd(input) else { throw RenderError.writerSetupFailed }
        writer.add(input)

        guard reader.startReading() else { throw reader.error ?? RenderError.readerSetupFailed }
        guard writer.startWriting() else { throw writer.error ?? RenderError.writerSetupFailed }

        func append(_ buffer: CVPixelBuffer, at time: CMTime) async throws {
            while !input.isReadyForMoreMediaData {
                try Task.checkCancellation()
                try await Task.sleep(for: .milliseconds(2))
            }
            guard adaptor.append(buffer, withPresentationTime: time) else { throw writer.error ?? RenderError.appendFailed }
        }

        let phases = (1..<frameMultiplier).map { Float($0) / Float(frameMultiplier) }
        var previous: (buffer: CVPixelBuffer, time: CMTime)?
        do {
            while let sample = output.copyNextSampleBuffer() {
                try Task.checkCancellation()
                guard let buffer = CMSampleBufferGetImageBuffer(sample) else { continue }
                let time = CMSampleBufferGetPresentationTimeStamp(sample)
                if let previous {
                    try await append(previous.buffer, at: previous.time)
                    let interpolated = try await interpolator.interpolate(previous.buffer, buffer, phases: phases)
                    for (phase, frame) in zip(phases, interpolated) {
                        CVBufferPropagateAttachments(previous.buffer, frame)
                        let offset = CMTimeMultiplyByFloat64(time - previous.time, multiplier: Float64(phase))
                        try await append(frame, at: previous.time + offset)
                    }
                } else {
                    writer.startSession(atSourceTime: time)
                }
                previous = (buffer, time)
            }
            if let previous { try await append(previous.buffer, at: previous.time) }
            guard reader.status != .failed else { throw reader.error ?? RenderError.readerSetupFailed }
        } catch {
            interpolator.finish()
            reader.cancelReading()
            writer.cancelWriting()
            throw error
        }
        interpolator.finish()
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? RenderError.writerSetupFailed }
        do {
            try fm.moveItem(at: tempURL, to: outputURL)
        } catch {
            guard fm.fileExists(atPath: outputURL.path) else { throw error }
        }
        removeStaleRenders(for: mediaRef, keeping: outputURL)
        return outputURL
    }

    private static func outputURL(for sourceURL: URL, mediaRef: String) -> URL {
        cache.directory.appendingPathComponent(
            "\(mediaRef)_\(DiskCache.sizeMtimeTag(for: sourceURL))_x\(frameMultiplier)_\(method.rawValue).mov"
        )
    }

    private static func removeStaleRenders(for mediaRef: String, keeping keep: URL) {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(at: cache.directory, includingPropertiesForKeys: nil) else { return }
        for entry in entries where entry.lastPathComponent.hasPrefix("\(mediaRef)_") && entry != keep {
            try? fm.removeItem(at: entry)
        }
    }

    private static func colorProperties(of format: CMFormatDescription) -> [String: Any]? {
        guard let primaries = CMFormatDescriptionGetExtension(format, extensionKey: kCMFormatDescriptionExtension_ColorPrimaries),
              let transfer = CMFormatDescriptionGetExtension(format, extensionKey: kCMFormatDescriptionExtension_TransferFunction),
              let matrix = CMFormatDescriptionGetExtension(format, extensionKey: kCMFormatDescriptionExtension_YCbCrMatrix)
        else { return nil }
        return [
            AVVideoColorPrimariesKey: primaries,
            AVVideoTransferFunctionKey: transfer,
            AVVideoYCbCrMatrixKey: matrix,
        ]
    }
}

private protocol FrameInterpolator {
    var sourceAttributes: [String: Any] { get }
    func interpolate(_ from: CVPixelBuffer, _ to: CVPixelBuffer, phases: [Float]) async throws -> [CVPixelBuffer]
    func finish()
}

/// Motion-compensated in-betweens from VideoToolbox's frame rate conversion processor.
private final class OpticalFlowInterpolator: FrameInterpolator {
    private let processor = VTFrameProcessor()
    private let configuration: VTFrameRateConversionConfiguration
    private let pool: CVPixelBufferPool
    private var hasSubmitted = false

    init(width: Int, height: Int) throws {
        guard VTFrameRateConversionConfiguration.isSupported,
              let configuration = VTFrameRateConversionConfiguration(
                  frameWidth: width,
                  frameHeight: height,
                  usePrecomputedFlow: false,
                  qualityPrioritization: .normal,
                  revision: VTFrameRateConversionConfiguration.defaultRevision
              )
        else { throw SmoothSlowMotion.RenderError.interpolationFailed }
        self.configuration = configuration
        var pool: CVPixelBufferPool?
        CVPixelBufferPoolCreate(nil, nil, configuration.destinationPixelBufferAttributes as CFDictionary, &pool)
        guard let pool else { throw SmoothSlowMotion.RenderError.interpolationFailed }
        self.pool = pool
        try processor.startSession(configuration: configuration)
    }

    var sourceAttributes: [String: Any] { configuration.sourcePixelBufferAttributes }

    func interpolate(_ from: CVPixelBuffer, _ to: CVPixelBuffer, phases: [Float]) async throws -> [CVPixelBuffer] {
        var destinations: [CVPixelBuffer] = []
        for _ in phases {
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
            guard let buffer else { throw SmoothSlowMotion.RenderError.interpolationFailed }
            destinations.append(buffer)
        }
        // Timestamps only order the pair; output timing is assigned by the writer loop.
        guard let source = VTFrameProcessorFrame(buffer: from, presentationTimeStamp: .zero),
              let next = VTFrameProcessorFrame(buffer: to, presentationTimeStamp: CMTime(value: 1, timescale: 1)),
              let parameters = VTFrameRateConversionParameters(
                  sourceFrame: source,
                  nextFrame: next,
                  opticalFlow: nil,
                  interpolationPhase: phases,
                  submissionMode: hasSubmitted ? .sequential : .random,
                  destinationFrames: destinations.compactMap {
                      VTFrameProcessorFrame(buffer: $0, presentationTimeStamp: .zero)
                  }
              )
        else { throw SmoothSlowMotion.RenderError.interpolationFailed }
        hasSubmitted = true
        nonisolated(unsafe) let unsafeParameters = parameters
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            processor.process(parameters: unsafeParameters) { _, error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
        return destinations
    }

    func finish() {
        processor.endSession()
    }
}

/// Cross-dissolved in-betweens where optical-flow interpolation is unavailable.
private final class BlendInterpolator: FrameInterpolator {
    private let context = CIContext(options: [.cacheIntermediates: false])
    private let attributes: [String: Any]
    private var pool: CVPixelBufferPool?

    init(width: Int, height: Int) {
        attributes = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
        ]
        CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool)
    }

    var sourceAttributes: [String: Any] { attributes }

    func interpolate(_ from: CVPixelBuffer, _ to: CVPixelBuffer, phases: [Float]) async throws -> [CVPixelBuffer] {
        guard let pool else { throw SmoothSlowMotion.RenderError.interpolationFailed }
        let a = CIImage(cvPixelBuffer: from)
        let b = CIImage(cvPixelBuffer: to)
        return try phases.map { phase in
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
            guard let buffer else { throw SmoothSlowMotion.RenderError.interpolationFailed }
            let blended = a.applyingFilter("CIDissolveTransition", parameters: [
                "inputTargetImage": b,
                "inputTime": phase,
            ])
            context.render(blended, to: buffer)
            return buffer
        }
    }

    func finish() {}
}
