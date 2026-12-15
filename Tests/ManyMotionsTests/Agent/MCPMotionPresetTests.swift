import Foundation
import MCP
import Testing
@testable import ManyMotions

@Suite("MCP motion presets and transitions")
@MainActor
struct MCPMotionPresetTests {
    @Test func kenBurnsKeysScaleAroundTheCenterAndUndoesAsOneStep() async throws {
        let clip = Fixtures.clip(id: "a", start: 0, duration: 90)
        let harness = ToolHarness(timeline: Fixtures.timeline(tracks: [Fixtures.videoTrack(clips: [clip])]))
        let undoManager = UndoManager()
        harness.editor.undo.attach(undoManager)
        try await MCPTestSession.run(harness) { client in
            let result = try await client.callTool(name: "apply_motion", arguments: [
                "clipIds": .array([.string("a")]), "preset": .string("ken_burns"),
            ])
            #expect(result.isError != true)
            let keyed = try #require(harness.editor.clipFor(id: "a"))
            let scale = try #require(keyed.scaleTrack)
            #expect(scale.keyframes.map(\.frame) == [0, 89])
            #expect(scale.keyframes.last!.value.a > scale.keyframes.first!.value.a)
            let start = keyed.transformAt(frame: 0), end = keyed.transformAt(frame: 89)
            #expect(abs(start.centerX - 0.5) < 0.05 && abs(end.centerX - 0.5) < 0.05)

            #expect((try await client.callTool(name: "undo")).isError != true)
            #expect(harness.editor.clipFor(id: "a") == clip)
        }
        withExtendedLifetime(undoManager) {}
    }

    @Test func whipPanKeysBothSidesOfTheCutWithMotionBlur() async throws {
        let a = Fixtures.clip(id: "a", start: 0, duration: 60)
        let b = Fixtures.clip(id: "b", mediaRef: "media-2", start: 60, duration: 60)
        let harness = ToolHarness(timeline: Fixtures.timeline(tracks: [Fixtures.videoTrack(clips: [a, b])]))
        try await MCPTestSession.run(harness) { client in
            let result = try await client.callTool(name: "add_transitions", arguments: [
                "cuts": .array([.object(["clipId": .string("a"), "type": .string("whip_pan")])]),
            ])
            #expect(result.isError != true)
            let outgoing = try #require(harness.editor.clipFor(id: "a"))
            let incoming = try #require(harness.editor.clipFor(id: "b"))
            #expect(outgoing.positionTrack?.keyframes.last?.frame == 59)
            #expect(incoming.positionTrack?.keyframes.first?.frame == 0)
            let blur = try #require(outgoing.effects?.first { $0.type == "blur.motion" })
            #expect(blur.params["radius"]?.resolved(at: 59, default: 0) ?? 0 > 50)
            #expect(blur.params["radius"]?.resolved(at: 10, default: 0) == 0)
        }
    }

    @Test func transitionWithoutAnAdjacentClipIsRefusedWithoutMutation() async throws {
        let a = Fixtures.clip(id: "a", start: 0, duration: 60)
        let b = Fixtures.clip(id: "b", mediaRef: "media-2", start: 70, duration: 60)
        let harness = ToolHarness(timeline: Fixtures.timeline(tracks: [Fixtures.videoTrack(clips: [a, b])]))
        try await MCPTestSession.run(harness) { client in
            let result = try await client.callTool(name: "add_transitions", arguments: [
                "cuts": .array([.object(["clipId": .string("a"), "type": .string("spin")])]),
            ])
            #expect(result.isError == true)
            #expect(harness.editor.clipFor(id: "a") == a)
            #expect(harness.editor.clipFor(id: "b") == b)
        }
    }
}
