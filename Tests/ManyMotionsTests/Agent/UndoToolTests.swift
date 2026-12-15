import Foundation
import MCP
import Testing
@testable import ManyMotions

@MainActor
@Suite("undo tool")
struct UndoToolTests {
    private func harness() -> (ToolHarness, UndoManager) {
        let track = Fixtures.videoTrack(clips: [Fixtures.clip(id: "c1", start: 0, duration: 100)])
        let h = ToolHarness(timeline: Fixtures.timeline(tracks: [track]))
        let um = UndoManager()
        h.editor.undo.attach(um)
        return (h, um)
    }

    @Test func undoRevertsOnlyTheMostRecentToolCall() async throws {
        let (h, um) = harness()
        _ = um
        _ = await h.runRaw("split_clips", args: ["trackId": h.editor.timeline.tracks[0].id, "frames": [30]])
        #expect(h.editor.timeline.tracks[0].clips.count == 2)
        _ = await h.runRaw("ripple_delete_ranges", args: ["trackId": h.editor.timeline.tracks[0].id, "ranges": [[40, 50]]])

        let result = await h.runRaw("undo")
        #expect(result.isError == false)
        // Only the ripple reverts — the split from the earlier call must survive.
        #expect(h.editor.timeline.tracks[0].clips.count == 2)
        #expect(h.editor.timeline.tracks[0].clips.map(\.durationFrames) == [30, 70])
    }

    @Test func addFirstImportedClipIncludesSettingsInAgentTransaction() async throws {
        let h = ToolHarness()
        let um = UndoManager()
        h.editor.undo.attach(um)
        let originalTimeline = h.editor.timeline
        let asset = h.addAsset(type: .video)
        asset.sourceWidth = 1280
        asset.sourceHeight = 720

        let result = await h.runRaw("add_clips", args: ["entries": [[
            "mediaRef": asset.id,
            "startFrame": 0,
            "endFrame": 30,
        ]]])

        #expect(!result.isError, "\(ToolHarness.textOf(result))")
        #expect(h.editor.timeline.tracks.flatMap(\.clips).count == 1)
        #expect(h.editor.timeline.width == 1280)
        #expect(h.editor.timeline.height == 720)
        #expect(um.groupingLevel == 0)

        let undo = await h.runRaw("undo")
        #expect(!undo.isError, "\(ToolHarness.textOf(undo))")
        #expect(h.editor.timeline == originalTimeline)
    }

    @Test func insertFirstImportedClipIncludesSettingsInAgentTransaction() async throws {
        let h = ToolHarness(timeline: Fixtures.timeline(tracks: [Fixtures.videoTrack()]))
        let um = UndoManager()
        h.editor.undo.attach(um)
        let originalTimeline = h.editor.timeline
        let asset = h.addAsset(type: .video)
        asset.sourceWidth = 1280
        asset.sourceHeight = 720

        let result = await h.runRaw("insert_clips", args: [
            "trackId": h.editor.timeline.tracks[0].id,
            "atFrame": 0,
            "entries": [["mediaRef": asset.id, "durationFrames": 30]],
        ])

        #expect(!result.isError, "\(ToolHarness.textOf(result))")
        #expect(h.editor.timeline.tracks.flatMap(\.clips).count == 1)
        #expect(um.groupingLevel == 0)

        let undo = await h.runRaw("undo")
        #expect(!undo.isError, "\(ToolHarness.textOf(undo))")
        #expect(h.editor.timeline == originalTimeline)
    }

    @Test func concurrentAgentEditsRemainSeparateUndoSteps() async throws {
        let (h, um) = harness()
        _ = um

        async let first = h.runRaw("set_clip_properties", args: ["clipIds": ["c1"], "volumeDb": -12.0])
        async let second = h.runRaw("set_clip_properties", args: ["clipIds": ["c1"], "volumeDb": -6.0])
        _ = await (first, second)

        _ = await h.runRaw("undo")
        #expect(h.editor.timeline.tracks[0].clips[0].volume != 1.0)
        _ = await h.runRaw("undo")
        #expect(h.editor.timeline.tracks[0].clips[0].volume == 1.0)
    }

    @Test func undoRefusesWhenAnotherSessionEditedTheTimelineSince() async throws {
        let (h, um) = harness()
        _ = um
        let other = ToolExecutor(editor: h.editor)

        _ = await h.runRaw("set_clip_properties", args: ["clipIds": ["c1"], "volumeDb": -12.0])
        _ = await other.execute(name: "set_clip_properties", args: ["clipIds": ["c1"], "volumeDb": -6.0])

        let refused = await h.runRaw("undo")
        #expect(refused.isError)
        #expect(ToolHarness.textOf(refused).contains("changed after action"))
        #expect(abs(h.editor.timeline.tracks[0].clips[0].volume - VolumeScale.linearFromDb(-6)) < 0.0001)
    }

