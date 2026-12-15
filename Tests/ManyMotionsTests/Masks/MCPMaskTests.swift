import Foundation
import MCP
import Testing
@testable import ManyMotions

@Suite("MCP masks")
@MainActor
struct MCPMaskTests {
    @Test func shapeMaskWithKeyframesReadsBackThroughGetTimelineAndUndoes() async throws {
        let clip = Fixtures.clip(id: "a", start: 0, duration: 60)
        let harness = ToolHarness(timeline: Fixtures.timeline(tracks: [Fixtures.videoTrack(clips: [clip])]))
        let undoManager = UndoManager()
        harness.editor.undo.attach(undoManager)
        try await MCPTestSession.run(harness) { client in
            let result = try await client.callTool(name: "manage_masks", arguments: [
                "action": .string("create"), "clipId": .string("a"), "type": .string("ellipse"),
                "inverted": .bool(true), "feather": .double(40), "expansion": .double(-5), "name": .string("face"),
                "keyframes": .array([
                    .array([.int(0), .double(0.3), .double(0.5), .double(0.4), .double(0.4), .double(0)]),
                    .array([.int(59), .double(0.7), .double(0.5), .double(0.4), .double(0.4), .double(0), .string("easeOut")]),
                ]),
            ])
            #expect(result.isError != true)
            let mask = try #require(harness.editor.clipFor(id: "a")?.masks?.first)
            #expect(mask.mode == .effects && mask.inverted && mask.name == "face" && mask.expansion == -5)
            #expect(mask.feather == 0.1)
            #expect(mask.shapeTrack?.keyframes.last?.interpolationOut == .easeOut)

            let read = try MCPTestSession.payload(try await client.callTool(name: "get_timeline").content)
            let clips = (read["tracks"] as? [[String: Any]] ?? []).flatMap { $0["clips"] as? [[String: Any]] ?? [] }
            let masks = try #require(clips.first?["masks"] as? [[String: Any]])
            #expect(masks.first?["type"] as? String == "ellipse")
            #expect(masks.first?["feather"] as? Double == 40)
            #expect(masks.first?["shapeKeyframes"] as? Int == 2)

            #expect((try await client.callTool(name: "undo")).isError != true)
            #expect(harness.editor.clipFor(id: "a") == clip)
        }
        withExtendedLifetime(undoManager) {}
    }

    @Test func effectsAndGradesTargetMasks() async throws {
        let clip = Fixtures.clip(id: "a", start: 0, duration: 60)
        let harness = ToolHarness(timeline: Fixtures.timeline(tracks: [Fixtures.videoTrack(clips: [clip])]))
        try await MCPTestSession.run(harness) { client in
            _ = try await client.callTool(name: "manage_masks", arguments: [
                "action": .string("create"), "clipId": .string("a"), "type": .string("rectangle"),
            ])
            let maskId = try #require(harness.editor.clipFor(id: "a")?.masks?.first?.id)
            let target: Value = .array([.object(["clipId": .string("a"), "maskId": .string(maskId)])])
            let blur = try await client.callTool(name: "apply_effect", arguments: [
                "maskTargets": target,
                "effects": .array([.object(["type": .string("blur.gaussian"), "params": .object(["radius": .double(25)])])]),
            ])
            #expect(blur.isError != true)
            let grade = try await client.callTool(name: "apply_color", arguments: ["maskTargets": target, "exposure": .double(0.8)])
            #expect(grade.isError != true)
            let edited = try #require(harness.editor.clipFor(id: "a"))
            #expect(edited.effects == nil)
            #expect(Set(edited.masks?.first?.effects.map(\.type) ?? []) == ["blur.gaussian", "color.exposure"])

            let both = try await client.callTool(name: "apply_effect", arguments: [
                "clipIds": .array([.string("a")]), "maskTargets": target,
                "effects": .array([.object(["type": .string("stylize.glow")])]),
            ])
            #expect(both.isError == true)
        }
    }

    @Test func invalidMaskRequestsFailWithoutMutation() async throws {
        let clip = Fixtures.clip(id: "a", start: 0, duration: 60)
        let audio = Fixtures.clip(id: "aud", mediaType: .audio, start: 0, duration: 60)
        let harness = ToolHarness(timeline: Fixtures.timeline(tracks: [Fixtures.videoTrack(clips: [clip]), Fixtures.audioTrack(clips: [audio])]))
        try await MCPTestSession.run(harness) { client in
            let requests: [[String: Value]] = [
                ["action": .string("create"), "clipId": .string("a"), "type": .string("magic"), "prompt": .string("person"), "frame": .int(500)],
                ["action": .string("create"), "clipId": .string("a"), "type": .string("magic"), "points": .array([.array([.double(2), .double(0.5)])])],
                ["action": .string("create"), "clipId": .string("a"), "type": .string("magic")],
                ["action": .string("create"), "clipId": .string("a"), "type": .string("linear"), "geometry": .object(["height": .double(0.3)])],
                ["action": .string("create"), "clipId": .string("a"), "type": .string("magic"), "prompt": .string("person"), "geometry": .object(["centerX": .double(0.5)])],
                ["action": .string("update"), "clipId": .string("a"), "maskId": .string("missing"), "inverted": .bool(true)],
            ]
            for args in requests {
                let result = try await client.callTool(name: "manage_masks", arguments: args)
                #expect(result.isError == true)
            }
            let onAudio = try await client.callTool(name: "subject_front", arguments: ["clipId": .string("aud")])
            #expect(onAudio.isError == true)
            #expect(harness.editor.clipFor(id: "a") == clip)
            #expect(harness.editor.timeline.tracks.count == 2)
        }
    }

    @Test func subjectFrontReturnsTheCutoutOnTheTopTrack() async throws {
        let clip = Fixtures.clip(id: "a", start: 0, duration: 60)
        let harness = ToolHarness(timeline: Fixtures.timeline(tracks: [Fixtures.videoTrack(clips: [clip])]))
        try await MCPTestSession.run(harness) { client in
            let result = try await client.callTool(name: "subject_front", arguments: ["clipId": .string("a"), "prompt": .string("the woman")])
            #expect(result.isError != true)
            let payload = try MCPTestSession.payload(result.content)
            #expect(payload["trackIndex"] as? Int == 0)
            let front = try #require(harness.editor.timeline.tracks.first?.clips.first)
            #expect(front.cutoutOfClipId == "a")
            #expect(front.masks?.first?.subject?.target == .person)
        }
    }

    @Test(arguments: [("person", SubjectMask.Target.person), ("the man, the woman", .person), ("subject", .subject), ("red car", .subject)])
    func promptsMapToOnDeviceTargets(_ prompt: String, _ target: SubjectMask.Target) throws {
        let resolved = try SubjectPrompt.resolve(prompt, hasPoints: false)
        #expect(resolved.target == target)
        #expect((resolved.note != nil) == (prompt == "red car"))
    }
}
