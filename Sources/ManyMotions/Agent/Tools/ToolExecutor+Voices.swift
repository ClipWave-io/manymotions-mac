import Foundation

/// search_voices: find a voice for a text-to-speech model.
extension ToolExecutor {
    func searchVoices(_ args: [String: Any]) async throws -> ToolResult {
        try validateUnknownKeys(args, allowed: ["model", "query", "gender", "language", "page"], path: "search_voices")
        guard let modelId = args.string("model") else { throw ToolError("search_voices.model: expected an audio model id from list_models.") }
        guard let model = AudioModelConfig.allModels.first(where: { $0.id == modelId }) else {
            throw ToolError("search_voices.model: unknown audio model '\(modelId)'. Call list_models type audio.")
        }
        guard model.supportsVoiceSearch else {
            throw ToolError("search_voices: \(model.displayName) has no voice choice. Pick a model with supportsVoiceSearch=true in list_models.")
        }
        let gender = args.string("gender")
        if let gender, !["female", "male"].contains(gender) { throw ToolError("search_voices.gender: female or male.") }
        let page = args.int("page") ?? 1
        guard (1...50).contains(page) else { throw ToolError("search_voices.page: 1 to 50.") }
        let query = VoiceLibrary.Query(
            model: modelId, query: args.string("query"), gender: gender,
            language: args.string("language")?.lowercased(), page: page
        )

        var payload: [String: Any] = ["model": modelId, "page": page]
        // Standard voices carry no tags, so they only match unfiltered searches, and only on page 1.
        if page == 1, gender == nil, query.language == nil, let voices = model.voices {
            let matches = VoiceLibrary.standardVoices(voices, query: query.query)
            payload["standardVoices"] = matches.prefix(50).map { voice -> [String: Any] in
                var row: [String: Any] = ["id": voice, "name": voice]
                if voice == model.defaultVoice { row["default"] = true }
                return row
            }
        }
        switch await VoiceLibrary.search(query, fetch: voiceFetch) {
        case .page(let result):
            payload["voices"] = result.voices.map { voice -> [String: Any] in
                var row: [String: Any] = ["id": voice.id, "name": voice.name]
                if let gender = voice.gender { row["gender"] = gender }
                if let language = voice.language { row["language"] = language }
                if let accent = voice.accent { row["accent"] = accent }
                if let age = voice.age { row["age"] = age }
                if let description = voice.description { row["description"] = description }
                if let category = voice.category { row["category"] = category }
                if let preview = voice.previewUrl { row["previewUrl"] = preview }
                return row
            }
            payload["hasMore"] = result.hasMore
        case .unavailable(let reason):
            payload["voices"] = [[String: Any]]()
            payload["hasMore"] = false
            payload["libraryUnavailable"] = reason
        }
        payload["note"] = "Pass a voice's id as the voice of generate_audio with this model. Listen with previewUrl before committing to a paid generation."
        return .ok(Self.jsonString(payload) ?? "{}")
    }
}
