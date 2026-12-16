import Foundation

/// Debug builds only: runs a prompt through a project's built-in agent without the chat UI, so evals can be scripted.
@MainActor
final class AgentPromptRuns {
    static let shared = AgentPromptRuns()

    enum State: String { case running, exporting, finished, failed, cancelled }

    final class Run {
        let id: String
        let prompt: String
        let model: AgentModel
        let startedAt = Date()
        weak var editor: EditorViewModel?
        var state: State = .running
        var error: String?
        var finishedAt: Date?
        var exportPath: String?
        var exportError: String?
        var task: Task<Void, Never>?

        init(id: String, prompt: String, model: AgentModel, editor: EditorViewModel) {
            self.id = id
            self.prompt = prompt
            self.model = model
            self.editor = editor
        }
    }

    private(set) var runs: [String: Run] = [:]

    func start(prompt: String, model: AgentModel, editor: EditorViewModel, exportPath: String?) -> Run {
        let run = Run(id: String(UUID().uuidString.prefix(8)).lowercased(), prompt: prompt, model: model, editor: editor)
        runs[run.id] = run
        let service = editor.agentService
        run.task = Task { [weak run] in
            let settings = AgentRunSettings(model: model, reasoningEffort: .medium)
            let failure = await service.runPrompt(prompt, settings: settings)
            guard let run else { return }
            if Task.isCancelled {
                run.state = .cancelled
            } else if let failure {
                run.state = .failed
                run.error = String(describing: failure)
            } else if let exportPath, let editor = run.editor {
                await Self.saveReviewSheets(editor.agentService.messages, beside: exportPath)
                run.state = .exporting
                run.exportError = await Self.export(editor, to: exportPath)
                if run.exportError == nil { run.exportPath = exportPath }
                run.state = .finished
            } else {
                run.state = .finished
            }
            run.finishedAt = Date()
        }
        return run
    }

    func cancel(_ run: Run) {
        run.task?.cancel()
        run.editor?.agentService.cancel()
    }

    /// Writes each review_edit contact sheet the agent saw as `<export>-review<N>.jpg`, so before/after rounds can be compared.
    private static func saveReviewSheets(_ messages: [AgentMessage], beside exportPath: String) async {
        var reviewIds = Set<String>()
        var sheets: [Data] = []
        for message in messages {
            for block in message.blocks {
                if case .toolUse(let id, let name, _) = block, name == ToolName.reviewEdit.rawValue { reviewIds.insert(id) }
                if case .toolResult(let id, let content, _) = block, reviewIds.contains(id) {
                    for case .image(let base64, _) in content {
                        if let data = Data(base64Encoded: base64) { sheets.append(data) }
                    }
                }
            }
        }
        let base = (exportPath as NSString).deletingPathExtension
        await Task.detached(priority: .utility) {
            for (i, data) in sheets.enumerated() {
                try? data.write(to: URL(fileURLWithPath: "\(base)-review\(i + 1).jpg"))
            }
        }.value
    }

    /// Queues an H.264 1080p export of the active timeline and waits for the file.
    private static func export(_ editor: EditorViewModel, to path: String) async -> String? {
        let executor = ToolExecutor(editor: editor)
        let result = await executor.execute(name: ToolName.exportProject.rawValue, args: [
            "mode": "video", "codec": "H.264", "resolution": "1080p", "outputPath": path, "overwrite": true,
        ], source: "runner")
        guard !result.isError,
              case .text(let text)? = result.content.first,
              let data = text.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let rawID = object["jobId"] as? String,
              let jobID = UUID(uuidString: rawID) else {
            return "export_project failed: \(result.content.description.prefix(300))"
        }
        while !Task.isCancelled {
            guard let job = ExportQueue.shared.jobs.first(where: { $0.id == jobID }) else { return "export job vanished" }
            if job.status.isFinished {
                return job.status == .completed ? nil : (job.error ?? job.status.rawValue)
            }
            try? await Task.sleep(for: .seconds(1))
        }
        return "cancelled"
    }

