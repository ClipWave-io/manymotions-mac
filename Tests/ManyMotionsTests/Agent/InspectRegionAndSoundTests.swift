import CoreGraphics
import Foundation
import Testing
@testable import ManyMotions

@Suite("inspect region, sound classes, media excerpts")
@MainActor
struct InspectRegionAndSoundTests {
    @Test(arguments: [
        ["x": 0.5, "y": 0.5, "width": 0.6, "height": 0.2],
        ["x": 0.1, "y": 0.1, "width": 0.005, "height": 0.2],
        ["x": -0.1, "y": 0, "width": 0.5, "height": 0.5],
        ["x": 0.1, "y": 0.1, "width": 0.2],
    ] as [[String: Double]])
    func regionsOutsideThePictureAreRefused(raw: [String: Double]) {
        #expect(throws: ToolError.self) { try InspectRegion.parse(raw, path: "region") }
    }

    @Test func regionCropIsMagnifiedToTheZoomEdge() throws {
        let ctx = try #require(CGContext(data: nil, width: 1000, height: 500, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let image = try #require(ctx.makeImage())
        let region = try #require(try InspectRegion.parse(["x": 0.25, "y": 0.5, "width": 0.1, "height": 0.1], path: "r"))
        let crop = try #require(region.crop(image))
        #expect(max(crop.width, crop.height) == 512)
        #expect(crop.width == 1024 / 2)
    }

    @Test(arguments: [("speech", SoundClassifier.Kind.speech), ("music", .music), ("silence", .silence),
                      ("female_speech_woman_speaking", .speech), ("dog_bark", .other), ("singing", .music)])
    func classifierLabelsMapToKinds(label: String, kind: SoundClassifier.Kind) {
        #expect(SoundClassifier.kind(for: label) == kind)
    }

    @Test func overlappingWindowsMergeIntoDisjointSegments() {
        let merged = SoundClassifier.merge([
            .init(start: 0, end: 1, kind: .speech, label: nil, confidence: 0.6),
            .init(start: 0.5, end: 1.5, kind: .speech, label: nil, confidence: 0.9),
            .init(start: 1, end: 2, kind: .music, label: nil, confidence: 0.7),
        ])
        #expect(merged.map(\.kind) == [.speech, .music])
        #expect(merged[0].end == 1.5 && merged[1].start == 1.5)
        #expect(merged[0].confidence == 0.9)
    }

    @Test func inspectMediaZoomsFramesAndSkipsAudioOnRequest() async throws {
        let url = try await FixtureVideo.write(scenes: [.init(rgb: (200, 40, 40), seconds: 1)], fps: 10, size: 256)
        defer { try? FileManager.default.removeItem(at: url) }
        let h = ToolHarness()
        let asset = MediaAsset(id: UUID().uuidString, url: url, type: .video, name: "red", duration: 1)
        asset.hasAudio = true
        h.editor.mediaAssets.append(asset)
        let result = await h.executor.execute(name: "inspect_media", args: [
            "mediaRef": asset.id, "maxFrames": 1, "audio": false,
            "region": ["x": 0.25, "y": 0.25, "width": 0.5, "height": 0.25],
        ])
        #expect(!result.isError, "\(ToolHarness.textOf(result))")
        #expect(result.content.contains { if case .image = $0 { true } else { false } })
        let text = result.content.compactMap { if case .text(let t) = $0 { t } else { nil } }.joined()
        #expect(text.contains("audioSkipped"))
        #expect(text.contains("\"region\""))
        let both = await h.runRaw("inspect_media", args: ["mediaRef": asset.id, "asset": "x"])
        #expect(both.isError)
    }

    @Test func inspectTimelineRefusesAnUnknownMask() async {
        let h = ToolHarness(timeline: Fixtures.timeline(tracks: [Fixtures.videoTrack(clips: [Fixtures.clip(start: 0, duration: 30)])]))
        let result = await h.runRaw("inspect_timeline", args: ["maskId": "nope"])
        #expect(result.isError)
        #expect(ToolHarness.textOf(result).contains("Mask not found"))
    }
}
