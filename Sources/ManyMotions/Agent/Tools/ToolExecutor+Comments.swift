import Foundation

fileprivate struct ManageCommentsInput: DecodableToolArgs {
    let action: String
    let commentId: String?
    let timelineId: String?
    let mediaRef: String?
    let text: String?
    let startFrame: Int?
    let durationFrames: Int?
    let startSeconds: Double?
    let durationSeconds: Double?
    let status: String?
    static let allowedKeys: Set<String> = [
        "action", "commentId", "timelineId", "mediaRef", "text", "startFrame", "durationFrames",
        "startSeconds", "durationSeconds", "status",
    ]
}

extension ToolExecutor {
    // MARK: manage_comments

    func manageComments(_ editor: EditorViewModel, _ args: [String: Any]) throws -> ToolResult {
        let input: ManageCommentsInput = try decodeToolArgs(args, path: "manage_comments")
        let author = EditAuthor.current
        let status: TimelineMarker.Status? = try input.status.map {
            guard $0 == "open" || $0 == "resolved", let status = TimelineMarker.Status(rawValue: $0) else {
                throw ToolError("status must be open or resolved.")
            }
            return status
        }
        let hasFrames = input.startFrame != nil || input.durationFrames != nil
        let hasSeconds = input.startSeconds != nil || input.durationSeconds != nil
        do {
            switch input.action {
            case "create":
                guard input.commentId == nil else { throw ToolError("create takes no commentId.") }
                guard let text = input.text else { throw ToolError("create requires text.") }
                guard (input.timelineId == nil) != (input.mediaRef == nil) else {
                    throw ToolError("Pass exactly one of timelineId or mediaRef.")
                }
                if let mediaRef = input.mediaRef {
                    guard !hasFrames, let start = input.startSeconds else {
                        throw ToolError("Media comments take startSeconds (and optional durationSeconds), not frames.")
                    }
                    let comment = try editor.createMediaComment(
                        assetId: mediaRef, text: text, startSeconds: start,
                        durationSeconds: input.durationSeconds ?? 0, author: author
                    )
                    return try commentJSON(["status": "created", "comment": Self.mediaCommentRow(comment, mediaRef: mediaRef, caller: author)])
                }
                guard !hasSeconds, let start = input.startFrame else {
                    throw ToolError("Timeline comments take startFrame (and optional durationFrames), not seconds.")
                }
                let timelineId = try Self.resolveTimelineId(input.timelineId ?? "", in: editor)
                let marker = try editor.performOnBackgroundTimeline(timelineId) {
                    try editor.createTimelineComment(text: text, startFrame: start, durationFrames: input.durationFrames ?? 0, author: author)
                }
                return try commentJSON(["status": "created", "comment": Self.timelineCommentRow(marker, timelineId: timelineId, caller: author)])
            case "reply":
                guard let id = input.commentId, let text = input.text else { throw ToolError("reply requires commentId and text.") }
                guard input.status == nil, !hasFrames, !hasSeconds, input.mediaRef == nil else {
                    throw ToolError("reply takes only commentId and text.")
                }
                return try applyComment(id: id, editor: editor, timelineHint: input.timelineId, caller: author,
                                        timeline: { try editor.replyToTimelineComment(id: id, text: text, author: author) },
                                        media: { try editor.replyToMediaComment(id: id, text: text, author: author) },
                                        status: "replied")
            case "update":
                guard let id = input.commentId else { throw ToolError("update requires commentId.") }
                guard input.text != nil || status != nil || hasFrames || hasSeconds else {
                    throw ToolError("update needs at least one of text, status, or a new position.")
                }
                return try applyComment(id: id, editor: editor, timelineHint: input.timelineId, caller: author,
                                        timeline: {
                                            guard !hasSeconds else { throw ToolError("Timeline comments move by frames.") }
                                            return try editor.updateTimelineComment(
                                                id: id, text: input.text, startFrame: input.startFrame,
                                                durationFrames: input.durationFrames, status: status, author: author)
                                        },
                                        media: {
                                            guard !hasFrames else { throw ToolError("Media comments move by seconds.") }
                                            return try editor.updateMediaComment(
                                                id: id, text: input.text, startSeconds: input.startSeconds,
                                                durationSeconds: input.durationSeconds, status: status, author: author)
                                        },
                                        status: "updated")
            case "delete":
                guard let id = input.commentId else { throw ToolError("delete requires commentId.") }
                if editor.mediaComment(id) != nil {
                    try editor.deleteMediaComment(id: id, author: author)
                } else {
                    let timelineId = try commentTimeline(id, editor: editor, hint: input.timelineId)
                    try editor.performOnBackgroundTimeline(timelineId) { try editor.deleteTimelineComment(id: id, author: author) }
                }
                return try commentJSON(["status": "deleted", "commentId": id])
            default:
                throw ToolError("action must be create, update, reply, or delete.")
            }
        } catch let error as EditorViewModel.CommentError {
            throw ToolError(error.description)
        }
    }

