import CoreFoundation
import Foundation

struct ToolError: Error { let message: String; init(_ m: String) { self.message = m } }

/// Shared by the MCP server and the in-app agent.
/// Tool implementations live in the `ToolExecutor+*.swift` extension files.
@MainActor
final class ToolExecutor {
    // In-app chat stays with the editor owned by its project window.
    private weak var inAppEditor: EditorViewModel?
    // External MCP observes the frontmost project only to guard writes.
    let frontmostProjectProvider: (() -> VideoProject?)?
    // External MCP stays on this project until manage_project rebinds it.
    private weak var boundProject: VideoProject?
    private var mcpClientInfo: MCPClientInfo?
    private(set) var mcpSessionActivation = Analytics.SessionActivation()
    private let analyticsSessionID = UUID().uuidString
    /// Identity this executor's edits carry in the action ledger and snapshot authorship.
    var ledgerAuthor: String { analyticsSessionID }
    let exportQueue: ExportQueue
    let skillStore: SkillStore
    let assetLibrary: AssetLibrary
    /// Voice library search; tests replace it to avoid the network.
    var voiceFetch: VoiceLibrary.Fetch = VoiceLibrary.liveFetch
    let visualSearchModel: any VisualSearchModelLoading

    var editor: EditorViewModel? {
        frontmostProjectProvider == nil ? inAppEditor : sessionProject?.editorViewModel
    }

    var sessionProject: VideoProject? {
        guard frontmostProjectProvider != nil,
              let project = boundProject,
              AppState.shared.openProjects.contains(where: { $0 === project }) else { return nil }
        return project
    }

    var frontmostProject: VideoProject? { frontmostProjectProvider?() }

    init(
        editor: EditorViewModel,
        exportQueue: ExportQueue = .shared,
        skillStore: SkillStore = .shared,
        assetLibrary: AssetLibrary = .shared,
        visualSearchModel: any VisualSearchModelLoading = VisualModelLoader.shared
    ) {
        self.inAppEditor = editor
        self.frontmostProjectProvider = nil
        self.exportQueue = exportQueue
        self.skillStore = skillStore
        self.assetLibrary = assetLibrary
        self.visualSearchModel = visualSearchModel
    }

    init(
        projectProvider: @escaping () -> VideoProject?,
        exportQueue: ExportQueue = .shared,
        visualSearchModel: any VisualSearchModelLoading = VisualModelLoader.shared
    ) {
        let project = projectProvider()
        self.inAppEditor = nil
        self.frontmostProjectProvider = projectProvider
        self.boundProject = project
        self.exportQueue = exportQueue
        self.skillStore = .shared
        self.assetLibrary = .shared
        self.visualSearchModel = visualSearchModel
    }

    func bindProject(_ project: VideoProject?) {
        guard frontmostProjectProvider != nil else { return }
        boundProject = project
        lastTranscriptSession = nil
    }

    func setMCPClientInfo(_ clientInfo: MCPClientInfo) {
        mcpClientInfo = clientInfo
    }

    var feedbackState = FeedbackState()
    /// Set by a call whose change must not get its own actionId (an undo-stack revert).
    var skipsActionRecording = false
    var lastTranscriptSession: TranscriptSession?

    func execute(
        name: String,
        args: [String: Any],
        source: String = "agent",
        sessionID: String? = nil
    ) async -> ToolResult {
        let origin = Analytics.Origin(source: source, sessionID: sessionID ?? analyticsSessionID)
        return await Analytics.$origin.withValue(origin) {
            await executeWithOrigin(name: name, args: args, origin: origin)
        }
    }

    static func droppingAutofilledBlanks(from args: [String: Any]) -> [String: Any] {
        args.filter { !($0.value is NSNull) && ($0.value as? String) != "" }
    }

