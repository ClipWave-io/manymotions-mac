import Foundation

fileprivate struct ManageSnapshotsInput: DecodableToolArgs {
    let action: String
    let name: String?
    let snapshotId: String?
    let timelineId: String?
    static let allowedKeys: Set<String> = ["action", "name", "snapshotId", "timelineId"]
}

extension ToolExecutor {
    // MARK: manage_snapshots

    func manageSnapshots(_ editor: EditorViewModel, _ args: [String: Any]) throws -> ToolResult {
        let input: ManageSnapshotsInput = try decodeToolArgs(args, path: "manage_snapshots")
        let timelineId = try input.timelineId.map { try Self.resolveTimelineId($0, in: editor) } ?? editor.activeTimelineId
        let author = TimelineHistorySnapshot.currentAuthor
        switch input.action {
        case "list":
            let rows = editor.snapshots(forTimeline: timelineId).reversed().map(Self.snapshotRow)
            return try snapshotJSON(["timelineId": timelineId, "snapshots": Array(rows)])
        case "save":
            guard let name = input.name else { throw ToolError("save requires 'name'.") }
            let snapshot: TimelineHistorySnapshot
            do {
                snapshot = try editor.createNamedSnapshot(name, timelineId: timelineId)
            } catch {
                throw ToolError(error.description)
            }
            return try snapshotJSON(["status": "saved", "snapshot": Self.snapshotRow(snapshot)])
        case "restore":
            let snapshot = try snapshot(input.snapshotId, timelineId: timelineId, editor: editor, action: "restore")
            let others = editor.otherAuthorsSince(snapshotId: snapshot.id, author: author)
            guard others.isEmpty else {
                throw ToolError(EditorViewModel.TimelineHistoryError.editedSince(others.map(Self.authorLabel).joined(separator: ", ")).description)
            }
            let changed: Bool
            do {
                changed = try editor.restoreSnapshot(id: snapshot.id, activate: false)
            } catch {
                throw ToolError(error.description)
            }
            var payload: [String: Any] = [
                "status": changed ? "restored" : "alreadyRestored",
                "snapshotId": snapshot.id,
                "timelineId": snapshot.timelineId,
            ]
            let known = Set(editor.mediaAssets.map(\.id))
            let offline = Set(snapshot.timeline.tracks.flatMap(\.clips).map(\.mediaRef))
                .filter { !$0.isEmpty && !known.contains($0) && editor.timeline(for: $0) == nil }
            if !offline.isEmpty {
                payload["warnings"] = ["\(offline.count) clip source(s) were removed from the project since this snapshot; those clips come back offline."]
            }
            if changed { payload["note"] = "Clip and track ids may have changed; re-read get_timeline before editing." }
            return try snapshotJSON(payload)
        case "delete":
            let snapshot = try snapshot(input.snapshotId, timelineId: timelineId, editor: editor, action: "delete")
            do {
                try editor.deleteNamedSnapshot(id: snapshot.id, requireAuthor: author)
            } catch {
                throw ToolError(error.description)
            }
            return try snapshotJSON(["status": "deleted", "snapshotId": snapshot.id])
        default:
            throw ToolError("Unknown action '\(input.action)'. Expected save, list, restore, or delete.")
        }
    }

    private func snapshot(_ id: String?, timelineId: String, editor: EditorViewModel, action: String) throws -> TimelineHistorySnapshot {
        guard let id else { throw ToolError("\(action) requires 'snapshotId'.") }
        guard let snapshot = editor.timelineHistory.first(where: { $0.id == id }) else {
            throw ToolError("Snapshot not found: \(id). List them with action='list'.")
        }
        guard snapshot.timelineId == timelineId else {
            throw ToolError("Snapshot \(id) belongs to timeline \(snapshot.timelineId), not \(timelineId).")
        }
        return snapshot
    }

    private func snapshotJSON(_ payload: [String: Any]) throws -> ToolResult {
        guard let json = Self.jsonString(payload) else { throw ToolError("manage_snapshots: failed to encode result") }
        return .ok(json)
    }

    static func authorLabel(_ author: String) -> String {
        if author == TimelineHistorySnapshot.userAuthor { return "the user" }
        if author.hasPrefix("agent:") { return "the in-app agent" }
        return "another MCP agent session"
    }

    private static func snapshotRow(_ snapshot: TimelineHistorySnapshot) -> [String: Any] {
        var row: [String: Any] = [
            "snapshotId": snapshot.id,
            "createdAt": ISO8601DateFormatter().string(from: snapshot.createdAt),
            "author": snapshot.author.map { $0 == TimelineHistorySnapshot.currentAuthor ? "you" : authorLabel($0) } ?? "unknown",
            "totalFrames": snapshot.timeline.totalFrames,
            "clipCount": snapshot.timeline.tracks.reduce(0) { $0 + $1.clips.count },
        ]
        if let name = snapshot.name {
            row["name"] = name
        } else {
            row["edit"] = snapshot.actionName
        }
        return row
    }
}
