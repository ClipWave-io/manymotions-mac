import Foundation

/// Timeline History: snapshots recorded after edits, named checkpoints, and restore.
extension EditorViewModel {

    enum TimelineHistoryError: Error, Equatable, CustomStringConvertible {
        case invalidName
        case snapshotNotFound(String)
        case notNamed(String)
        case notAuthor(String)
        case editedSince(String)

        var description: String {
            switch self {
            case .invalidName: "Snapshot names must be 1–\(TimelineHistorySnapshot.maximumNameLength) characters without control characters."
            case .snapshotNotFound(let id): "Snapshot not found: \(id)"
            case .notNamed(let id): "Only named snapshots can be deleted: \(id)"
            case .notAuthor(let id): "Snapshot \(id) was saved by someone else; only its author can delete it."
            case .editedSince(let who): "The timeline was edited by \(who) after this snapshot was saved. Ask the user before discarding that work."
            }
        }
    }

    func snapshots(forTimeline timelineId: String) -> [TimelineHistorySnapshot] {
        timelineHistory.filter { $0.timelineId == timelineId }
    }

    func loadTimelineHistory(_ history: [TimelineHistorySnapshot]) {
        timelineHistory = TimelineHistorySnapshot.pruned(history)
        for timeline in timelines where !timelineHistory.contains(where: { $0.timelineId == timeline.id }) {
            timelineHistory.append(TimelineHistorySnapshot(
                timelineId: timeline.id, actionName: "Open Project", createdAt: Date(), timeline: timeline
            ))
        }
    }

    /// Records the active timeline after a committed edit, skipping states identical to the latest snapshot.
    func recordHistorySnapshot(actionName: String) {
        let current = timeline
        if let latest = timelineHistory.last(where: { $0.timelineId == current.id }), latest.timeline == current {
            return
        }
        timelineHistory.append(TimelineHistorySnapshot(
            timelineId: current.id, actionName: actionName, createdAt: Date(), timeline: current,
            author: TimelineHistorySnapshot.currentAuthor
        ))
        timelineHistory = TimelineHistorySnapshot.pruned(timelineHistory)
    }

    @discardableResult
    func createNamedSnapshot(_ rawName: String, timelineId: String? = nil) throws(TimelineHistoryError) -> TimelineHistorySnapshot {
        guard let name = TimelineHistorySnapshot.normalizedName(rawName) else { throw .invalidName }
        let target = timelineId.flatMap { self.timeline(for: $0) } ?? timeline
        let snapshot = TimelineHistorySnapshot(
            timelineId: target.id, name: name, actionName: "Save Snapshot", createdAt: Date(), timeline: target,
            author: TimelineHistorySnapshot.currentAuthor
        )
        timelineHistory.append(snapshot)
        timelineHistory = TimelineHistorySnapshot.pruned(timelineHistory)
        return snapshot
    }

    func deleteNamedSnapshot(id: String, requireAuthor author: String? = nil) throws(TimelineHistoryError) {
        guard let snapshot = timelineHistory.first(where: { $0.id == id }) else { throw .snapshotNotFound(id) }
        guard snapshot.isNamed else { throw .notNamed(id) }
        if let author, snapshot.author != author { throw .notAuthor(id) }
        timelineHistory.removeAll { $0.id == id }
    }

    /// Restores a snapshot as one undoable edit; a deleted timeline comes back as a new tab.
    /// Returns false when the timeline already matches the snapshot.
    /// Authors other than `author` whose edits to the snapshot's timeline came after it was saved.
    func otherAuthorsSince(snapshotId: String, author: String) -> [String] {
        guard let index = timelineHistory.firstIndex(where: { $0.id == snapshotId }) else { return [] }
        let timelineId = timelineHistory[index].timelineId
        let later = timelineHistory[(index + 1)...].filter { $0.timelineId == timelineId && !$0.isNamed }
        var seen = Set<String>()
        return later.compactMap(\.author).filter { $0 != author && seen.insert($0).inserted }
    }

    @discardableResult
    func restoreSnapshot(id: String, activate: Bool = true) throws(TimelineHistoryError) -> Bool {
        guard let snapshot = timelineHistory.first(where: { $0.id == id }) else { throw .snapshotNotFound(id) }
        if timelines.contains(where: { $0.id == snapshot.timelineId }) {
            if activate { activateTimeline(snapshot.timelineId) }
            guard self.timeline(for: snapshot.timelineId) != snapshot.timeline else { return false }
            undo.perform("Restore Snapshot") {
                performOnBackgroundTimeline(snapshot.timelineId) {
                    withTimelineSwap(actionName: "Restore Snapshot") {
                        timeline = snapshot.timeline
                    }
                }
            }
        } else {
            undo.perform("Restore Snapshot") {
                timelines.append(snapshot.timeline)
                registerRemoveUndo(for: snapshot.timelineId, actionName: "Restore Snapshot")
                if activate { activateTimeline(snapshot.timelineId) }
            }
        }
        selectedClipIds.removeAll()
        return true
    }
}
