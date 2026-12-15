import Foundation

/// Who made an edit or wrote a comment: `user`, or `agent:<session>` / `mcp:<session>` for an agent session.
enum EditAuthor {
    static let user = "user"

    /// Author of work done in the current task context.
    static var current: String {
        guard let origin = Analytics.origin, origin.source == "agent" || origin.source == "mcp" else { return user }
        return "\(origin.source):\(origin.sessionID)"
    }

    static func isAgent(_ author: String?) -> Bool {
        author.map { $0.hasPrefix("agent:") || $0.hasPrefix("mcp:") } ?? false
    }

    /// Stable machine label for tool output.
    static func agentLabel(_ author: String?, relativeTo caller: String) -> String {
        guard let author else { return "unknown" }
        if author == caller { return "you" }
        if author == user { return "user" }
        return author.hasPrefix("agent:") ? "inAppAgent" : "otherAgent"
    }

    /// Localized label for the UI.
    @MainActor static func displayName(_ author: String?) -> String {
        guard let author, author != user else { return L10n.string("You") }
        return author.hasPrefix("agent:") ? L10n.string("Agent") : L10n.string("External Agent")
    }
}

/// One entry in a comment thread.
struct CommentReply: Codable, Sendable, Equatable, Hashable, Identifiable {
    var id: String = UUID().uuidString
    var author: String
    var text: String
    var createdAt: Date = Date()
}

/// A review comment on a video or audio asset, anchored in source time so it follows the media.
struct MediaComment: Codable, Sendable, Equatable, Hashable, Identifiable {
    var id: String = UUID().uuidString
    var author: String
    var text: String
    var startSeconds: Double
    var durationSeconds: Double = 0
    var status: TimelineMarker.Status = .open
    var replies: [CommentReply] = []
    var createdAt: Date = Date()
}
