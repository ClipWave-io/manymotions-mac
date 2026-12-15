import Foundation
import MCP
import Testing
@testable import ManyMotions

@Suite("Timeline History")
@MainActor
struct TimelineHistoryTests {
    private func makeEditor() -> (EditorViewModel, UndoManager) {
        let editor = EditorViewModel()
        editor.timeline = Fixtures.timeline(tracks: [Fixtures.videoTrack(clips: [
            Fixtures.clip(id: "a", start: 0, duration: 60),
            Fixtures.clip(id: "b", mediaRef: "media-2", start: 60, duration: 30),
        ])])
        editor.loadTimelineHistory([])
        let manager = UndoManager()
        editor.undo.attach(manager)
        return (editor, manager)
    }

    @Test func committedEditsRecordSnapshotsAndUnchangedStatesAreSkipped() {
        let (editor, manager) = makeEditor()
        let baseline = editor.snapshots(forTimeline: editor.activeTimelineId)
        #expect(baseline.count == 1)
        editor.removeClips(ids: ["b"])
        editor.recordHistorySnapshot(actionName: "Duplicate")
        let entries = editor.snapshots(forTimeline: editor.activeTimelineId)
        #expect(entries.count == 2)
        #expect(entries.last?.actionName == "Remove Clip")
        #expect(entries.last?.timeline == editor.timeline)
        withExtendedLifetime(manager) {}
    }

    @Test func restoreIsOneUndoableEditThatIsRecordedToo() throws {
        let (editor, manager) = makeEditor()
        let original = editor.timeline
        let baselineId = try #require(editor.snapshots(forTimeline: original.id).first?.id)
        editor.removeClips(ids: ["a"])
        let edited = editor.timeline
        #expect(try editor.restoreSnapshot(id: baselineId))
        #expect(editor.timeline == original)
        #expect(editor.snapshots(forTimeline: original.id).last?.actionName == "Restore Snapshot")
        manager.undo()
        #expect(editor.timeline == edited)
        #expect(try editor.restoreSnapshot(id: baselineId))
        #expect(try editor.restoreSnapshot(id: baselineId) == false)
    }

    @Test func namedSnapshotsValidateNamesAndSurvivePruning() throws {
        let (editor, _) = makeEditor()
        #expect(throws: EditorViewModel.TimelineHistoryError.invalidName) { try editor.createNamedSnapshot("   ") }
        let named = try editor.createNamedSnapshot("Before color")
        for i in 0..<(TimelineHistorySnapshot.automaticLimit + 5) {
            editor.timeline.tracks[0].clips[0].opacity = Double(i) / 100
            editor.recordHistorySnapshot(actionName: "Change Opacity")
        }
        #expect(editor.timelineHistory.contains { $0.id == named.id })
        #expect(editor.timelineHistory.filter { !$0.isNamed }.count == TimelineHistorySnapshot.automaticLimit)
        let automatic = try #require(editor.timelineHistory.first { !$0.isNamed })
        #expect(throws: EditorViewModel.TimelineHistoryError.notNamed(automatic.id)) { try editor.deleteNamedSnapshot(id: automatic.id) }
        try editor.deleteNamedSnapshot(id: named.id)
        #expect(!editor.timelineHistory.contains { $0.id == named.id })
    }

    @Test func historyPersistsInTheProjectFile() throws {
        let (editor, _) = makeEditor()
        _ = try editor.createNamedSnapshot("Rough cut")
        let data = try JSONEncoder().encode(editor.projectFileSnapshot())
        let reloaded = EditorViewModel()
        reloaded.applyProjectFile(try ProjectFile.decode(data))
        #expect(reloaded.timelineHistory == editor.timelineHistory)
    }

    @Test func mcpListCreateRestoreAndDelete() async throws {
        let harness = ToolHarness(timeline: Fixtures.timeline(tracks: [Fixtures.videoTrack(clips: [
            Fixtures.clip(id: "a", start: 0, duration: 60),
        ])]))
        let manager = UndoManager()
        harness.editor.undo.attach(manager)
        harness.editor.loadTimelineHistory([])
        try await MCPTestSession.run(harness) { client in
            let created = try MCPTestSession.payload(try await client.callTool(name: "manage_snapshots", arguments: [
                "action": .string("save"), "name": .string("Before trim"),
            ]).content)
            let snapshotId = try #require((created["snapshot"] as? [String: Any])?["snapshotId"] as? String)

            let remove = try await client.callTool(name: "remove_clips", arguments: ["clipIds": .array([.string("a")])])
            #expect(remove.isError != true)
            #expect(harness.editor.clipFor(id: "a") == nil)

            let listed = try MCPTestSession.payload(try await client.callTool(name: "manage_snapshots", arguments: [
                "action": .string("list"),
            ]).content)
            let rows = try #require(listed["snapshots"] as? [[String: Any]])
            #expect(rows.first?["edit"] != nil)
            #expect(rows.contains { $0["name"] as? String == "Before trim" })

            let restored = try await client.callTool(name: "manage_snapshots", arguments: [
                "action": .string("restore"), "snapshotId": .string(snapshotId),
            ])
            #expect(restored.isError != true)
            #expect(harness.editor.clipFor(id: "a") != nil)

            let badName = try await client.callTool(name: "manage_snapshots", arguments: [
                "action": .string("save"), "name": .string(""),
            ])
            #expect(badName.isError == true)

            #expect((try await client.callTool(name: "undo")).isError != true)
            #expect(harness.editor.clipFor(id: "a") == nil)

            let deleted = try await client.callTool(name: "manage_snapshots", arguments: [
                "action": .string("delete"), "snapshotId": .string(snapshotId),
            ])
            #expect(deleted.isError != true)
            #expect(!harness.editor.timelineHistory.contains { $0.id == snapshotId })
        }
    }

    @Test func agentRestoreRefusesAfterTheUserEditedAndKeepsTheTab() async throws {
        let harness = ToolHarness(timeline: Fixtures.timeline(tracks: [Fixtures.videoTrack(clips: [
            Fixtures.clip(id: "a", start: 0, duration: 60),
        ])]))
        let manager = UndoManager()
        harness.editor.undo.attach(manager)
        harness.editor.loadTimelineHistory([])
        let visible = harness.editor.activeTimelineId
        let other = try #require(harness.editor.duplicateTimeline(visible, activate: false))
        try await MCPTestSession.run(harness) { client in
            let saved = try MCPTestSession.payload(try await client.callTool(name: "manage_snapshots", arguments: [
                "action": .string("save"), "name": .string("Copy"), "timelineId": .string(other),
            ]).content)
            let snapshotId = try #require((saved["snapshot"] as? [String: Any])?["snapshotId"] as? String)
            harness.editor.performOnBackgroundTimeline(other) {
                harness.editor.withTimelineSwap(actionName: "Trim Clip") {
                    harness.editor.timeline.tracks[0].clips[0].durationFrames = 20
                }
            }
            let refused = try await client.callTool(name: "manage_snapshots", arguments: [
                "action": .string("restore"), "snapshotId": .string(snapshotId), "timelineId": .string(other),
            ])
            #expect(refused.isError == true)
            #expect(harness.editor.activeTimelineId == visible)
        }
    }
}
