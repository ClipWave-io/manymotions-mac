import Foundation

/// Shared generate_* options: dry-run quotes, model modes, dubbing languages, and stem separation.
extension ToolExecutor {
    static let stemSeparationMode = "stem-separation"

    /// A quote needs no sign-in or credits; a real generation needs both.
    func requireGenerationAccess(_ args: [String: Any]) throws {
        guard args.bool("dryRun") != true else { return }
        guard AccountService.shared.isSignedIn else {
            throw ToolError("Generation requires signing in to ManyMotions. Tell the user to sign in.")
        }
        guard AccountService.shared.hasCredits else {
            throw ToolError("Out of credits. Tell the user to add credits or subscribe to keep generating.")
        }
    }

    /// The validated request's credit estimate, returned instead of generating when dryRun is set.
    func dryRunQuote(_ args: [String: Any], model: String, credits: Int?, details: [String: Any] = [:]) -> ToolResult? {
        guard args.bool("dryRun") == true else { return nil }
        var payload: [String: Any] = [
            "status": "quote",
            "model": model,
            "note": "Nothing was generated, uploaded, or added to the project.",
        ]
        payload["estimatedCredits"] = credits ?? NSNull()
        if credits == nil { payload["estimateNote"] = "This model is priced on the server; the exact cost shows when the job starts." }
        if AccountService.shared.isSignedIn, case let remaining = AccountService.shared.remainingCredits {
            payload["remainingCredits"] = remaining
            if let credits { payload["enoughCredits"] = remaining >= credits }
        }
        for (key, value) in details { payload[key] = value }
        return .ok(Self.jsonString(payload) ?? "{}")
    }

    func sourceVideoMode(_ args: [String: Any], model: VideoModelConfig) throws -> String? {
        guard let mode = args.string("mode") else { return nil }
        guard model.sourceVideoModes.contains(mode) else {
            let listed = model.sourceVideoModes.isEmpty ? "none" : model.sourceVideoModes.joined(separator: ", ")
            throw ToolError("Model '\(model.id)' has no mode '\(mode)' (modes: \(listed)). list_models shows each model's sourceVideoModes.")
        }
        return mode
    }

    func dubbingLanguage(_ args: [String: Any], model: VideoModelConfig) throws -> String? {
        let language = args.string("targetLanguage")
        guard let languages = model.targetLanguages else {
            if language != nil { throw ToolError("Model '\(model.id)' doesn't dub; targetLanguage applies to models list_models reports with targetLanguages.") }
            return nil
        }
        guard let language else { throw ToolError("Model '\(model.id)' dubs speech: pass targetLanguage, one of \(languages.joined(separator: ", ")).") }
        guard languages.contains(language) else {
            throw ToolError("Model '\(model.id)' can't dub into '\(language)'. Languages: \(languages.joined(separator: ", ")).")
        }
        return language
    }

    func audioMode(_ args: [String: Any], model: AudioModelConfig) throws -> String? {
        guard let mode = args.string("mode") else { return nil }
        guard model.modes.contains(mode) else {
            throw ToolError("Model '\(model.id)' has no mode '\(mode)'. list_models lists each model's modes.")
        }
        return mode
    }

    /// generate_audio with sourceClipId: stem separation of a clip's visible span through ManyMotions.
    func separateStems(_ editor: EditorViewModel, _ args: [String: Any]) throws -> ToolResult {
        guard let clipId = args.string("sourceClipId") else { throw ToolError("sourceClipId must be a clip id string.") }
        guard args["sourceMediaRef"] == nil else { throw ToolError("Pass sourceClipId or sourceMediaRef, not both.") }
        guard let clip = editor.clipFor(id: clipId) else { throw ToolError("Clip not found on this timeline: \(clipId)") }
        guard clip.mediaType == .audio || clip.mediaType == .video else {
            throw ToolError("Stem separation needs an audio or video clip; \(clipId) is \(clip.mediaType.rawValue).")
        }
        let candidates = AudioModelConfig.allModels.filter { $0.modes.contains(Self.stemSeparationMode) }
        let model: AudioModelConfig
        if let requested = args.string("model") {
            guard let match = candidates.first(where: { $0.id == requested }) else {
                throw ToolError("Model '\(requested)' doesn't offer stem separation.")
            }
            model = match
        } else if let first = candidates.first {
            model = first
        } else {
            throw ToolError("Stem separation isn't available on ManyMotions yet: no model in the catalog offers the '\(Self.stemSeparationMode)' mode. Nothing was sent or charged.")
        }
        throw ToolError("Stem separation with \(model.displayName) needs the per-stem result contract described in MANYMOTIONS_API.md, which this app version doesn't read yet. Nothing was sent or charged.")
    }
}
