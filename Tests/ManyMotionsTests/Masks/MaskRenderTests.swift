import AVFoundation
import CoreImage
import Foundation
import Testing
@testable import ManyMotions

@Suite("Masks — render output")
@MainActor
struct MaskRenderTests {
    private let size = CompositorFixtures.renderSize

    private func render(_ clip: Clip, frame: Int = 15, maskURLs: [String: URL] = [:], transparent: Bool = false) async throws -> CompositorRenderTests.Frame {
        let timeline = CompositorFixtures.timeline([Fixtures.videoTrack(clips: [clip])])
        let pattern = try await CompositorFixtures.patternVideoURL()
        let result = try await CompositionBuilder.build(
            timeline: timeline, resolveURL: { $0 == "pattern" ? pattern : nil }, renderSize: size,
            resolveMaskURL: { maskURLs[$0] }, transparentBackground: transparent
        )
        let generator = AVAssetImageGenerator(asset: result.composition)
        generator.videoComposition = result.videoComposition
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let cg = try await generator.image(at: CMTime(value: CMTimeValue(frame), timescale: 30)).image
        return CompositorRenderTests.Frame(bytes: ColorProbeHelpers.srgbBytes(cg, size: size), w: Int(size.width))
    }

    @Test func ellipseCutoutKeepsTheCenterAndClearsTheCorners() async throws {
        var clip = CompositorFixtures.patternClip()
        clip.masks = [ClipMask(kind: .ellipse, shape: MaskShape(width: 0.5, height: 0.5))]
        let f = try await render(clip)
        #expect(CompositorFixtures.isBlack(f.at(4, 4)))
        #expect(!CompositorFixtures.isBlack(f.at(150, 80)))
    }

    @Test func invertedEllipseCutsTheCenterOut() async throws {
        var clip = CompositorFixtures.patternClip()
        clip.masks = [ClipMask(kind: .ellipse, inverted: true, shape: MaskShape(width: 0.5, height: 0.5))]
        let f = try await render(clip)
        #expect(!CompositorFixtures.isBlack(f.at(4, 4)))
        #expect(CompositorFixtures.isBlack(f.at(160, 90)))
    }

    @Test func effectsMaskGradesOnlyInsideAndKeepsTheClipOpaque() async throws {
        var clip = CompositorFixtures.patternClip()
        clip.masks = [ClipMask(kind: .rectangle, mode: .effects, effects: [Effect.make("color.exposure", ["ev": -3])],
                               shape: MaskShape(centerX: 0.25, centerY: 0.25, width: 0.5, height: 0.5))]
        let f = try await render(clip)
        #expect(f.tl.r < 130, "top-left should be darkened: \(f.tl)")
        #expect(CompositorFixtures.isWhite(f.br), "bottom-right untouched: \(f.br)")
    }

    @Test func subjectMaskVideoCutsTheClipInSourceSpace() async throws {
        var frames = MagicMaskFrames(width: 64, height: 36, timescale: 600, isStill: true)
        var bytes = [UInt8](repeating: 0, count: 64 * 36)
        for y in 0..<36 { for x in 0..<32 { bytes[y * 64 + x] = 255 } }
        try frames.set(bytes, at: 0)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("mask-test-\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: url) }
        try await frames.writeVideo(to: url)

        var clip = CompositorFixtures.patternClip()
        let subject = SubjectMask(target: .person, pass: nil, mediaRef: "pattern")
        clip.masks = [ClipMask(kind: .subject, subject: subject)]
        let f = try await render(clip, maskURLs: [subject.version: url])
        #expect(CompositorFixtures.isRed(f.tl), "left half kept: \(f.tl)")
        #expect(CompositorFixtures.isBlack(f.tr), "right half cut: \(f.tr)")

        let pending = try await render(clip)
        #expect(CompositorFixtures.isBlack(pending.tl), "an unrendered cutout hides the clip")
    }

    @Test func rasterizedMasksKeepTheTopRowFirst() throws {
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, 8, 8, kCVPixelFormatType_OneComponent8, nil, &buffer)
        let mask = try #require(buffer)
        CVPixelBufferLockBaseAddress(mask, [])
        let base = try #require(CVPixelBufferGetBaseAddress(mask)).assumingMemoryBound(to: UInt8.self)
        let rowBytes = CVPixelBufferGetBytesPerRow(mask)
        for y in 0..<8 { for x in 0..<8 { base[y * rowBytes + x] = y < 2 ? 255 : 0 } }
        CVPixelBufferUnlockBaseAddress(mask, [])
        let bytes = MagicMaskTracker.rasterize(mask, width: 4, height: 4, context: CIContext())
        #expect(bytes[0] > 200 && bytes[15] < 50)
    }

    @Test func maskFramesRoundTripThroughTheSidecar() throws {
        var frames = MagicMaskFrames(width: 8, height: 4, timescale: 600, isStill: false)
        var bytes = [UInt8](repeating: 0, count: 32)
        for i in 0..<8 { bytes[i] = 255 }
        try frames.set(bytes, at: 20)
        try frames.set([UInt8](repeating: 0, count: 32), at: 40)
        let decoded = try MagicMaskFrames.decode(try frames.encoded())
        #expect(decoded.sortedTimes == [20, 40])
        #expect(try decoded.bytes(at: 20) == bytes)
        #expect(decoded.frames[40]?.centroid == nil)
        #expect(decoded.frames[20]?.centroid != nil)
        #expect(throws: (any Error).self) { try MagicMaskFrames.decode(Data("nope".utf8)) }
    }

    @Test func brushStrokesFollowTheSubjectCentroid() throws {
        var frames = MagicMaskFrames(width: 40, height: 20, timescale: 600, isStill: false)
        func block(at x0: Int) -> [UInt8] {
            var b = [UInt8](repeating: 0, count: 800)
            for y in 8..<12 { for x in x0..<(x0 + 4) { b[y * 40 + x] = 255 } }
            return b
        }
        try frames.set(block(at: 4), at: 0)
        try frames.set(block(at: 24), at: 600)
        let stroke = MaskStroke(sourceSeconds: 0, points: [MaskPoint(x: 0.15, y: 0.2)], radius: 0.1, erase: false)
        try MagicMaskTracker.applyStrokes([stroke], to: &frames)
        let late = try #require(try frames.bytes(at: 600))
        #expect(late[4 * 40 + 26] == 255, "stroke moved with the subject")
        #expect(late[4 * 40 + 6] == 0, "stroke is not left at the painted position")
    }
}