    private func executeWithOrigin(
        name: String,
        args: [String: Any],
        origin: Analytics.Origin
    ) async -> ToolResult {
        let args = Self.droppingAutofilledBlanks(from: args)
        let started = ContinuousClock.now
        guard let tool = ToolName(rawValue: name),
              origin.source != "mcp"
                || ToolDefinitions.mcpServer.contains(where: { $0.name == tool }) else {
            let result = ToolResult.error("Unknown tool: \(name)")
            captureToolAnalytics(
                toolName: name,
                origin: origin,
                projectId: editor?.projectId,
                result: result,
                started: started,
                failureReason: "unknown_tool"
            )
            return result
        }
        activateMCPSessionIfNeeded(source: origin.source, toolName: tool.rawValue)

        // project tools act on AppState before editor is available
        switch tool {
        case .manageProject, .getAccount, .manageAccount, .getUsage, .getSkills, .getMotionTemplates, .searchVoices, .getAssets,
             .manageAssets, .runAgentPrompt:
            let result: ToolResult
            do {
                switch tool {
                case .runAgentPrompt:
                    let scope = try resolveScope(tool, args)
                    result = try await runAgentPrompt(scope.args, editor: scope.editor, source: origin.source)
                case .getAccount: result = try getAccount(args)
                case .manageAccount: result = try manageAccount(args)
                case .getUsage: result = try await getUsage(args)
                case .getSkills: result = try getSkills(args)
                case .getMotionTemplates: result = try getMotionTemplates(args)
                case .searchVoices: result = try await searchVoices(args)
                case .getAssets, .manageAssets:
                    let scope = try resolveScope(tool, args)
                    result = tool == .getAssets
                        ? try getAssets(scope.args)
                        : try manageAssets(scope.args, editor: scope.editor)
                default: result = await manageProject(args)
                }
            } catch {
                result = .error((error as? ToolError)?.message ?? error.localizedDescription)
            }
            captureToolAnalytics(
                toolName: tool.rawValue,
                origin: origin,
                projectId: editor?.projectId,
                result: result,
                started: started
            )
            return result
        default:
            break
        }

        let scope: CallScope
        do {
            scope = try resolveScope(tool, args)
        } catch {
            let result = ToolResult.error((error as? ToolError)?.message ?? error.localizedDescription)
            captureToolAnalytics(
                toolName: tool.rawValue,
                origin: origin,
                projectId: editor?.projectId,
                result: result,
                started: started,
                failureReason: "scope_invalid"
            )
            return result
        }
        if !scope.isExplicitProject, !Self.canReadInactiveProject(tool), let error = projectFocusError() {
            let result = ToolResult.error(error)
            captureToolAnalytics(
                toolName: tool.rawValue,
                origin: origin,
                projectId: editor?.projectId,
                result: result,
                started: started,
                failureReason: "project_inactive"
            )
            return result
        }

        guard let editor = scope.editor else {
            let result = ToolResult.error("Editor not available")
            captureToolAnalytics(
                toolName: tool.rawValue,
                origin: origin,
                projectId: nil,
                result: result,
                started: started,
                failureReason: "editor_unavailable"
            )
            return result
        }
        let visibleTimelineId = editor.activeTimelineId
        let targetTimelineId = scope.timelineId ?? visibleTimelineId
        let nonAgentMutationRevisionBefore = editor.nonAgentTimelineMutationRevision
        let before = editor.timelines
        let mediaBefore = editor.mediaManifest
        let issuedTokensBefore = editor.undo.issuedTokenCount
        let idsBefore = currentIdUniverse(editor)
        var result: ToolResult
        var readRevision: Int?
        Log.agent.notice(
            "tool start name=\(tool.rawValue)",
            telemetry: "Agent tool started",
            data: ["tool": tool.rawValue, "projectId": editor.projectId ?? "unknown"]
        )
        do {
            if targetTimelineId == visibleTimelineId {
                let resolved = try expandingIdPrefixes(in: scope.args, editor: editor)
                readRevision = editor.beginAgentTimelineRead(
                    timelineReadActivity(for: tool, args: resolved, editor: editor)
                )
            }
            result = try await run(tool, editor, scope.args, onTimeline: targetTimelineId)
        } catch let err as ToolError {
            result = .error(err.message)
        } catch {
            result = .error(error.localizedDescription)
        }
        if let readRevision {
            editor.endAgentTimelineRead(readRevision, succeeded: !result.isError)
        }
        let timelineChanged = editor.timelines != before
        if !result.isError,
           timelineChanged,
           tool.publishesTimelineChanges,
           targetTimelineId == visibleTimelineId,
           editor.nonAgentTimelineMutationRevision == nonAgentMutationRevisionBefore,
           editor.activeTimelineId == visibleTimelineId,
           let previousTimeline = before.first(where: { $0.id == visibleTimelineId }) {
            publishAgentChanges(
                before: previousTimeline,
                after: editor.timeline,
                editor: editor
            )
        }
        let recordsAction = !skipsActionRecording
        skipsActionRecording = false
        if !result.isError, recordsAction,
           let actionId = editor.agentActions.record(
               author: ledgerAuthor,
               timelinesBefore: before,
               timelinesAfter: editor.timelines,
               changedMedia: editor.mediaManifest != mediaBefore,
               stackTokens: editor.undo.undoTokens.filter { $0 >= issuedTokensBefore },
               isRevert: tool == .undo
           ) {
            result = result.addingField("actionId", actionId)
        }
        feedbackState.record(result, for: tool)
        let elapsed = started.duration(to: .now).seconds
        let telemetry = result.isError ? "Agent tool failed" : "Agent tool finished"
        let payload: Telemetry.Payload = [
            "tool": tool.rawValue,
            "durationSeconds": elapsed,
            "timelineChanged": timelineChanged
        ]
        if result.isError {
            Log.agent.warning(
                "tool failed name=\(tool.rawValue) duration=\(elapsed)",
                telemetry: telemetry,
                data: payload
            )
        } else {
            Log.agent.notice(
                "tool ok name=\(tool.rawValue) duration=\(elapsed)",
                telemetry: telemetry,
                data: payload
            )
        }
        captureToolAnalytics(
            toolName: tool.rawValue,
            origin: origin,
            projectId: editor.projectId,
            result: result,
            started: started,
            timelineChanged: timelineChanged
        )
        // Shorten on pre ∪ post ids: new ids and just-removed ids both stay short.
        return await shorteningIds(in: result, editor: editor, alsoKnown: idsBefore)
    }

