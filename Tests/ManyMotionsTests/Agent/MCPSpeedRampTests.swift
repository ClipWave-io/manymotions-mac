import Foundation
import MCP
import Testing
@testable import ManyMotions

@Suite("MCP edit_speed")
@MainActor
struct MCPSpeedRampTests {
    @Test func presetRampsLinkedPartnersRipplesFollowersAndUndoes() async throws {
        var video = Fixtures.clip(id: "video", start: 0, duration: 90)
        video.linkGroupId = "g"
        var audio = Fixtures.clip(id: "audio", mediaType: .audio, start: 0, duration: 90)
        audio.linkGroupId = "g"
        let follower = Fixtures.clip(id: "next", mediaRef: "media-2", start: 90, duration: 30)
        let harness = ToolHarness(timeline: Fixtures.timeline(tracks: [
            Fixtures.videoTrack(clips: [video, follower]),
            Fixtures.audioTrack(clips: [audio]),
        ]))
        let undoManager = UndoManager()
        harness.editor.undo.attach(undoManager)

        try await MCPTestSession.run(harness) { client in
            let properties = try await MCPTestSession.schemaProperties(client, tool: "edit_speed")
            let presets = try #require(properties["preset"]?.objectValue?["enum"]?.arrayValue).compactMap(\.stringValue)
            #expect(presets == SpeedRampPreset.allCases.map(\.rawValue))

            let result = try await client.callTool(name: "edit_speed", arguments: [
                "clipId": .string("video"),
                "action": .string("curve"),
                "preset": .string("bullet_time"),
            ])
            #expect(result.isError != true)
            let payload = try MCPTestSession.payload(result.content)
            #expect(payload["changed"] as? Bool == true)

            let editor = harness.editor
            let rampedVideo = try #require(editor.clipFor(id: "video"))
            let rampedAudio = try #require(editor.clipFor(id: "audio"))
            #expect(rampedVideo.speedRamp == SpeedRampPreset.bulletTime.ramp)
            #expect(rampedAudio.speedRamp == rampedVideo.speedRamp)
            #expect(rampedAudio.durationFrames == rampedVideo.durationFrames)
            #expect(editor.clipFor(id: "next")?.startFrame == rampedVideo.endFrame)

            let read = try MCPTestSession.payload(try await client.callTool(name: "get_timeline").content)
            let clips = (read["tracks"] as? [[String: Any]] ?? []).flatMap { $0["clips"] as? [[String: Any]] ?? [] }
            let readVideo = try #require(clips.first { $0["id"] as? String == "video" })
            #expect(readVideo["speedRamp"] != nil)

            #expect((try await client.callTool(name: "undo")).isError != true)
            #expect(editor.clipFor(id: "video") == video)
            #expect(editor.clipFor(id: "audio") == audio)
            #expect(editor.clipFor(id: "next")?.startFrame == 90)
        }
    }

    @Test func curvePointsValidationFailsWithoutMutation() async throws {
        let clip = Fixtures.clip(id: "v", start: 0, duration: 60)
        let harness = ToolHarness(timeline: Fixtures.timeline(tracks: [Fixtures.videoTrack(clips: [clip])]))
        try await MCPTestSession.run(harness) { client in
            for points: Value in [
                .array([.object(["position": .double(0), "rate": .double(20)]), .object(["position": .double(1), "rate": .double(1)])]),
                .array([.object(["position": .double(0.1), "rate": .double(1)]), .object(["position": .double(1), "rate": .double(1)])]),
                .array([.object(["position": .double(0), "rate": .double(1), "rateBefore": .double(2), "rateAfter": .double(1)]), .object(["position": .double(1), "rate": .double(1)])]),
            ] {
                let bad = try await client.callTool(name: "edit_speed", arguments: [
                    "clipId": .string("v"), "action": .string("curve"), "points": points,
                ])
                #expect(bad.isError == true)
            }
            let mixed = try await client.callTool(name: "edit_speed", arguments: [
                "clipId": .string("v"), "action": .string("uniform"), "rate": .double(2), "preset": .string("hero"),
            ])
            #expect(mixed.isError == true)
            #expect(harness.editor.clipFor(id: "v") == clip)
        }
    }

    @Test func uniformCurveAndResetRetimeTheClip() async throws {
        let clip = Fixtures.clip(id: "v", start: 0, duration: 60)
        let harness = ToolHarness(timeline: Fixtures.timeline(tracks: [Fixtures.videoTrack(clips: [clip])]))
        try await MCPTestSession.run(harness) { client in
            let uniform = try await client.callTool(name: "edit_speed", arguments: [
                "clipId": .string("v"), "action": .string("uniform"), "rate": .double(0.5),
            ])
            #expect(uniform.isError != true)
            #expect(harness.editor.clipFor(id: "v")?.speedRamp == nil)
            #expect(harness.editor.clipFor(id: "v")?.speed == 0.5)
            #expect(harness.editor.clipFor(id: "v")?.durationFrames == 120)

            let curve = try await client.callTool(name: "edit_speed", arguments: [
                "clipId": .string("v"), "action": .string("curve"), "points": .array([
                    .object(["position": .double(0), "rate": .double(2), "curveAfter": .string("ease_in")]),
                    .object(["position": .double(0.5), "rateBefore": .double(1), "rateAfter": .double(0.25)]),
                    .object(["position": .double(1), "rate": .double(0.25)]),
                ]),
            ])
            #expect(curve.isError != true, "\(curve.content)")
            let ramp = try #require(harness.editor.clipFor(id: "v")?.speedRamp)
            #expect(ramp.points[0].curve == .easeIn)
            #expect(ramp.points[1].speedBefore == 1)
            #expect(ramp.points[1].speed == 0.25)
            #expect(abs(ramp.speed(at: 0.25) - 1.75) < 1e-9)

            let reset = try await client.callTool(name: "edit_speed", arguments: [
                "clipId": .string("v"), "action": .string("reset"),
            ])
            #expect(reset.isError != true)
            #expect(harness.editor.clipFor(id: "v")?.speedRamp == nil)
            #expect(harness.editor.clipFor(id: "v")?.speed == 1)
            #expect(harness.editor.clipFor(id: "v")?.durationFrames == 60)
        }
    }

    @Test func smoothSlowMotionTogglesOnVideoOnly() async throws {
        let clip = Fixtures.clip(id: "v", start: 0, duration: 60)
        let harness = ToolHarness(timeline: Fixtures.timeline(tracks: [Fixtures.videoTrack(clips: [clip])]))
        try await MCPTestSession.run(harness) { client in
            let result = try await client.callTool(name: "edit_speed", arguments: [
                "clipId": .string("v"),
                "action": .string("uniform"),
                "rate": .double(0.5),
                "smoothSlowMotion": .bool(true),
            ])
            #expect(result.isError != true)
            #expect(harness.editor.clipFor(id: "v")?.smoothSlowMotion == true)
            let rows = try #require(MCPTestSession.payload(result.content)["clips"] as? [[String: Any]])
            #expect(rows.first?["smoothSlowMotion"] as? String != "off")
        }
    }
}
