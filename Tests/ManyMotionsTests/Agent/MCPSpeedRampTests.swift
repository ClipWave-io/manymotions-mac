import Foundation
import MCP
import Testing
@testable import ManyMotions

@Suite("MCP speed ramps")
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
            let properties = try await MCPTestSession.schemaProperties(client, tool: "set_speed_ramp")
            let presets = try #require(properties["preset"]?.objectValue?["enum"]?.arrayValue).compactMap(\.stringValue)
            #expect(presets == SpeedRampPreset.allCases.map(\.rawValue))

            let result = try await client.callTool(name: "set_speed_ramp", arguments: [
                "clipIds": .array([.string("video")]),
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

    @Test func customPointsValidationFailsWithoutMutation() async throws {
        let clip = Fixtures.clip(id: "v", start: 0, duration: 60)
        let harness = ToolHarness(timeline: Fixtures.timeline(tracks: [Fixtures.videoTrack(clips: [clip])]))
        try await MCPTestSession.run(harness) { client in
            let bad = try await client.callTool(name: "set_speed_ramp", arguments: [
                "clipIds": .array([.string("v")]),
                "points": .array([.array([.double(0), .double(20)]), .array([.double(1), .double(1)])]),
            ])
            #expect(bad.isError == true)
            let both = try await client.callTool(name: "set_speed_ramp", arguments: [
                "clipIds": .array([.string("v")]),
                "preset": .string("hero"),
                "clear": .bool(true),
            ])
            #expect(both.isError == true)
            #expect(harness.editor.clipFor(id: "v") == clip)

            let custom = try await client.callTool(name: "set_speed_ramp", arguments: [
                "clipIds": .array([.string("v")]),
                "points": .array([.array([.double(0), .double(0.5)]), .array([.double(1), .double(0.5)])]),
            ])
            #expect(custom.isError != true)
            let uniform = try #require(harness.editor.clipFor(id: "v"))
            #expect(uniform.speedRamp == nil)
            #expect(uniform.speed == 0.5)
            #expect(uniform.durationFrames == 120)
        }
    }

    @Test func smoothSlowMotionTogglesOnVideoOnly() async throws {
        let clip = Fixtures.clip(id: "v", start: 0, duration: 60)
        let harness = ToolHarness(timeline: Fixtures.timeline(tracks: [Fixtures.videoTrack(clips: [clip])]))
        try await MCPTestSession.run(harness) { client in
            let result = try await client.callTool(name: "set_speed_ramp", arguments: [
                "clipIds": .array([.string("v")]),
                "smoothSlowMotion": .bool(true),
            ])
            #expect(result.isError != true)
            #expect(harness.editor.clipFor(id: "v")?.smoothSlowMotion == true)
            let rows = try #require(MCPTestSession.payload(result.content)["clips"] as? [[String: Any]])
            #expect(rows.first?["smoothSlowMotion"] as? String != "off")
        }
    }
}