    private func applyComment(
        id: String,
        editor: EditorViewModel,
        timelineHint: String?,
        caller: String,
        timeline: () throws -> TimelineMarker,
        media: () throws -> MediaComment,
        status: String
    ) throws -> ToolResult {
        if let found = editor.mediaComment(id) {
            let comment = try media()
            return try commentJSON(["status": status, "comment": Self.mediaCommentRow(comment, mediaRef: found.asset.id, caller: caller)])
        }
        let timelineId = try commentTimeline(id, editor: editor, hint: timelineHint)
        let marker = try editor.performOnBackgroundTimeline(timelineId, timeline)
        return try commentJSON(["status": status, "comment": Self.timelineCommentRow(marker, timelineId: timelineId, caller: caller)])
    }

    private func commentTimeline(_ id: String, editor: EditorViewModel, hint: String?) throws -> String {
        if let hint {
            let timelineId = try Self.resolveTimelineId(hint, in: editor)
            guard editor.timeline(for: timelineId)?.markers.contains(where: { $0.id == id }) == true else {
                throw ToolError("Comment \(id) is not on timeline \(timelineId).")
            }
            return timelineId
        }
        guard let timeline = editor.timelines.first(where: { $0.markers.contains { $0.id == id } }) else {
            throw ToolError("Comment not found: \(id). get_timeline and inspect_media list comments.")
        }
        return timeline.id
    }

    private func commentJSON(_ payload: [String: Any]) throws -> ToolResult {
        guard let json = Self.jsonString(payload) else { throw ToolError("manage_comments: failed to encode result") }
        return .ok(json)
    }

    static func threadRows(_ replies: [CommentReply], caller: String) -> [[String: Any]] {
        replies.map {
            ["author": EditAuthor.agentLabel($0.author, relativeTo: caller), "text": $0.text,
             "createdAt": ISO8601DateFormatter().string(from: $0.createdAt)]
        }
    }

    static func timelineCommentRow(_ marker: TimelineMarker, timelineId: String, caller: String) -> [String: Any] {
        var row: [String: Any] = [
            "commentId": marker.id,
            "timelineId": timelineId,
            "startFrame": marker.startFrame,
            "durationFrames": marker.durationFrames,
            "text": marker.comment,
            "author": EditAuthor.agentLabel(marker.author ?? EditAuthor.user, relativeTo: caller),
            "status": marker.status.rawValue,
        ]
        if !marker.replies.isEmpty { row["replies"] = threadRows(marker.replies, caller: caller) }
        return row
    }

    static func mediaCommentRow(_ comment: MediaComment, mediaRef: String, caller: String) -> [String: Any] {
        var row: [String: Any] = [
            "commentId": comment.id,
            "mediaRef": mediaRef,
            "startSeconds": comment.startSeconds,
            "durationSeconds": comment.durationSeconds,
            "text": comment.text,
            "author": EditAuthor.agentLabel(comment.author, relativeTo: caller),
            "status": comment.status.rawValue,
        ]
        if !comment.replies.isEmpty { row["replies"] = threadRows(comment.replies, caller: caller) }
        return row
    }
}
