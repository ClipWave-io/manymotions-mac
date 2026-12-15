import Foundation
import MCP
import Testing
@testable import ManyMotions

@Suite("MCP comments")
@MainActor
struct MCPCommentTests {
    private func harness() -> ToolHarness {
        let h = ToolHarness(timeline: Fixtures.timeline(tracks: [
            Fixtures.videoTrack(clips: [Fixtures.clip(id: "clip", start: 0, duration: 100)]),
        ]))
        h.editor.undo.attach(UndoManager())
        return h
    }

    @Test func timelineThreadCreateReplyResolveReadBackAndUndo() async throws {
        let h = harness()
        let timelineId = h.editor.activeTimelineId
        try await MCPTestSession.run(h) { client in
            let created = try MCPTestSession.payload(try await client.callTool(name: "manage_comments", arguments: [
                "action": .string("create"), "timelineId": .string(timelineId),
                "text": .string("Tighten this pause"), "startFrame": .int(20), "durationFrames": .int(10),
            ]).content)
            let comment = try #require(created["comment"] as? [String: Any])
            let id = try #require(comment["commentId"] as? String)
            #expect(comment["author"] as? String == "you")

            let replied = try MCPTestSession.payload(try await client.callTool(name: "manage_comments", arguments: [
                "action": .string("reply"), "commentId": .string(id), "text": .string("Removed 8 frames of silence."),
            ]).content)
            #expect(((replied["comment"] as? [String: Any])?["replies"] as? [[String: Any]])?.count == 1)

            let invalid = try await client.callTool(name: "manage_comments", arguments: [
                "action": .string("reply"), "commentId": .string(id), "text": .string("  "),
            ])
            #expect(invalid.isError == true)

            let read = try MCPTestSession.payload(try await client.callTool(name: "get_timeline").content)
            let marker = try #require((read["markers"] as? [[String: Any]])?.first)
            #expect(marker["comment"] as? String == "Tighten this pause")
            #expect((marker["replies"] as? [[String: Any]])?.first?["text"] as? String == "Removed 8 frames of silence.")

            let resolved = try await client.callTool(name: "manage_comments", arguments: [
                "action": .string("update"), "commentId": .string(id), "status": .string("resolved"),
            ])
            #expect(resolved.isError != true, "\(resolved.content)")
            let fullId = try #require(h.editor.timeline.markers.first { $0.id.hasPrefix(id) }?.id)
            #expect(h.editor.timelineMarker(id: fullId)?.status == .resolved)
            #expect((try await client.callTool(name: "undo")).isError != true)
            #expect(h.editor.timelineMarker(id: fullId)?.status == .open)
        }
    }

    @Test func agentCannotRewriteOrDeleteTheUsersComment() async throws {
        let h = harness()
        let marker = try h.editor.createTimelineComment(text: "Warmer grade here", startFrame: 5, durationFrames: 0, author: EditAuthor.user)
        try await MCPTestSession.run(h) { client in
            let rewrite = try await client.callTool(name: "manage_comments", arguments: [
                "action": .string("update"), "commentId": .string(marker.id), "text": .string("Done"),
            ])
            #expect(rewrite.isError == true)
            let delete = try await client.callTool(name: "manage_comments", arguments: [
                "action": .string("delete"), "commentId": .string(marker.id),
            ])
            #expect(delete.isError == true)
            #expect(h.editor.timelineMarker(id: marker.id)?.comment == "Warmer grade here")
        }
    }

    @Test func mediaCommentsFollowTheAssetAndSnapToFrames() async throws {
        let h = harness()
        let asset = h.makeAsset(name: "shot", type: .video, duration: 10)
        asset.sourceFPS = 25
        try await MCPTestSession.run(h) { client in
            let frames = try await client.callTool(name: "manage_comments", arguments: [
                "action": .string("create"), "mediaRef": .string(asset.id), "text": .string("Logo flashes"),
                "startFrame": .int(3),
            ])
            #expect(frames.isError == true)
            let created = try MCPTestSession.payload(try await client.callTool(name: "manage_comments", arguments: [
                "action": .string("create"), "mediaRef": .string(asset.id), "text": .string("Logo flashes"),
                "startSeconds": .double(1.013),
            ]).content)
            let id = try #require((created["comment"] as? [String: Any])?["commentId"] as? String)
            #expect(asset.comments.first?.startSeconds == 1.0)
            #expect(h.editor.mediaManifest.entries.first { $0.id == asset.id }?.comments?.count == 1)

            _ = try await client.callTool(name: "manage_comments", arguments: [
                "action": .string("reply"), "commentId": .string(id), "text": .string("Masked it"),
            ])
            #expect(asset.comments.first?.replies.count == 1)
            let deleted = try await client.callTool(name: "manage_comments", arguments: [
                "action": .string("delete"), "commentId": .string(id),
            ])
            #expect(deleted.isError != true)
            #expect(asset.comments.isEmpty)
            #expect(h.editor.mediaManifest.entries.first { $0.id == asset.id }?.comments == nil)
        }
    }

    @Test func markerThreadsRoundTripThroughCodable() throws {
        var marker = TimelineMarker(name: "Note", startFrame: 3, comment: "Fix", author: EditAuthor.user)
        marker.replies = [CommentReply(author: "mcp:x", text: "Fixed")]
        let decoded = try JSONDecoder().decode(TimelineMarker.self, from: JSONEncoder().encode(marker))
        #expect(decoded == marker)
    }
}
