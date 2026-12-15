import Foundation

extension ToolExecutor {
    struct CallScope {
        let editor: EditorViewModel?
        /// Tool arguments without the scope keys the executor consumed.
        let args: [String: Any]
        let timelineId: String?
        let isExplicitProject: Bool
    }

    /// Resolves `projectId` and, for timeline tools, `timelineId`; both default to this session's project and visible timeline.
    func resolveScope(_ tool: ToolName, _ args: [String: Any]) throws -> CallScope {
        let target = tool.target
        guard target != .none else {
            return CallScope(editor: editor, args: args, timelineId: nil, isExplicitProject: false)
        }
        var args = args
        let projectId = try scopeString(args.removeValue(forKey: "projectId"), key: "projectId")
        let editor = try projectId.map(editorForProject) ?? self.editor
        var timelineId: String?
        if target == .timeline, let raw = try scopeString(args.removeValue(forKey: "timelineId"), key: "timelineId") {
            guard let editor else { throw ToolError("Editor not available") }
            timelineId = try Self.resolveTimelineId(raw, in: editor)
        }
        return CallScope(editor: editor, args: args, timelineId: timelineId, isExplicitProject: projectId != nil)
    }

    private func scopeString(_ value: Any?, key: String) throws -> String? {
        guard let value else { return nil }
        guard let string = value as? String, !string.isEmpty else {
            throw ToolError("\(key) must be a non-empty string.")
        }
        return string
    }

    private func editorForProject(_ projectId: String) throws -> EditorViewModel {
        guard frontmostProjectProvider != nil else {
            guard let editor, Self.idMatches(projectId, editor.projectId) else {
                throw ToolError("This chat works on its own project only; projectId '\(projectId)' is a different project.")
            }
            return editor
        }
        let matches = AppState.shared.openProjects.filter { Self.idMatches(projectId, $0.editorViewModel.projectId) }
        guard matches.count == 1 else {
            throw ToolError(matches.isEmpty
                ? "Project '\(projectId)' isn't open. Call manage_project with action='list', then action='open'."
                : "projectId '\(projectId)' matches several open projects; pass the full id.")
        }
        return matches[0].editorViewModel
    }

    static func resolveTimelineId(_ raw: String, in editor: EditorViewModel) throws -> String {
        let ids = editor.timelines.map(\.id)
        if ids.contains(raw) { return raw }
        let matches = raw.count >= 8 ? ids.filter { $0.hasPrefix(raw) } : []
        guard matches.count == 1 else {
            throw ToolError(matches.isEmpty
                ? "Timeline not found: \(raw). get_media lists this project's timelines."
                : "Ambiguous timelineId '\(raw)'; pass the full id from get_media.")
        }
        return matches[0]
    }

    private static func idMatches(_ requested: String, _ id: String?) -> Bool {
        guard let id else { return false }
        if requested.caseInsensitiveCompare(id) == .orderedSame { return true }
        return requested.count >= 8 && id.lowercased().hasPrefix(requested.lowercased())
    }
}

extension ToolResult {
    /// Adds a top-level field to a JSON-object receipt, or appends it as a JSON line to a text one.
    func addingField(_ key: String, _ value: String) -> ToolResult {
        guard !isError, let index = content.firstIndex(where: { if case .text = $0 { true } else { false } }),
              case .text(let text) = content[index] else { return self }
        var blocks = content
        if let data = text.data(using: .utf8),
           var object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            object[key] = value
            if let json = ToolExecutor.jsonString(object) {
                blocks[index] = .text(json)
                return ToolResult(content: blocks, isError: false)
            }
        }
        blocks[index] = .text(text + "\n" + (ToolExecutor.jsonString([key: value]) ?? ""))
        return ToolResult(content: blocks, isError: false)
    }
}

extension EditorViewModel {
    /// Current index of a track named by its stable id on the timeline the call targets.
    func trackIndex(forAgentTrackId trackId: String, path: String) throws -> Int {
        guard let index = timeline.tracks.firstIndex(where: { $0.id == trackId }) else {
            throw ToolError("\(path): track not found on this timeline: \(trackId). Read trackIds with get_timeline.")
        }
        return index
    }
}