    private func activateMCPSessionIfNeeded(source: String, toolName: String) {
        guard source == "mcp", mcpSessionActivation.activate() else { return }
        Analytics.capture(.mcpSessionActivated, properties: mcpSessionActivationProperties(toolName: toolName))
    }

    func mcpSessionActivationProperties(toolName: String) -> Analytics.Payload {
        var properties: Analytics.Payload = [
            "source": "mcp",
            "session_id": analyticsSessionID,
            "tool_name": toolName,
        ]
        if let mcpClientInfo {
            properties["client_info"] = mcpClientInfo.payload
        }
        return properties
    }

    private func projectFocusError() -> String? {
        guard frontmostProjectProvider != nil else { return nil }
        let session = sessionProject
        let frontmost = frontmostProject
        guard session !== frontmost else { return nil }
        let sessionName = session?.displayName ?? boundProject?.displayName ?? "no project"
        let frontmostName = frontmost?.displayName ?? "no project"
        return "This session is on '\(sessionName)', but '\(frontmostName)' is active in ManyMotions. Activate '\(sessionName)' or call manage_project with action='open' before making changes."
    }

    private static func canReadInactiveProject(_ tool: ToolName) -> Bool {
        switch tool {
        case .getTimeline, .inspectTimeline, .reviewEdit, .getMedia, .inspectMedia, .searchMedia,
             .getMulticam, .getTranscript, .detectBeats, .detectScenes, .inspectColor, .listModels, .sendFeedback,
             .getAccount, .getUsage, .manageAccount:
            true
        default:
            false
        }
    }

