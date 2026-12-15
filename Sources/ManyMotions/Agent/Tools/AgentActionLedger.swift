import Foundation

/// Agent edits made in this app session, keyed by the actionId their receipts return, so `undo` can
/// revert exactly one of the caller's own edits.
@MainActor
final class AgentActionLedger {
    struct Entry {
        let actionId: String
        /// Executor session that made the edit; only it may undo by id.
        let author: String
        let before: [String: Timeline]
        let after: [String: Timeline]
        let changedMedia: Bool
        let changedTimelineSet: Bool
        /// Undo-stack tokens of the action's groups (redo-stack tokens for an undo-stack revert), oldest first.
        let stackTokens: [Int]
        /// Made by `undo`; a no-id undo skips it so it doesn't redo.
        let isRevert: Bool
        /// An undo-stack revert: undoing it while it is still latest redoes the stack instead.
        let usesRedo: Bool
        var reverted = false

        var timelineIds: [String] { Array(Set(before.keys).union(after.keys)).sorted() }
    }

    static let capacity = 200
    private var entries: [Entry] = []

    func record(
        author: String,
        timelinesBefore: [Timeline],
        timelinesAfter: [Timeline],
        changedMedia: Bool,
        stackTokens: [Int],
        isRevert: Bool = false,
        usesRedo: Bool = false
    ) -> String? {
        let beforeById = Dictionary(timelinesBefore.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let afterById = Dictionary(timelinesAfter.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let touched = Set(beforeById.keys).union(afterById.keys).filter { beforeById[$0] != afterById[$0] }
        guard !touched.isEmpty || changedMedia else { return nil }
        let entry = Entry(
            actionId: "act_" + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(10).lowercased(),
            author: author,
            before: beforeById.filter { touched.contains($0.key) },
            after: afterById.filter { touched.contains($0.key) },
            changedMedia: changedMedia,
            changedTimelineSet: Set(beforeById.keys) != Set(afterById.keys),
            stackTokens: stackTokens,
            isRevert: isRevert,
            usesRedo: usesRedo
        )
        entries.append(entry)
        if entries.count > Self.capacity { entries.removeFirst(entries.count - Self.capacity) }
        return entry.actionId
    }

    func entry(_ actionId: String) -> Entry? {
        entries.last { $0.actionId == actionId }
    }

    func latest(author: String) -> Entry? {
        entries.last { $0.author == author && !$0.reverted && !$0.isRevert }
    }

    func markReverted(_ actionId: String) {
        guard let index = entries.lastIndex(where: { $0.actionId == actionId }) else { return }
        entries[index].reverted = true
    }
}
