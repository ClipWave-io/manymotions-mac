import Foundation

/// Review comments: threads on timeline markers (frame-anchored) and on video/audio assets (source-time anchored).
/// The Comments UI and the Agent share these operations.
extension EditorViewModel {
    enum CommentError: Error, Equatable, CustomStringConvertible {
        case emptyText
        case textTooLong
        case notFound(String)
        case notAuthor(String)
        case invalidAnchor
        case unsupportedMedia(String)

        var description: String {
            switch self {
            case .emptyText: "Comment text can't be empty."
            case .textTooLong: "Comment text is limited to \(TimelineMarker.maximumCommentLength) characters."
            case .notFound(let id): "Comment not found: \(id)"
            case .notAuthor(let id): "Comment \(id) was written by someone else; reply to it instead of changing it."
            case .invalidAnchor: "The comment's position must be a non-negative start with a non-negative duration inside the media."
            case .unsupportedMedia(let id): "Comments attach to video or audio media only: \(id)"
            }
        }
    }

    static func validatedCommentText(_ raw: String) throws(CommentError) -> String {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw .emptyText }
        guard text.count <= TimelineMarker.maximumCommentLength else { throw .textTooLong }
        return text
    }

    // MARK: - Timeline comments

    @discardableResult
    func createTimelineComment(text: String, startFrame: Int, durationFrames: Int, author: String) throws -> TimelineMarker {
        let text = try Self.validatedCommentText(text)
        let firstLine = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
        let marker = TimelineMarker(
            name: String(firstLine.prefix(60)),
            startFrame: startFrame,
            durationFrames: durationFrames,
            color: TimelineMarker.defaultColor,
            comment: text,
            status: .open,
            author: author
        )
        do {
            return try changeTimelineMarkers(creates: [marker], actionName: "Add Comment").created.first ?? marker
        } catch {
            throw CommentError.invalidAnchor
        }
    }

    @discardableResult
    func replyToTimelineComment(id: String, text: String, author: String) throws -> TimelineMarker {
        var marker = try timelineComment(id)
        marker.replies.append(CommentReply(author: author, text: try Self.validatedCommentText(text)))
        return try commitTimelineComment(marker, actionName: "Reply to Comment")
    }

    @discardableResult
    func updateTimelineComment(
        id: String,
        text: String? = nil,
        startFrame: Int? = nil,
        durationFrames: Int? = nil,
        status: TimelineMarker.Status? = nil,
        author: String
    ) throws -> TimelineMarker {
        var marker = try timelineComment(id)
        if let text {
            guard !EditAuthor.isAgent(author) || marker.author == author else { throw CommentError.notAuthor(id) }
            marker.comment = try Self.validatedCommentText(text)
        }
        if let startFrame { marker.startFrame = startFrame }
        if let durationFrames { marker.durationFrames = durationFrames }
        if let status { marker.status = status }
        return try commitTimelineComment(marker, actionName: "Edit Comment")
    }

    func deleteTimelineComment(id: String, author: String) throws {
        let marker = try timelineComment(id)
        guard !EditAuthor.isAgent(author) || marker.author == author else { throw CommentError.notAuthor(id) }
        _ = try changeTimelineMarkers(deleteIds: [id], actionName: "Delete Comment")
    }

    private func timelineComment(_ id: String) throws(CommentError) -> TimelineMarker {
        guard let marker = timelineMarker(id: id) else { throw .notFound(id) }
        return marker
    }

    private func commitTimelineComment(_ marker: TimelineMarker, actionName: String) throws -> TimelineMarker {
        do {
            _ = try changeTimelineMarkers(updates: [marker], actionName: actionName)
        } catch {
            throw CommentError.invalidAnchor
        }
        return timelineMarker(id: marker.id) ?? marker
    }

    // MARK: - Media comments

    func mediaComment(_ id: String) -> (asset: MediaAsset, comment: MediaComment)? {
        for asset in mediaAssets {
            if let comment = asset.comments.first(where: { $0.id == id }) { return (asset, comment) }
        }
        return nil
    }

    @discardableResult
    func createMediaComment(
        assetId: String,
        text: String,
        startSeconds: Double,
        durationSeconds: Double,
        author: String
    ) throws -> MediaComment {
        guard let asset = mediaAssets.first(where: { $0.id == assetId }) else { throw CommentError.notFound(assetId) }
        guard asset.type == .video || asset.type == .audio else { throw CommentError.unsupportedMedia(assetId) }
        let anchor = try Self.mediaCommentAnchor(start: startSeconds, duration: durationSeconds, asset: asset)
        let comment = MediaComment(
            author: author,
            text: try Self.validatedCommentText(text),
            startSeconds: anchor.start,
            durationSeconds: anchor.duration
        )
        setMediaComments(asset.comments + [comment], forAssetId: assetId, actionName: "Add Comment")
        return comment
    }

    @discardableResult
    func replyToMediaComment(id: String, text: String, author: String) throws -> MediaComment {
        guard let found = mediaComment(id) else { throw CommentError.notFound(id) }
        let asset = found.asset
        var comment = found.comment
        comment.replies.append(CommentReply(author: author, text: try Self.validatedCommentText(text)))
        replaceMediaComment(comment, in: asset, actionName: "Reply to Comment")
        return comment
    }

    @discardableResult
    func updateMediaComment(
        id: String,
        text: String? = nil,
        startSeconds: Double? = nil,
        durationSeconds: Double? = nil,
        status: TimelineMarker.Status? = nil,
        author: String
    ) throws -> MediaComment {
        guard let found = mediaComment(id) else { throw CommentError.notFound(id) }
        let asset = found.asset
        var comment = found.comment
        if let text {
            guard !EditAuthor.isAgent(author) || comment.author == author else { throw CommentError.notAuthor(id) }
            comment.text = try Self.validatedCommentText(text)
        }
        if startSeconds != nil || durationSeconds != nil {
            let anchor = try Self.mediaCommentAnchor(
                start: startSeconds ?? comment.startSeconds,
                duration: durationSeconds ?? comment.durationSeconds,
                asset: asset
            )
            comment.startSeconds = anchor.start
            comment.durationSeconds = anchor.duration
        }
        if let status { comment.status = status }
        replaceMediaComment(comment, in: asset, actionName: "Edit Comment")
        return comment
    }

    func deleteMediaComment(id: String, author: String) throws {
        guard let (asset, comment) = mediaComment(id) else { throw CommentError.notFound(id) }
        guard !EditAuthor.isAgent(author) || comment.author == author else { throw CommentError.notAuthor(id) }
        setMediaComments(asset.comments.filter { $0.id != id }, forAssetId: asset.id, actionName: "Delete Comment")
    }

    /// Snaps to the nearest source frame so the comment lands where the viewer shows it.
    private static func mediaCommentAnchor(start: Double, duration: Double, asset: MediaAsset) throws(CommentError) -> (start: Double, duration: Double) {
        guard start.isFinite, duration.isFinite, start >= 0, duration >= 0,
              asset.duration <= 0 || start + duration <= asset.duration + 1e-6 else { throw .invalidAnchor }
        let fps = max(1, asset.sourceFPS ?? 30)
        let snappedStart = (start * fps).rounded() / fps
        let snappedDuration = (duration * fps).rounded() / fps
        return (snappedStart, snappedDuration)
    }

    private func replaceMediaComment(_ comment: MediaComment, in asset: MediaAsset, actionName: String) {
        let next = asset.comments.map { $0.id == comment.id ? comment : $0 }
        setMediaComments(next, forAssetId: asset.id, actionName: actionName)
    }

    private func setMediaComments(_ comments: [MediaComment], forAssetId id: String, actionName: String) {
        guard let index = mediaAssets.firstIndex(where: { $0.id == id }) else { return }
        let previous = mediaAssets[index].comments
        guard previous != comments else { return }
        mediaAssets[index].comments = comments
        if let entry = mediaManifest.entries.firstIndex(where: { $0.id == id }) {
            mediaManifest.entries[entry].comments = comments.isEmpty ? nil : comments
        }
        undo.register(actionName, withTarget: self) { vm in
            vm.setMediaComments(previous, forAssetId: id, actionName: actionName)
        }
    }
}