    private func captureToolAnalytics(
        toolName: String,
        origin: Analytics.Origin,
        projectId: String?,
        result: ToolResult,
        started: ContinuousClock.Instant? = nil,
        timelineChanged: Bool? = nil,
        failureReason: String? = nil
    ) {
        var payload: [String: Any] = [
            "tool_name": toolName,
            "source": origin.source,
            "project_id": projectId ?? "unknown",
            "session_id": origin.sessionID,
            "status": result.isError ? "failed" : "finished",
        ]
        if let started {
            payload["tool_duration_seconds"] = durationSeconds(since: started)
        }
        if let timelineChanged {
            payload["timeline_changed"] = timelineChanged
        }
        if let failureReason = failureReason ?? (result.isError ? "tool_error" : nil) {
            payload["failure_reason"] = failureReason
        }
        if let errorMessage = Self.sanitizedToolErrorMessage(result) {
            payload["error_message"] = errorMessage
        }
        Analytics.capture(.agentToolCalled, properties: payload)
    }

    static func sanitizedToolErrorMessage(_ result: ToolResult) -> String? {
        guard result.isError else { return nil }
        let message = result.content.compactMap { block -> String? in
            guard case .text(let text) = block else { return nil }
            return text
        }.joined(separator: "\n")
        guard !message.isEmpty else { return nil }
        return String(message.prefix(2_048))
            .replacingOccurrences(
                of: #"(?:https?|file)://[^\s\"']+"#,
                with: "[url redacted]",
                options: .regularExpression
            )
            .replacingOccurrences(
                of: #"/(?:Users|Volumes|private|tmp)(?:/[^\r\n]*)?"#,
                with: "[path redacted]",
                options: .regularExpression
            )
    }

    private func durationSeconds(since started: ContinuousClock.Instant) -> Double {
        let duration = started.duration(to: .now)
        return Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
    }

    private func run(
        _ tool: ToolName,
        _ editor: EditorViewModel,
        _ args: [String: Any],
        onTimeline timelineId: String
    ) async throws -> ToolResult {
        guard timelineId != editor.activeTimelineId else {
            let resolved = try expandingIdPrefixes(in: args, editor: editor)
            if let result = try runSynchronously(tool, editor, resolved) { return result }
            return try await runAsynchronously(tool, editor, resolved)
        }
        if let result = try editor.performOnBackgroundTimeline(timelineId, {
            try runSynchronously(tool, editor, try expandingIdPrefixes(in: args, editor: editor))
        }) {
            return result
        }
        // A suspending tool can't edit a hidden timeline safely, so it shows that timeline while it runs.
        let visibleId = editor.activeTimelineId
        editor.activateTimeline(timelineId)
        defer {
            if editor.activeTimelineId == timelineId, editor.timeline(for: visibleId) != nil {
                editor.activateTimeline(visibleId)
            }
        }
        return try await runAsynchronously(tool, editor, try expandingIdPrefixes(in: args, editor: editor))
    }

