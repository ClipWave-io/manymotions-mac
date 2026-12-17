import Foundation

/// Which project and timeline a tool call acts on. Every project tool takes `projectId`;
/// timeline tools also take `timelineId` and run against that timeline without switching the user's tab.
enum ToolTarget {
    case none
    case project
    /// The executor points the call at `timelineId` and strips it before the tool runs.
    case timeline
    /// The tool reads `timelineId` itself (export, snapshots, comments, scene detection).
    case timelineArgument
}

extension ToolName {
    var target: ToolTarget {
        switch self {
        case .manageProject, .listModels, .sendFeedback, .getAccount, .manageAccount, .getUsage, .getSkills, .getMotionTemplates, .searchVoices:
            .none
        case .createTimeline, .manageExports, .getMedia, .searchMedia, .organizeMedia, .undo, .detectBeats,
             .getAssets, .manageAssets, .runAgentPrompt, .checkLottie:
            .project
        case .exportProject, .manageSnapshots, .manageComments, .detectScenes, .setActiveTimeline, .saveSkill:
            .timelineArgument
        default:
            .timeline
        }
    }
}

extension AgentTool {
    /// Adds the shared `projectId` / `timelineId` parameters to a tool's schema.
    func withScopeParameters(includeProject: Bool) -> AgentTool {
        let target = name.target
        guard target != .none else { return self }
        var schema = inputSchema
        var properties = schema["properties"] as? [String: Any] ?? [:]
        if includeProject, properties["projectId"] == nil {
            properties["projectId"] = [
                "type": "string",
                "description": "Project id from manage_project. Omit to use this session's project.",
            ]
        }
        if target == .timeline, properties["timelineId"] == nil {
            properties["timelineId"] = [
                "type": "string",
                "description": "Timeline id from get_media. Omit for the timeline open in the editor. Edits land on that timeline without switching the user's tab.",
            ]
        }
        schema["properties"] = properties
        return AgentTool(name: name, description: description, inputSchema: schema)
    }
}