    func payload(_ run: Run, transcriptLimit: Int) -> [String: Any] {
        var out: [String: Any] = [
            "runId": run.id,
            "state": run.state.rawValue,
            "model": run.model.rawValue,
            "elapsedSeconds": Int((run.finishedAt ?? Date()).timeIntervalSince(run.startedAt)),
        ]
        if let error = run.error { out["error"] = error }
        if let exportPath = run.exportPath { out["exportPath"] = exportPath }
        if let exportError = run.exportError { out["exportError"] = exportError }
        guard let messages = run.editor?.agentService.messages else { return out }
        var transcript: [[String: Any]] = []
        var toolCalls = 0
        var assistantTurns = 0
        for message in messages {
            if message.role == .assistant { assistantTurns += 1 }
            for block in message.blocks {
                switch block {
                case .text(let text):
                    transcript.append(["role": message.role.rawValue, "text": text])
                case .toolUse(_, let name, let input):
                    toolCalls += 1
                    transcript.append(["tool": name, "input": String(input.prefix(transcriptLimit))])
                case .toolResult(_, let content, let isError):
                    var texts: [String] = []
                    var images = 0
                    for part in content {
                        switch part {
                        case .text(let t): texts.append(t)
                        case .image, .media: images += 1
                        }
                    }
                    var entry: [String: Any] = ["result": String(texts.joined(separator: "\n").prefix(transcriptLimit))]
                    if isError { entry["error"] = true }
                    if images > 0 { entry["images"] = images }
                    transcript.append(entry)
                default:
                    break
                }
            }
        }
        out["assistantTurns"] = assistantTurns
        out["toolCalls"] = toolCalls
        out["transcript"] = transcript
        return out
    }
}

extension ToolExecutor {
    private static let runAgentPromptAllowedKeys: Set<String> = [
        "action", "prompt", "model", "runId", "exportPath", "waitSeconds", "transcriptLimit",
    ]

    /// start → runId; status (optionally waiting) → state, transcript, export; cancel.
    func runAgentPrompt(_ args: [String: Any], editor: EditorViewModel?, source: String) async throws -> ToolResult {
        #if DEBUG
        guard source == "mcp" else { throw ToolError("run_agent_prompt is only available to external MCP clients.") }
        try validateUnknownKeys(args, allowed: Self.runAgentPromptAllowedKeys, path: "run_agent_prompt")
        let runs = AgentPromptRuns.shared
        let limit = max(80, min(args.int("transcriptLimit") ?? 400, 20_000))
        let run: AgentPromptRuns.Run
        switch args.string("action") ?? "start" {
        case "start":
            guard let editor else { throw ToolError("No project is bound; call manage_project first.") }
            let prompt = try args.requireString("prompt")
            let rawModel = args.string("model") ?? AgentModel.defaultModel.rawValue
            guard let model = AgentModel(rawValue: rawModel) else {
                throw ToolError("Unknown model '\(rawModel)'. Use one of: \(AgentModel.allCases.map(\.rawValue).joined(separator: ", ")).")
            }
            guard !editor.agentService.isStreaming else { throw ToolError("This project's agent is already running.") }
            run = runs.start(prompt: prompt, model: model, editor: editor, exportPath: args.string("exportPath"))
        case "status", "cancel":
            let id = try args.requireString("runId")
            guard let found = runs.runs[id] else { throw ToolError("Unknown runId \(id).") }
            run = found
            if args.string("action") == "cancel" { runs.cancel(run) }
        default:
            throw ToolError("action must be start, status, or cancel.")
        }
        let deadline = Date().addingTimeInterval(Double(max(0, min(args.int("waitSeconds") ?? 0, 540))))
        while [.running, .exporting].contains(run.state), Date() < deadline, !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1))
        }
        guard let json = Self.jsonString(runs.payload(run, transcriptLimit: limit)) else {
            throw ToolError("Failed to encode run.")
        }
        return .ok(json)
        #else
        throw ToolError("run_agent_prompt is only available in debug builds.")
        #endif
    }
}