    /// Tools that never suspend; nil for the ones `runAsynchronously` handles.
    private func runSynchronously(_ tool: ToolName, _ editor: EditorViewModel, _ args: [String: Any]) throws -> ToolResult? {
        switch tool {
        case .getTimeline: return try getTimeline(editor, args)
        case .getMedia: return try getMedia(editor, args)
        case .applyColor: return try applyColor(editor, args)
        case .applyEffect: return try applyEffect(editor, args)
        case .denoiseAudio: return try denoiseAudio(editor, args)
        case .addClips: return try addClips(editor, args)
        case .insertClips: return try insertClips(editor, args)
        case .removeClips: return try removeClips(editor, args)
        case .manageClipLinks: return try manageClipLinks(editor, args)
        case .manageTracks: return try manageTracks(editor, args)
        case .moveClips: return try moveClips(editor, args)
        case .applyLayout: return try applyLayout(editor, args)
        case .swapClipMedia: return try swapClipMedia(editor, args)
        case .setClipProperties: return try setClipProperties(editor, args)
        case .copyClipSettings: return try copyClipSettings(editor, args)
        case .setKeyframes: return try setKeyframes(editor, args)
        case .editSpeed: return try editSpeed(editor, args)
        case .applyMotion: return try applyMotion(editor, args)
        case .addTransitions: return try addTransitions(editor, args)
        case .splitClips: return try splitClips(editor, args)
        case .rippleDeleteRanges: return try rippleDeleteRanges(editor, args)
        case .removeSilence: return try removeSilence(editor, args)
        case .changeCam: return try changeCam(editor, args)
        case .getMulticam: return try getMulticam(editor, args)
        case .undo: return try undo(editor, args)
        case .addTexts: return try addTexts(editor, args)
        case .updateText: return try updateText(editor, args)
        case .manageExports: return try manageExports(editor, args)
        case .generateVideo: return try generate(editor, args, type: .video)
        case .generateImage: return try generate(editor, args, type: .image)
        case .upscaleMedia: return try upscaleMedia(editor, args)
        case .listModels: return listModels(args)
        case .organizeMedia: return try organizeMedia(editor, args)
        case .setProjectSettings: return try setProjectSettings(editor, args)
        case .createTimeline: return try createTimeline(editor, args)
        case .setActiveTimeline: return try setActiveTimeline(editor, args)
        case .manageMarkers: return try manageMarkers(editor, args)
        case .manageSnapshots: return try manageSnapshots(editor, args)
        case .manageComments: return try manageComments(editor, args)
        default: return nil
        }
    }

    private func runAsynchronously(_ tool: ToolName, _ editor: EditorViewModel, _ args: [String: Any]) async throws -> ToolResult {
        switch tool {
        case .inspectMedia: return try await inspectMedia(editor, args)
        case .captureFrame: return try await captureFrame(editor, args)
        case .getTranscript: return try await getTranscript(editor, args)
        case .detectBeats: return try await detectBeats(editor, args)
        case .detectScenes: return try await detectScenes(editor, args)
        case .inspectTimeline: return try await inspectTimeline(editor, args)
        case .reviewEdit: return try await reviewEdit(editor, args)
        case .searchMedia: return try await searchMedia(editor, args)
        case .inspectColor: return try await inspectColor(editor, args)
        case .manageMasks: return try await manageMasks(editor, args)
        case .subjectFront: return try await subjectFront(editor, args)
        case .removeWords: return try await removeWords(editor, args)
        case .syncClips: return try await syncClips(editor, args)
        case .manageMulticam: return try await manageMulticam(editor, args)
        case .addCaptions: return try await addCaptions(editor, args)
        case .exportProject: return try await exportProject(editor, args)
        case .generateAudio: return try await generateAudio(editor, args)
        case .importMedia: return try await importMedia(editor, args)
        case .sendFeedback: return try await sendFeedback(editor, args)
        case .saveSkill: return try await saveSkill(editor, args)
        case .applyMotionTemplate: return try await applyMotionTemplate(editor, args)
        case .checkLottie: return try await checkLottie(editor, args)
        case .manageProject: return await manageProject(args)
        default:
            throw ToolError("\(tool.rawValue) has no implementation.")
        }
    }


    // Shared helpers used by tool extensions in other files.

    func asset(_ id: String, editor: EditorViewModel, label: String = "Media asset") throws -> MediaAsset {
        guard let asset = editor.mediaAssets.first(where: { $0.id == id }) else {
            throw ToolError("\(label) not found: \(id)")
        }
        return asset
    }

