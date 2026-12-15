import AVFoundation
import CoreImage
import Testing
@testable import ManyMotions

@Suite("Speed ramp composition and smooth slow motion")
struct SpeedRampCompositionTests {
    @Test func rampedClipFillsItsTimelineSpanInTheComposition() async throws {
        let url = try await CompositorFixtures.patternVideoURL()
        var clip = CompositorFixtures.patternClip(duration: 90)
        clip.applySpeedRamp(SpeedRampPreset.bulletTime.ramp)
        let follower = CompositorFixtures.patternClip(id: "c2", start: clip.endFrame, duration: 15)
        let timeline = CompositorFixtures.timeline([Fixtures.videoTrack(clips: [clip, follower])])
        let result = try await CompositionBuilder.build(
            timeline: timeline,
            resolveURL: { _ in url },
            renderSize: CompositorFixtures.renderSize
        )
        let mapping = try #require(result.trackMappings.first {
            if case .timeline = $0.kind { return $0.isVideo } else { return false }
        })
        let segments = try await mapping.compositionTrack.load(.segments).filter { !$0.isEmpty }
        let clipEnd = CMTime(value: CMTimeValue(clip.endFrame), timescale: 30)
        let rampedSegments = segments.filter { $0.timeMapping.target.end <= clipEnd }
        #expect(rampedSegments.count > 3)
        #expect(rampedSegments.last?.timeMapping.target.end == clipEnd)
        #expect(mapping.endTime == CMTime(value: CMTimeValue(follower.endFrame), timescale: 30))
    }

    @Test func smoothSlowMotionRenderMultipliesFrames() async throws {
        let source = try await Self.writeSteppedVideo(frames: 6)
        defer { try? FileManager.default.removeItem(at: source) }
        let mediaRef = "smooth-test-\(UUID().uuidString)"
        let output = try await SmoothSlowMotion.render(sourceURL: source, mediaRef: mediaRef)
        defer { try? FileManager.default.removeItem(at: output) }
        #expect(await SmoothSlowMotion.cachedVideo(for: source, mediaRef: mediaRef) == output)

        let sourceCount = try await Self.frameCount(source)
        #expect(try await Self.frameCount(output) == (sourceCount - 1) * SmoothSlowMotion.frameMultiplier + 1)
    }

    private static func frameCount(_ url: URL) async throws -> Int {
        let asset = AVURLAsset(url: url)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let reader = try AVAssetReader(asset: asset)
        let trackOutput = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        reader.add(trackOutput)
        #expect(reader.startReading())
        var count = 0
        while let sample = trackOutput.copyNextSampleBuffer() {
            if CMSampleBufferGetNumSamples(sample) > 0 { count += 1 }
        }
        return count
    }

    private static func writeSteppedVideo(frames: Int) async throws -> URL {
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("stepped-\(UUID().uuidString).mov")
        let width = 256, height = 144
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
        ])
        writer.add(input)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        let context = CIContext()
        for index in 0..<frames {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(1)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, try #require(adaptor.pixelBufferPool), &buffer)
            let pixelBuffer = try #require(buffer)
            let x = CGFloat(index * 30)
            let image = CIImage(color: .white).cropped(to: CGRect(x: x, y: 40, width: 40, height: 40))
                .composited(over: CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: width, height: height)))
            context.render(image, to: pixelBuffer)
            #expect(adaptor.append(pixelBuffer, withPresentationTime: CMTime(value: CMTimeValue(index), timescale: 10)))
        }
        input.markAsFinished()
        await writer.finishWriting()
        #expect(writer.status == .completed)
        return url
    }
}
