import CoreImage
import Foundation
import MCP
import Testing
@testable import ManyMotions

@Suite("Video tilt and curved text")
@MainActor
struct TiltAndCurvedTextTests {
    private let isBlack = CompositorFixtures.isBlack
    private let isGreen = CompositorFixtures.isGreen

    @Test func videoTiltPullsTheFarEdgeInward() async throws {
        var clip = CompositorFixtures.patternClip()
        clip.transform.rotationY = 60
        let frame = try await CompositorRenderTests.render(CompositorRenderTests.timelineWith(Fixtures.videoTrack(clips: [clip])), frame: 10)
        #expect(isBlack(frame.at(316, 4)), "far corner \(frame.at(316, 4))")
        #expect(!isBlack(frame.center), "center \(frame.center)")
    }

    @Test func tiltKeyframesAnimateThePerspective() async throws {
        var clip = CompositorFixtures.patternClip()
        clip.tiltTrack = KeyframeTrack(keyframes: [
            Keyframe(frame: 0, value: AnimPair(a: 0, b: 0), interpolationOut: .linear),
            Keyframe(frame: 30, value: AnimPair(a: 0, b: 60)),
        ])
        let timeline = CompositorRenderTests.timelineWith(Fixtures.videoTrack(clips: [clip]))
        let start = try await CompositorRenderTests.render(timeline, frame: 0)
        let end = try await CompositorRenderTests.render(timeline, frame: 40)
        #expect(isGreen(start.at(316, 4)), "start \(start.at(316, 4))")
        #expect(isBlack(end.at(316, 4)), "end \(end.at(316, 4))")
    }

    @Test func splitKeepsTiltContinuousAcrossTheCut() throws {
        var clip = Fixtures.clip(start: 0, duration: 60)
        clip.tiltTrack = KeyframeTrack(keyframes: [
            Keyframe(frame: 0, value: AnimPair(a: 0, b: 0), interpolationOut: .linear),
            Keyframe(frame: 60, value: AnimPair(a: 30, b: -30)),
        ])
        let (left, right) = try #require(EditorViewModel.splitValues(of: clip, atFrame: 30))
        #expect(left.tiltAt(frame: 30) == clip.tiltAt(frame: 30))
        #expect(right.tiltAt(frame: 30) == clip.tiltAt(frame: 30))
    }

    @Test func curvedTextBendsLinesOutsideTheFlatBand() throws {
        let size = CGSize(width: 640, height: 360)
        func clip(curve: Double) -> Clip {
            var c = Clip(mediaRef: "", startFrame: 0, durationFrames: 30)
            c.mediaType = .text
            c.sourceClipType = .text
            c.textContent = "CURVED HEADLINE"
            var style = TextStyle()
            style.fontSize = 60
            style.curve = curve
            c.textStyle = style
            c.transform = Transform(centerX: 0.5, centerY: 0.5, width: 0.8, height: 0.25)
            return c
        }
        let straight = try #require(TextFrameRenderer.image(clip: clip(curve: 0), frame: 0, renderSize: size))
        let arched = try #require(TextFrameRenderer.image(clip: clip(curve: 80), frame: 0, renderSize: size))
        let dipped = try #require(TextFrameRenderer.image(clip: clip(curve: -80), frame: 0, renderSize: size))
        let flatBand = try #require(Self.inkBounds(straight, size: size))
        let archBand = try #require(Self.inkBounds(arched, size: size))
        let dipBand = try #require(Self.inkBounds(dipped, size: size))
        #expect(archBand.height > flatBand.height * 1.5)
        #expect(dipBand.height > flatBand.height * 1.5)
        #expect(archBand.width < flatBand.width)
    }

    @Test func mcpSetsTiltKeyframesAndCurvedTextStyle() async throws {
        let video = Fixtures.clip(id: "v", start: 0, duration: 60)
        var text = Fixtures.clip(id: "t", mediaRef: "", mediaType: .text, start: 0, duration: 60)
        text.textContent = "Title"
        text.textStyle = TextStyle()
        let harness = ToolHarness(timeline: Fixtures.timeline(tracks: [Fixtures.videoTrack(clips: [text]), Fixtures.videoTrack(clips: [video])]))
        let undoManager = UndoManager()
        harness.editor.undo.attach(undoManager)
        try await MCPTestSession.run(harness) { client in
            let keyframeSchema = try await MCPTestSession.schemaProperties(client, tool: "set_keyframes")
            let properties = try #require(keyframeSchema["property"]?.objectValue?["enum"]?.arrayValue).compactMap(\.stringValue)
            #expect(properties.contains("tilt"))

            let set = try await client.callTool(name: "set_keyframes", arguments: [
                "clipId": .string("v"),
                "property": .string("tilt"),
                "keyframes": .array([
                    .array([.int(0), .double(0), .double(0), .string("linear")]),
                    .array([.int(30), .double(20), .double(-40)]),
                ]),
            ])
            #expect(set.isError != true)
            let animated = try #require(harness.editor.clipFor(id: "v")).tiltAt(frame: 30)
            #expect(animated.x == 20 && animated.y == -40)

            let outOfRange = try await client.callTool(name: "set_keyframes", arguments: [
                "clipId": .string("v"),
                "property": .string("tilt"),
                "keyframes": .array([.array([.int(0), .double(95), .double(0)])]),
            ])
            #expect(outOfRange.isError == true)

            let staticTilt = try await client.callTool(name: "set_clip_properties", arguments: [
                "clipIds": .array([.string("v")]),
                "transform": .object(["rotationX": .double(15)]),
            ])
            #expect(staticTilt.isError != true)
            let tilted = try #require(harness.editor.clipFor(id: "v"))
            #expect(tilted.tiltTrack == nil)
            #expect(tilted.transform.rotationX == 15)
            #expect(tilted.transform.rotationY == 0)

            let curve = try await client.callTool(name: "update_text", arguments: [
                "clipIds": .array([.string("t")]),
                "style": .object(["curve": .double(45)]),
            ])
            #expect(curve.isError != true, "\(MCPTestSession.text(curve.content))")
            #expect(harness.editor.clipFor(id: "t")?.textStyle?.curve == 45)

            #expect((try await client.callTool(name: "undo")).isError != true)
            #expect(harness.editor.clipFor(id: "t")?.textStyle?.curve == 0)
        }
    }

    private static func inkBounds(_ image: CIImage, size: CGSize) -> CGRect? {
        let context = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])
        let w = Int(size.width), h = Int(size.height)
        var px = [UInt8](repeating: 0, count: w * h * 4)
        context.render(image, toBitmap: &px, rowBytes: w * 4, bounds: CGRect(origin: .zero, size: size), format: .RGBA8, colorSpace: nil)
        var minX = w, minY = h, maxX = -1, maxY = -1
        for y in 0..<h {
            for x in 0..<w where px[(y * w + x) * 4 + 3] > 32 {
                minX = min(minX, x); minY = min(minY, y); maxX = max(maxX, x); maxY = max(maxY, y)
            }
        }
        guard maxX >= minX else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }
}