    /// Media asset, or a synthetic stand-in when `id` names a timeline (nest insertion).
    func clipSource(_ id: String, editor: EditorViewModel, path: String) throws -> MediaAsset {
        if let existing = editor.mediaAssets.first(where: { $0.id == id }) {
            guard existing.type != .subtitle else {
                throw ToolError("\(path): '\(id)' is a subtitle file and can't be placed as a clip. Use add_captions with subtitleMediaRef to place its cues as captions.")
            }
            return existing
        }
        guard let child = editor.timeline(for: id) else {
            throw ToolError("\(path): media asset or timeline not found: \(id)")
        }
        if let reason = editor.nestBlockReason(childId: id) {
            throw ToolError("\(path): \(reason)")
        }
        let stand = MediaAsset(
            id: child.id,
            url: URL(fileURLWithPath: "/dev/null"),
            type: .sequence,
            name: child.name,
            duration: Double(child.totalFrames) / Double(editor.timeline.fps)
        )
        stand.sourceWidth = child.width
        stand.sourceHeight = child.height
        stand.hasAudio = child.hasAudioClips
        return stand
    }

    nonisolated static func jsonString(_ obj: Any) -> String? {
        guard let data = try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys]) else { return nil }
        return String(data: data, encoding: .utf8)
    }

}

private extension Duration {
    var seconds: Double { Double(components.seconds) + Double(components.attoseconds) / 1e18 }
}

/// Throws if `entry` carries any keys outside `allowed`. `path` prefixes the error (e.g. "entries[3]").
func validateUnknownKeys(_ entry: [String: Any], allowed: Set<String>, path: String) throws {
    let unknown = Set(entry.keys).subtracting(allowed)
    guard unknown.isEmpty else {
        let allowedFields = allowed.isEmpty ? "none" : allowed.sorted().joined(separator: ", ")
        throw ToolError("\(path): unknown field(s) '\(unknown.sorted().joined(separator: "', '"))'. Allowed: \(allowedFields).")
    }
}

protocol DecodableToolArgs: Decodable {
    static var allowedKeys: Set<String> { get }
}

func decodeToolArgs<T: DecodableToolArgs>(_ dict: [String: Any], path: String) throws -> T {
    try validateUnknownKeys(dict, allowed: T.allowedKeys, path: path)
    if let badPath = firstNonFiniteNumberPath(in: dict, path: path) {
        throw ToolError("\(badPath): value must be finite")
    }
    let data: Data
    do { data = try JSONSerialization.data(withJSONObject: dict) }
    catch { throw ToolError("\(path): could not re-serialize args (\(error.localizedDescription))") }
    do {
        return try JSONDecoder().decode(T.self, from: data)
    } catch let e as DecodingError {
        throw ToolError(formatDecodingError(e, path: path))
    } catch {
        throw ToolError("\(path): \(error.localizedDescription)")
    }
}

private func firstNonFiniteNumberPath(in value: Any, path: String) -> String? {
    if let d = value as? Double, !d.isFinite { return path }
    if let n = value as? NSNumber, !n.doubleValue.isFinite { return path }
    if let arr = value as? [Any] {
        for (i, v) in arr.enumerated() {
            if let p = firstNonFiniteNumberPath(in: v, path: "\(path)[\(i)]") { return p }
        }
    }
    if let dict = value as? [String: Any] {
        for (k, v) in dict {
            if let p = firstNonFiniteNumberPath(in: v, path: "\(path).\(k)") { return p }
        }
    }
    return nil
}

