import AVFoundation
import Foundation
import SoundAnalysis

/// Speech, music, silence, or other sound over time, from Apple's built-in sound classifier.
enum SoundClassifier {
    enum Kind: String, Sendable { case speech, music, silence, other }

    struct Segment: Sendable, Equatable {
        var start: Double
        var end: Double
        let kind: Kind
        /// The classifier's own label for `other` sounds (e.g. "dog_bark").
        let label: String?
        let confidence: Double
    }

    static func kind(for identifier: String) -> Kind {
        let id = identifier.lowercased()
        if id == "silence" { return .silence }
        if ["speech", "conversation", "narration", "whisper", "shout", "yell", "babble", "laughter", "chatter"].contains(where: id.contains) {
            return .speech
        }
        if id == "music" || id.contains("singing") || id.contains("choir") || id.contains("rapping") { return .music }
        return .other
    }

    /// Joins consecutive windows of the same kind (and label, for other sounds).
    static func merge(_ windows: [Segment]) -> [Segment] {
        var merged: [Segment] = []
        for window in windows {
            if var last = merged.last, last.kind == window.kind, last.label == window.label, window.start <= last.end + 0.05 {
                last.end = max(last.end, window.end)
                merged[merged.count - 1] = Segment(start: last.start, end: last.end, kind: last.kind, label: last.label,
                                                   confidence: max(last.confidence, window.confidence))
            } else {
                var window = window
                if let last = merged.last, window.start < last.end {
                    window.start = last.end
                }
                if window.end > window.start { merged.append(window) }
            }
        }
        return merged
    }

    @concurrent
    static func segments(for url: URL, range: ClosedRange<Double>?) async throws -> [Segment] {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { return [] }
        let reader = try AVAssetReader(asset: asset)
        if let range {
            reader.timeRange = CMTimeRange(
                start: CMTime(seconds: range.lowerBound, preferredTimescale: 600),
                end: CMTime(seconds: range.upperBound, preferredTimescale: 600)
            )
        }
        let sampleRate = 16_000.0
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsNonInterleaved: false,
        ])
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? CancellationError() }
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else { return [] }

        let analyzer = SNAudioStreamAnalyzer(format: format)
        let request = try SNClassifySoundRequest(classifierIdentifier: .version1)
        request.windowDuration = CMTime(seconds: 1, preferredTimescale: 600)
        request.overlapFactor = 0.5
        let collector = Collector()
        try analyzer.add(request, withObserver: collector)

        var framePosition: AVAudioFramePosition = 0
        var silentWindows: [Segment] = []
        let offset = range?.lowerBound ?? 0
        while let sample = output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            guard let block = CMSampleBufferGetDataBuffer(sample) else { continue }
            let length = CMBlockBufferGetDataLength(block)
            let frames = AVAudioFrameCount(length / MemoryLayout<Float>.size)
            guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { continue }
            buffer.frameLength = frames
            CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: buffer.floatChannelData![0])
            let samples = UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(frames))
            let rms = sqrt(samples.reduce(0) { $0 + $1 * $1 } / Float(max(1, frames)))
            let start = offset + Double(framePosition) / sampleRate
            if rms < 0.003 {
                silentWindows.append(Segment(start: start, end: start + Double(frames) / sampleRate, kind: .silence, label: nil, confidence: 1))
            }
            analyzer.analyze(buffer, atAudioFramePosition: framePosition)
            framePosition += AVAudioFramePosition(frames)
        }
        analyzer.completeAnalysis()
        let classified = collector.windows.map {
            Segment(start: offset + $0.start, end: offset + $0.end, kind: $0.kind, label: $0.label, confidence: $0.confidence)
        }
        let silences = merge(silentWindows).filter { $0.end - $0.start >= 0.5 }
        let audible = classified.filter { window in
            !silences.contains { $0.start <= window.start + 0.25 && window.end - 0.25 <= $0.end }
        }
        return merge((audible + silences).sorted { $0.start < $1.start })
    }

    private final class Collector: NSObject, SNResultsObserving, @unchecked Sendable {
        // Results arrive synchronously on the analyzing thread; the array is read only after completeAnalysis.
        private(set) var windows: [(start: Double, end: Double, kind: Kind, label: String?, confidence: Double)] = []

        func request(_ request: SNRequest, didProduce result: SNResult) {
            guard let result = result as? SNClassificationResult, let top = result.classifications.first else { return }
            let kind = SoundClassifier.kind(for: top.identifier)
            windows.append((result.timeRange.start.seconds, result.timeRange.end.seconds, kind,
                            kind == .other ? top.identifier : nil, top.confidence))
        }
    }
}
