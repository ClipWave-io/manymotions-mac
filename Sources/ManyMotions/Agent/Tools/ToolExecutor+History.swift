import Foundation

fileprivate struct ManageHistoryInput: DecodableToolArgs {
    let action: String
    let name: String?
    let snapshotId: String?
    let timelineId: String?
    static let allowedKeys: Set<String> = ["action", "name", "snapshotId", "timelineId"]
}

extension ToolExecutor {
    // MARK: manage_history

    func manageHistory(_ editor: EditorViewModel, _ args: [String: Any]) throws -> ToolResult {
        let input: ManageHistoryInput = try decodeToolArgs(args, path: "manage_history")
        switch input.action {
        case "list":
            let timelineId = input.timelineId ?? editor.activeTimelineId
            let rows = editor.snapshots(forTimeline: timelineId).reversed().map(Self.historyRow)
            return try historyJSON([
                "timelineId": timelineId,
                "snapshots": Array(rows),
            ])
        case "create":
            guard let name = input.name else { throw ToolError("create requires 'name'") }
            let snapshot: TimelineHistorySnapshot
            do {
                snapshot = try editor.createNamedSnapshot(name)
            } catch {
                throw ToolError(error.description)
            }
            return try historyJSON(["created": Self.historyRow(snapshot)])
        case "restore":
            guard let id = input.snapshotId else { throw ToolError("restore requires 'snapshotId'") }
            let snapshot = timelineSnapshot(editor)
            let changed: Bool
            do {
                changed = try editor.restoreSnapshot(id: id)
            } catch {
                throw ToolError(error.description)
            }
            return mutationResult(
                editor,
                since: snapshot,
                extra: ["changed": changed, "snapshotId": id, "timelineId": editor.activeTimelineId],
                notes: changed ? ["Restored; clip ids now match the snapshot — re-read get_timeline before editing."] : ["The timeline already matches this snapshot."]
            )
        case "delete":
            guard let id = input.snapshotId else { throw ToolError("delete requires 'snapshotId'") }
            do {
                try editor.deleteNamedSnapshot(id: id)
            } catch {
                throw ToolError(error.description)
            }
            return try historyJSON(["deleted": id])
        default:
            throw ToolError("Unknown action '\(input.action)'. Expected list, create, restore, or delete.")
        }
    }

    private func historyJSON(_ payload: [String: Any]) throws -> ToolResult {
        guard let json = Self.jsonString(payload) else { throw ToolError("manage_history: failed to encode result") }
        return .ok(json)
    }

    private static func historyRow(_ snapshot: TimelineHistorySnapshot) -> [String: Any] {
        var row: [String: Any] = [
            "snapshotId": snapshot.id,
            "timelineId": snapshot.timelineId,
            "createdAt": ISO8601DateFormatter().string(from: snapshot.createdAt),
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