private func formatDecodingError(_ error: DecodingError, path: String) -> String {
    func prefix(_ ctx: DecodingError.Context) -> String {
        let trail = ctx.codingPath.map { k in
            k.intValue.map { "[\($0)]" } ?? ".\(k.stringValue)"
        }.joined()
        return path + trail
    }
    switch error {
    case .keyNotFound(let key, let ctx):
        return "\(prefix(ctx)): missing required field '\(key.stringValue)'"
    case .typeMismatch(let type, let ctx):
        return "\(prefix(ctx)): expected \(type), got something else"
    case .valueNotFound(let type, let ctx):
        return "\(prefix(ctx)): missing required \(type) value"
    case .dataCorrupted(let ctx):
        return "\(prefix(ctx)): \(ctx.debugDescription)"
    @unknown default:
        return "\(path): \(error.localizedDescription)"
    }
}

func parseColorHex(_ hex: String?, path: String) throws -> TextStyle.RGBA? {
    guard let hex else { return nil }
    guard let c = TextStyle.RGBA(hex: hex) else {
        throw ToolError("\(path): invalid color '\(hex)'. Expected '#RGB', '#RRGGBB', or '#RRGGBBAA'.")
    }
    return c
}

func parseAlignment(_ raw: String?, path: String) throws -> TextStyle.Alignment? {
    guard let raw else { return nil }
    guard let a = TextStyle.Alignment(rawValue: raw) else {
        throw ToolError("\(path): invalid alignment '\(raw)'. Expected 'left', 'center', or 'right'.")
    }
    return a
}

func isJSONBoolean(_ value: Any) -> Bool {
    guard let number = value as? NSNumber else { return value is Bool }
    return CFGetTypeID(number) == CFBooleanGetTypeID()
}

// Untrusted Double→Int: nil on NaN/Inf/overflow instead of trapping.
func safeInt(_ d: Double) -> Int? { Int(exactly: d.rounded(.towardZero)) }

/// Strict JSON integer parsing for identifiers and indexes. Unlike `Dictionary.int`,
/// this rejects fractional numbers and numeric strings.
func exactJSONInt(_ raw: Any?) -> Int? {
    guard let raw, !isJSONBoolean(raw) else { return nil }
    if let value = raw as? Int { return value }
    guard let value = (raw as? NSNumber)?.doubleValue else { return nil }
    return Int(exactly: value)
}

// Clamp before converting so the Int(...) can't overflow.
func clampInt(_ d: Double, min lo: Int, max hi: Int) -> Int {
    if d.isNaN || d <= Double(lo) { return lo }
    if d >= Double(hi) { return hi }
    return Int(d.rounded())
}

extension Dictionary where Key == String, Value == Any {
    func string(_ key: String) -> String? {
        if let v = self[key] as? String, !v.isEmpty { return v }
        return nil
    }
    func int(_ key: String) -> Int? {
        guard let raw = self[key], !isJSONBoolean(raw) else { return nil }
        if let v = raw as? Int { return v }
        if let v = raw as? Double { return safeInt(v) }
        if let v = raw as? NSNumber { return safeInt(v.doubleValue) }
        if let v = raw as? String { return Int(v) }
        return nil
    }
    func double(_ key: String) -> Double? {
        guard let raw = self[key], !isJSONBoolean(raw) else { return nil }
        if let v = raw as? Double { return v }
        if let v = raw as? Int { return Double(v) }
        if let v = raw as? NSNumber { return v.doubleValue }
        if let v = raw as? String { return Double(v) }
        return nil
    }
    func bool(_ key: String) -> Bool? {
        if let v = self[key] as? Bool { return v }
        if let v = self[key] as? NSNumber { return v.boolValue }
        if let v = self[key] as? String { return Bool(v) }
        return nil
    }
    func stringArray(_ key: String) -> [String] {
        (self[key] as? [Any])?.compactMap { $0 as? String } ?? []
    }
    func requireString(_ key: String) throws -> String {
        guard let v = self[key] as? String else { throw ToolError("Missing required argument: \(key)") }
        return v
    }
    func requireInt(_ key: String) throws -> Int {
        guard let v = int(key) else { throw ToolError("Missing required argument: \(key)") }
        return v
    }
}
