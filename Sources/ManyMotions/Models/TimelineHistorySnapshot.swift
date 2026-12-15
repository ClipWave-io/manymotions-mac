import Foundation

/// One Timeline History entry: a full copy of a timeline after an edit, or a named checkpoint.
struct TimelineHistorySnapshot: Codable, Sendable, Equatable, Identifiable {
    var id: String = UUID().uuidString
    var timelineId: String
    /// Set for snapshots a user or the Agent named; automatic snapshots have none.
    var name: String?
    /// Undo action name of the edit that produced an automatic snapshot.
    var actionName: String
    var createdAt: Date
    var timeline: Timeline
    /// Who made it: `user`, or `agent:<session>` / `mcp:<session>` for an agent session.
    var author: String?

    var isNamed: Bool { name != nil }

    static let userAuthor = "user"

    /// Author of edits made in the current task context.
    static var currentAuthor: String {
        guard let origin = Analytics.origin, origin.source == "agent" || origin.source == "mcp" else { return userAuthor }
        return "\(origin.source):\(origin.sessionID)"
    }

    static let maximumNameLength = 100
    static let automaticLimit = 40
    static let namedLimit = 100

    static func normalizedName(_ raw: String) -> String? {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= maximumNameLength,
              name.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        return name
    }

    /// Keeps every named snapshot (up to its cap) and the newest automatic ones, oldest first.
    static func pruned(_ history: [TimelineHistorySnapshot]) -> [TimelineHistorySnapshot] {
        let named = history.filter(\.isNamed).suffix(namedLimit)
        let automatic = history.filter { !$0.isNamed }.suffix(automaticLimit)
        let keep = Set(named.map(\.id)).union(automatic.map(\.id))
        return history.filter { keep.contains($0.id) }
    }
}
