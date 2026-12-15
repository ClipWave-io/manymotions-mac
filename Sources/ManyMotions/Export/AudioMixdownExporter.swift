import AVFoundation

/// Audio-only export: renders the timeline's audio mix (volumes, fades, mutes) to AAC or WAV.
enum AudioMixdownExporter {
    static let sampleRate: Double = 48_000
    static let channelCount = 2
    static let aacBitRate = 256_000
    static let wavBitDepth = 24

    struct Inputs: @unchecked Sendable {
        let composition: AVComposition
        let audioMix: AVAudioMix
    }

    enum MixdownError: LocalizedError {
        case noAudio
        case setupFailed(String)

        var errorDescription: String? {
            switch self {
            case .noAudio: "The timeline has no audible audio to export."
            case .setupFailed(let reason): "Audio export failed: \(reason)"
            }
        }
    }

    /// 16 and 24 write integer PCM; 32 writes 32-bit float.
    static func writerSettings(for format: ExportFormat, wavBitDepth: Int = wavBitDepth) -> [String: Any] {
        switch format {
        case .wav:
            [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: sampleRate,
                AVNumberOfChannelsKey: channelCount,
                AVLinearPCMBitDepthKey: wavBitDepth,
                AVLinearPCMIsFloatKey: wavBitDepth == 32,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false,
            ]
        default:
            [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: sampleRate,
                AVNumberOfChannelsKey: channelCount,
                AVEncoderBitRateKey: aacBitRate,
            ]
        }
    }

    /// Writes `[0, duration)` of the mix; silence fills spans without clips.
    @concurrent
    static func export(
        _ inputs: Inputs,
        duration: CMTime,
        format: ExportFormat,
        wavBitDepth: Int = wavBitDepth,
        to outputURL: URL,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws {
        guard let fileType = format.utType, format.isAudioOnly else { throw MixdownError.setupFailed("unsupported format") }
        try Task.checkCancellation()
        let tracks = try await inputs.composition.loadTracks(withMediaType: .audio)
        guard !tracks.isEmpty, duration > .zero else { throw MixdownError.noAudio }

        let reader = try AVAssetReader(asset: inputs.composition)
        reader.timeRange = CMTimeRange(start: .zero, duration: duration)
        let output = AVAssetReaderAudioMixOutput(audioTracks: tracks, audioSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: channelCount,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ])
        output.audioMix = inputs.audioMix
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw MixdownError.setupFailed("cannot read the mix") }
        reader.add(output)

        let writer = try AVAssetWriter(outputURL: outputURL, fileType: fileType)
        let input = AVAssetWriterInput(mediaType: .audio, outputSettings: writerSettings(for: format, wavBitDepth: wavBitDepth))
        input.expectsMediaDataInRealTime = false
        guard writer.canAdd(input) else { throw MixdownError.setupFailed("cannot write \(format.fileExtension)") }
        writer.add(input)

        guard reader.startReading() else { throw reader.error ?? MixdownError.setupFailed("reader did not start") }
        guard writer.startWriting() else { throw writer.error ?? MixdownError.setupFailed("writer did not start") }
        writer.startSession(atSourceTime: .zero)

        let total = duration.seconds
        do {
            while let sample = output.copyNextSampleBuffer() {
                try Task.checkCancellation()
                while !input.isReadyForMoreMediaData {
                    try Task.checkCancellation()
                    try await Task.sleep(for: .milliseconds(2))
                }
                guard input.append(sample) else { throw writer.error ?? MixdownError.setupFailed("append failed") }
                if total > 0 {
                    let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
                    onProgress?(min(1, max(0, time / total)))
                }
            }
            if reader.status == .failed { throw reader.error ?? MixdownError.setupFailed("read failed") }
        } catch {
            reader.cancelReading()
            writer.cancelWriting()
            throw error
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? MixdownError.setupFailed("finish failed") }
        onProgress?(1)
    }
}
