import Foundation

/// Timeline History: snapshots recorded after edits, named checkpoints, and restore.
extension EditorViewModel {

    enum TimelineHistoryError: Error, Equatable, CustomStringConvertible {
        case invalidName
        case snapshotNotFound(String)
        case notNamed(String)

        var description: String {
            switch self {
            case .invalidName: "Snapshot names must be 1–\(TimelineHistorySnapshot.maximumNameLength) characters without control characters."
            case .snapshotNotFound(let id): "Snapshot not found: \(id)"
            case .notNamed(let id): "Only named snapshots can be deleted: \(id)"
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
            timelineId: current.id, actionName: actionName, createdAt: Date(), timeline: current
        ))
        timelineHistory = TimelineHistorySnapshot.pruned(timelineHistory)
    }

    @discardableResult
    func createNamedSnapshot(_ rawName: String) throws(TimelineHistoryError) -> TimelineHistorySnapshot {
        guard let name = TimelineHistorySnapshot.normalizedName(rawName) else { throw .invalidName }
        let snapshot = TimelineHistorySnapshot(
            timelineId: activeTimelineId, name: name, actionName: "Save Snapshot", createdAt: Date(), timeline: timeline
        )
        timelineHistory.append(snapshot)
        timelineHistory = TimelineHistorySnapshot.pruned(timelineHistory)
        return snapshot
    }

    func deleteNamedSnapshot(id: String) throws(TimelineHistoryError) {
        guard let snapshot = timelineHistory.first(where: { $0.id == id }) else { throw .snapshotNotFound(id) }
        guard snapshot.isNamed else { throw .notNamed(id) }
        timelineHistory.removeAll { $0.id == id }
    }

    /// Restores a snapshot as one undoable edit; a deleted timeline comes back as a new tab.
    /// Returns false when the timeline already matches the snapshot.
    @discardableResult
    func restoreSnapshot(id: String) throws(TimelineHistoryError) -> Bool {
        guard let snapshot = timelineHistory.first(where: { $0.id == id }) else { throw .snapshotNotFound(id) }
        if timelines.contains(where: { $0.id == snapshot.timelineId }) {
            activateTimeline(snapshot.timelineId)
            guard timeline != snapshot.timeline else { return false }
            undo.perform("Restore Snapshot") {
                withTimelineSwap(actionName: "Restore Snapshot") {
                    timeline = snapshot.timeline
                }
            }
        } else {
            undo.perform("Restore Snapshot") {
                timelines.append(snapshot.timeline)
                registerRemoveUndo(for: snapshot.timelineId, actionName: "Restore Snapshot")
                activateTimeline(snapshot.timelineId)
            }
        }
        selectedClipIds.removeAll()
        return true
    }
}
