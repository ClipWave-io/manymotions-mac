import Foundation

extension ToolExecutor {
    /// Reverts one of this session's own edits by the actionId its receipt returned.
    func undo(_ editor: EditorViewModel, _ args: [String: Any]) throws -> ToolResult {
        try validateUnknownKeys(args, allowed: ["actionId"], path: "undo")
        guard let actionId = args.string("actionId") ?? editor.agentActions.latest(author: ledgerAuthor)?.actionId else {
            throw ToolError("Nothing of yours to undo in this project.")
        }
        guard let entry = editor.agentActions.entry(actionId) else {
            throw ToolError("Unknown actionId '\(actionId)'. Only edits made in this app session can be undone by id.")
        }
        guard entry.author == ledgerAuthor else {
            throw ToolError("Action \(actionId) was made by another agent session; fix forward with editing tools instead.")
        }
        let current = entry.timelineIds.map { editor.timeline(for: $0) }
        let matchesBefore = zip(entry.timelineIds, current).allSatisfy { entry.before[$0] == $1 }
        if entry.reverted || (!entry.changedMedia && matchesBefore) {
            return try undoReceipt(["status": "alreadyUndone", "revertedActionId": actionId])
        }
        let stack = entry.usesRedo ? editor.undo.redoTokens : editor.undo.undoTokens
        if !entry.stackTokens.isEmpty, stack.suffix(entry.stackTokens.count).elementsEqual(entry.stackTokens) {
            let before = editor.timelines
            let mediaBefore = editor.mediaManifest
            // Stepping inside the timeline's scope keeps undo handlers from switching the user's tab.
            let stepped = entry.timelineIds.count == 1
                ? editor.performOnBackgroundTimeline(entry.timelineIds[0]) {
                    editor.undo.stepLatest(tokens: entry.stackTokens, redo: entry.usesRedo)
                }
                : editor.undo.stepLatest(tokens: entry.stackTokens, redo: entry.usesRedo)
            guard stepped else {
                throw ToolError("Refused: the undo history no longer matches action \(actionId). Fix forward with editing tools.")
            }
            editor.agentActions.markReverted(actionId)
            skipsActionRecording = true
            var payload: [String: Any] = ["status": "undone", "revertedActionId": actionId]
            if let revertId = editor.agentActions.record(
                author: ledgerAuthor,
                timelinesBefore: before,
                timelinesAfter: editor.timelines,
                changedMedia: editor.mediaManifest != mediaBefore,
                stackTokens: Array(entry.stackTokens.reversed()),
                isRevert: true,
                usesRedo: !entry.usesRedo
            ) {
                payload["actionId"] = revertId
            }
            return try undoReceipt(payload)
        }
        if entry.changedMedia || entry.changedTimelineSet {
            throw ToolError("Refused: action \(actionId) changed the media library or the set of timelines and is no longer the latest action. Fix forward with editing tools.")
        }
        for (id, timeline) in zip(entry.timelineIds, current) where entry.after[id] != timeline {
            let name = timeline?.name ?? id
            throw ToolError("Refused: timeline '\(name)' changed after action \(actionId) (by the user or another edit). Fix forward with editing tools, or restore a snapshot with manage_snapshots.")
        }
        editor.undo.perform("Undo Agent Edit") {
            for id in entry.timelineIds {
                guard let restored = entry.before[id] else { continue }
                editor.performOnBackgroundTimeline(id) {
                    editor.withTimelineSwap(actionName: "Undo Agent Edit") {
                        editor.timeline = restored
                    }
                }
            }
        }
        editor.agentActions.markReverted(actionId)
        return try undoReceipt([
            "status": "undone",
            "revertedActionId": actionId,
            "timelineIds": entry.timelineIds,
            "note": "Ids and frames from the reverted edit may be stale; re-read get_timeline before editing again.",
        ])
    }

    private func undoReceipt(_ payload: [String: Any]) throws -> ToolResult {
        guard let json = Self.jsonString(payload) else { throw ToolError("undo: failed to encode result") }
        return .ok(json)
    }
}