    @Test func undoReportsAlreadyUndoneAfterNativeUndo() async throws {
        let (h, um) = harness()
        _ = await h.runRaw("set_clip_properties", args: ["clipIds": ["c1"], "volumeDb": -6.0])

        um.undo()

        #expect(h.editor.timeline.tracks[0].clips[0].volume == 1.0)
        let result = try await h.runOK("undo") as? [String: Any]
        #expect(result?["status"] as? String == "alreadyUndone")
    }

    @Test func reportsNothingToUndoAfterRead() async throws {
        let (h, um) = harness()
        _ = um
        _ = await h.runRaw("get_timeline") // a read is not an edit
        #expect(await h.runRaw("undo").isError == true)
    }

    @Test func undoNeverRevertsTheUsersEdit() async throws {
        let (h, um) = harness()
        _ = um
        _ = await h.runRaw("ripple_delete_ranges", args: ["clipId": "c1", "ranges": [[40, 50]]])
        h.editor.withTimelineSwap(actionName: "Trim Clip") {
            h.editor.timeline.tracks[0].clips[0].durationFrames = 20
        }
        let afterUserEdit = h.editor.timeline
        let result = await h.runRaw("undo")
        #expect(result.isError)
        #expect(h.editor.timeline == afterUserEdit)
    }

    @Test func undoByActionIdRevertsAnOlderEditOnAnUntouchedTimeline() async throws {
        let (h, um) = harness()
        _ = um
        let original = h.editor.timeline
        let other = try #require(h.editor.duplicateTimeline(original.id, activate: false))
        let otherClip = try #require(h.editor.timeline(for: other)?.tracks[0].clips[0].id)
        let first = try await h.runOK("set_clip_properties", args: ["clipIds": ["c1"], "volumeDb": -6.0]) as? [String: Any]
        let actionId = try #require(first?["actionId"] as? String)
        _ = try await h.runOK("set_clip_properties", args: ["timelineId": other, "clipIds": [otherClip], "volumeDb": -3.0])

        let undone = try await h.runOK("undo", args: ["actionId": actionId]) as? [String: Any]
        #expect(undone?["status"] as? String == "undone")
        #expect(h.editor.timeline(for: original.id) == original)
        #expect(h.editor.timeline(for: other)?.tracks[0].clips[0].volume != 1.0)
        let revertId = try #require(undone?["actionId"] as? String)

        let again = try await h.runOK("undo", args: ["actionId": actionId]) as? [String: Any]
        #expect(again?["status"] as? String == "alreadyUndone")
        _ = try await h.runOK("undo", args: ["actionId": revertId])
        #expect(abs(h.editor.timeline.tracks[0].clips[0].volume - VolumeScale.linearFromDb(-6)) < 0.0001)
    }

    @Test func backgroundTimelineEditKeepsTheUsersTab() async throws {
        let (h, um) = harness()
        _ = um
        let visible = h.editor.activeTimelineId
        let background = try #require(h.editor.duplicateTimeline(visible, activate: false))
        let clipId = try #require(h.editor.timeline(for: background)?.tracks[0].clips[0].id)

        let result = try await h.runOK("set_clip_properties", args: [
            "timelineId": background, "clipIds": [clipId], "volumeDb": -6.0,
        ]) as? [String: Any]

        #expect(h.editor.activeTimelineId == visible)
        #expect(h.editor.timeline.tracks[0].clips[0].volume == 1.0)
        #expect(h.editor.timeline(for: background)?.tracks[0].clips[0].volume != 1.0)
        let actionId = try #require(result?["actionId"] as? String)
        _ = try await h.runOK("undo", args: ["actionId": actionId])
        #expect(h.editor.timeline(for: background)?.tracks[0].clips[0].volume == 1.0)
        #expect(h.editor.activeTimelineId == visible)
    }

    @Test func clipsOfAnotherTimelineAreNotFound() async throws {
        let (h, um) = harness()
        _ = um
        let background = h.editor.createTimeline(activate: false)
        let result = await h.runRaw("set_clip_properties", args: [
            "timelineId": background, "clipIds": ["c1"], "volumeDb": -6.0,
        ])
        #expect(result.isError)
        #expect(h.editor.timeline.tracks[0].clips[0].volume == 1.0)
    }

    @Test func inAppChatRejectsAnotherProjectId() async {
        let (h, um) = harness()
        _ = um
        let result = await h.runRaw("get_timeline", args: ["projectId": UUID().uuidString])
        #expect(result.isError)
        #expect(ToolHarness.textOf(result).contains("own project"))
    }

    private func text(_ content: [Tool.Content]) throws -> String {
        for item in content {
            if case .text(let text, _, _) = item { return text }
        }
        throw CocoaError(.coderReadCorrupt)
    }
}
