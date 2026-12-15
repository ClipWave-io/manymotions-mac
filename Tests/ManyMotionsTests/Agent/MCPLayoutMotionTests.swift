import Foundation
import MCP
import Testing
@testable import ManyMotions

@Suite("MCP layout motion")
@MainActor
struct MCPLayoutMotionTests {
    @Test func pushKeysIncomingFromTheEdgeAndCompressesTheKeptSide() async throws {
        let left = Fixtures.clip(id: "l", start: 0, duration: 90)
        let right = Fixtures.clip(id: "r", mediaRef: "media-2", start: 0, duration: 90)
        let harness = ToolHarness(timeline: Fixtures.timeline(tracks: [Fixtures.videoTrack(clips: [right]), Fixtures.videoTrack(clips: [left])]))
        try await MCPTestSession.run(harness) { client in
            let result = try await client.callTool(name: "apply_layout", arguments: [
                "layout": .string("side_by_side"),
                "slots": .array([
                    .object(["slot": .string("left"), "clipIds": .array([.string("l")])]),
                    .object(["slot": .string("right"), "clipIds": .array([.string("r")])]),
                ]),
                "motion": .string("push"), "durationFrames": .int(12),
            ])
            #expect(result.isError != true)
            let incoming = try #require(harness.editor.clipFor(id: "r"))
            let kept = try #require(harness.editor.clipFor(id: "l"))
            #expect(incoming.positionTrack?.keyframes.map(\.frame) == [0, 12])
            #expect((incoming.positionTrack?.keyframes.first?.value.a ?? 0) >= 1)
            #expect((kept.scaleTrack?.keyframes.first?.value.a ?? 0) > (kept.scaleTrack?.keyframes.last?.value.a ?? 1))

            let bad = try await client.callTool(name: "apply_layout", arguments: [
                "layout": .string("full"), "slots": .array([.object(["slot": .string("main"), "clipIds": .array([.string("l")])])]),
                "motion": .string("push"),
            ])
            #expect(bad.isError == true)
        }
    }
}
