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

    /// Stem roles a stem-separation model returns, in result order (contract §4a).
    nonisolated static func stemRoles(model: String) -> [String] {
        model.hasSuffix("music-stems") ? ["voice", "drums", "bass", "other"] : ["voice", "music", "sfx"]
    }

    /// generate_audio with sourceClipId: separates a clip's visible span into stems through ManyMotions
    /// and places each stem on its own audio track under the clip, as one undoable step.
    func separateStems(_ editor: EditorViewModel, _ args: [String: Any]) async throws -> ToolResult {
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
        try requirePlan(for: model.id, paidOnly: model.paidOnly)
        guard let source = editor.mediaAssetsById[clip.mediaRef] else { throw ToolError("The clip's media isn't in the project.") }
        if source.type == .video, !source.hasAudio { throw ToolError("\(clipId) has no sound to separate.") }
        let fps = max(1, editor.timeline.fps)
        let spanSeconds = Double(clip.durationFrames) * clip.speed / Double(fps)
        if let err = model.validate(spanSeconds: spanSeconds) { throw ToolError(err) }
        let durationSeconds = max(1, Int(spanSeconds.rounded(.up)))
        let roles = Self.stemRoles(model: model.id)

        var params = AudioGenerationParams(
            prompt: "", voice: nil, lyrics: nil, styleInstructions: nil, instrumental: false,
            durationSeconds: durationSeconds, videoURL: nil, sourceURL: nil, targetLanguage: nil, multilingual: nil
        )
        params.mode = Self.stemSeparationMode
        if let quote = dryRunQuote(args, model: model.displayName,
                                   credits: CostEstimator.audioCost(model: model, prompt: "", durationSeconds: durationSeconds,
                                                                    input: source.type == .video ? .video : .audio),
                                   details: ["durationSeconds": durationSeconds, "stems": roles]) {
            return quote
        }

        var genInput = GenerationInput(
            prompt: "", model: model.id, duration: durationSeconds, aspectRatio: "", resolution: nil,
            voice: nil, lyrics: nil, styleInstructions: nil, instrumental: nil, targetLanguage: nil, multilingual: nil
        )
        genInput.mode = params.mode
        genInput.audioInput = source.type == .video ? AudioModelConfig.Input.video.rawValue : AudioModelConfig.Input.audio.rawValue
        genInput.setAudioSourceAsset(source)
        let trimmed = clip.trimStartFrame > 0 || clip.trimEndFrame > 0
            ? TrimmedSource(sourceURL: source.url, trimStartFrame: clip.trimStartFrame, trimEndFrame: clip.trimEndFrame,
                            sourceFramesConsumed: clip.sourceFramesConsumed, fps: fps)
            : nil
        var submission = AudioGenerationSubmission.make(
            genInput: genInput, model: model, params: params,
            name: "\((source.name as NSString).deletingPathExtension) stems",
            folderId: try resolveFolder(args, editor: editor, fallbackReferences: [source]),
            references: [source], trimmedSourceOverride: trimmed
        )
        submission.outputCount = roles.count

        let placed: [String] = editor.undo.perform("Separate Stems (Agent)") {
            let before = Set(editor.mediaAssets.map(\.id))
            submission.submit(
                service: editor.generationService, projectURL: editor.projectURL, editor: editor,
                onComplete: { asset in editor.finalizeGeneratingClip(placeholderId: asset.id, asset: asset) }
            )
            let placeholders = editor.mediaAssets.filter { !before.contains($0.id) }
            for (index, placeholder) in placeholders.enumerated() where roles.indices.contains(index) {
                editor.renameMediaAsset(id: placeholder.id, name: "\(placeholder.name): \(roles[index])")
                _ = editor.placeGeneratingAudioClip(
                    placeholderId: placeholder.id, startFrame: clip.startFrame,
                    spanSeconds: spanSeconds, actionName: "Separate Stems"
                )
            }
            return placeholders.map(\.id)
        }
        return .ok(Self.jsonString([
            "status": "generating",
            "model": model.displayName,
            "stems": zip(roles, placed).map { ["role": $0, "mediaRef": $1] },
            "note": "Each stem is placed on its own audio track at the clip's start and fills in when the job finishes (poll get_media). The original clip is unchanged: lower or mute its audio with set_clip_properties if only the stems should play.",
        ]) ?? "{}")
    }
}
