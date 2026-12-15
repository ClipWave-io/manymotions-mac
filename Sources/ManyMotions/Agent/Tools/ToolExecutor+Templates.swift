import Foundation

/// get_skills / save_skill: the template library (bundled ManyMotions and palmier-skills templates plus the user's own).
extension ToolExecutor {
    static let skillFileChunk = 20_000

    func getSkills(_ args: [String: Any]) throws -> ToolResult {
        try validateUnknownKeys(args, allowed: ["id", "file", "offset", "source", "tags"], path: "get_skills")
        var source: TemplateSource?
        if let raw = args.string("source") {
            guard let value = TemplateSource(rawValue: raw) else {
                throw ToolError("get_skills.source: expected one of \(TemplateSource.allCases.map(\.rawValue).joined(separator: ", ")).")
            }
            source = value
        }
        if args["file"] != nil, args["id"] == nil { throw ToolError("get_skills.file needs id.") }
        if args["offset"] != nil, args["file"] == nil { throw ToolError("get_skills.offset needs file.") }

        guard let id = args.string("id") else {
            let tags = try (args["tags"] as? [Any]).map { raw in
                try raw.map { value -> String in
                    guard let tag = value as? String else { throw ToolError("get_skills.tags: expected strings.") }
                    return tag.lowercased()
                }
            } ?? []
            return listSkills(source: source, tags: tags)
        }
        guard let entry = TemplateLibrary.find(id, source: source, store: skillStore) else {
            throw ToolError("Unknown skill '\(id)'. Call get_skills without id for the list.")
        }
        if let file = args.string("file") {
            return try readSkillFile(entry, file: file, offset: args.int("offset") ?? 0)
        }
        return skillDetail(entry)
    }

    private func listSkills(source: TemplateSource?, tags: [String]) -> ToolResult {
        let entries = TemplateLibrary.all(store: skillStore).filter { entry in
            (source == nil || entry.source == source) && tags.allSatisfy { entry.tags.contains($0) }
        }
        let rows: [[String: Any]] = entries.map { entry in
            var row: [String: Any] = [
                "id": entry.name, "source": entry.source.rawValue, "ref": entry.ref,
                "title": entry.title, "description": entry.description, "category": entry.category,
            ]
            if !entry.tags.isEmpty { row["tags"] = entry.tags }
            if let aspect = entry.aspect { row["aspect"] = aspect }
            return row
        }
        var payload: [String: Any] = ["skills": rows, "count": rows.count]
        if rows.isEmpty {
            payload["note"] = "No skills match. Omit source and tags for the full list."
        } else {
            payload["note"] = "Read one with get_skills(id) before following it. The user sees these as templates."
        }
        return .ok(Self.jsonString(payload) ?? "{}")
    }

    private func skillDetail(_ entry: TemplateEntry) -> ToolResult {
        _ = Analytics.captureSkillRead(
            skillID: entry.key,
            skillSHA: entry.source == .local ? skillStore.contentSHA(for: entry.name) : nil,
            skillOrigin: entry.source == .local ? skillStore.origin(for: entry.name).rawValue : entry.source.rawValue
        )
        var payload = TemplateLibrary.detail(entry)
        let others = TemplateLibrary.sources(of: entry.name, store: skillStore).filter { $0 != entry.source }
        if !others.isEmpty { payload["alsoIn"] = others.map(\.rawValue) }
        return .ok(Self.jsonString(payload) ?? "{}")
    }

    private func readSkillFile(_ entry: TemplateEntry, file: String, offset: Int) throws -> ToolResult {
        guard let url = TemplateLibrary.file(file, in: entry) ?? (file == "SKILL.md" ? entry.skillFile : nil) else {
            throw ToolError("get_skills.file: '\(file)' isn't in \(entry.ref). Use a path from its files list.")
        }
        guard TemplateLibrary.fileKind(url) == "text" else {
            throw ToolError("get_skills.file: '\(file)' is media; look at it with inspect_media skill '\(entry.ref)/\(file)'.")
        }
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            throw ToolError("get_skills.file: '\(file)' isn't UTF-8 text.")
        }
        guard offset >= 0, offset <= text.count else {
            throw ToolError("get_skills.offset: must be between 0 and \(text.count).")
        }
        let start = text.index(text.startIndex, offsetBy: offset)
        let end = text.index(start, offsetBy: Self.skillFileChunk, limitedBy: text.endIndex) ?? text.endIndex
        var payload: [String: Any] = ["id": entry.name, "source": entry.source.rawValue, "file": file, "text": String(text[start..<end])]
        if end < text.endIndex { payload["nextOffset"] = offset + Self.skillFileChunk }
        return .ok(Self.jsonString(payload) ?? "{}")
    }

    // MARK: - save_skill

    func saveSkill(_ editor: EditorViewModel, _ args: [String: Any]) async throws -> ToolResult {
        try validateUnknownKeys(
            args,
            allowed: ["name", "title", "description", "instructions", "tags", "files", "timelineId", "previewRange", "replace"],
            path: "save_skill"
        )
        guard let name = args.string("name"), TemplateLibrary.isValidName(name) else {
            throw ToolError("save_skill.name: lowercase letters, digits, and single hyphens, at most 64 characters, e.g. 'warm-interview-look'.")
        }
        let title = try singleLine(args, "title", limit: Skill.Limits.maximumNameLength)
        let description = try singleLine(args, "description", limit: 1024)
        guard let instructions = args.string("instructions")?.trimmingCharacters(in: .whitespacesAndNewlines),
              !instructions.isEmpty else { throw ToolError("save_skill.instructions: expected the recipe in Markdown.") }
        guard instructions.count <= Skill.Limits.maximumInstructionsLength else {
            throw ToolError("save_skill.instructions: at most \(Skill.Limits.maximumInstructionsLength) characters.")
        }
        let tags = try (args["tags"] as? [Any] ?? []).map { raw -> String in
            guard let tag = raw as? String, !tag.isEmpty, tag == tag.lowercased(), !tag.contains(",") else {
                throw ToolError("save_skill.tags: expected lowercase strings without commas.")
            }
            return tag
        }
        let replace = args.bool("replace") ?? false

        let files = try (args["files"] as? [Any] ?? []).map { raw -> (MediaAsset, String) in
            guard let item = raw as? [String: Any], let ref = item.string("mediaRef") else {
                throw ToolError("save_skill.files: each entry needs mediaRef.")
            }
            try validateUnknownKeys(item, allowed: ["mediaRef", "name"], path: "save_skill.files")
            let media = try asset(ref, editor: editor)
            guard [.video, .image, .audio].contains(media.type), !media.isGenerating else {
                throw ToolError("save_skill.files: \(ref) must be ready video, image, or audio media.")
            }
            let base = item.string("name") ?? TemplateLibrary.slug((media.name as NSString).deletingPathExtension)
            guard TemplateLibrary.isValidName(base) else {
                throw ToolError("save_skill.files.name: lowercase letters, digits, and single hyphens.")
            }
            return (media, base)
        }

        var preview: (timeline: Timeline, frame: Int)?
        if let range = args["previewRange"] {
            guard let range = range as? [String: Any], let start = range.int("startFrame"), let end = range.int("endFrame") else {
                throw ToolError("save_skill.previewRange: expected {startFrame, endFrame}.")
            }
            let timelineId = try args.string("timelineId").map { try Self.resolveTimelineId($0, in: editor) } ?? editor.activeTimelineId
            guard let timeline = editor.timeline(for: timelineId) else { throw ToolError("save_skill.timelineId: unknown timeline.") }
            guard start >= 0, end > start, end <= max(timeline.totalFrames, 1) else {
                throw ToolError("save_skill.previewRange: must lie inside 0..<\(timeline.totalFrames) with endFrame > startFrame.")
            }
            guard Double(end - start) / Double(max(timeline.fps, 1)) <= 120 else {
                throw ToolError("save_skill.previewRange: at most 120 seconds.")
            }
            preview = (timeline, start + (end - start) / 2)
        }

        let root = skillStore.storageURL
        let folder = root.appendingPathComponent(name, isDirectory: true)
        let existed = FileManager.default.fileExists(atPath: folder.path)
        if existed, !replace {
            throw ToolError("A template named '\(name)' already exists. Pass replace: true to overwrite it, or choose another name.")
        }

        var frontmatter = ["---", "name: \(name)", "title: \(title)", "description: \(description)"]
        if !tags.isEmpty { frontmatter.append("tags: \(tags.joined(separator: ", "))") }
        frontmatter.append("category: \(TemplateLibrary.localCategory)")
        let canvas = editor.timeline
        frontmatter.append("aspect: \(Self.aspectLabel(width: canvas.width, height: canvas.height))")
        frontmatter += ["symbol: star.square.on.square", "---", "", instructions, ""]

        if existed { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(frontmatter.joined(separator: "\n").utf8).write(to: folder.appendingPathComponent("SKILL.md"), options: .atomic)

        var copied: [String] = []
        if !files.isEmpty {
            let assets = folder.appendingPathComponent("assets", isDirectory: true)
            try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
            for (media, base) in files {
                let ext = media.url.pathExtension.isEmpty ? "" : ".\(media.url.pathExtension.lowercased())"
                var file = "\(base)\(ext)"
                var n = 2
                while FileManager.default.fileExists(atPath: assets.appendingPathComponent(file).path) {
                    file = "\(base)-\(n)\(ext)"; n += 1
                }
                try FileManager.default.copyItem(at: media.url, to: assets.appendingPathComponent(file))
                copied.append("assets/\(file)")
            }
        }

        var previewPath: String?
        if let preview {
            let rendered = try await FrameCaptureRenderer.timeline(
                preview.timeline, frame: preview.frame,
                mediaURLs: editor.mediaResolver.expectedURLMap(),
                maskURLs: editor.readyMaskURLs(),
                resolveTimeline: editor.timelineResolver(),
                missingMediaRefs: editor.missingMediaRefs
            )
            let destination = folder.appendingPathComponent("preview.png")
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.copyItem(at: rendered.stagedURL, to: destination)
            await FrameCaptureRenderer.discardStagedFile(at: rendered.stagedURL)
            previewPath = "preview.png"
        }

        await skillStore.reloadSkills()
        var payload: [String: Any] = [
            "status": existed ? "replaced" : "saved",
            "id": name, "source": TemplateSource.local.rawValue, "ref": "skill:local/\(name)",
            "folder": folder.path,
        ]
        if !copied.isEmpty { payload["files"] = copied }
        if let previewPath { payload["preview"] = previewPath }
        return .ok(Self.jsonString(payload) ?? "{}")
    }

    private func singleLine(_ args: [String: Any], _ key: String, limit: Int) throws -> String {
        guard let value = args.string(key)?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            throw ToolError("save_skill.\(key): expected non-empty text.")
        }
        guard value.count <= limit else { throw ToolError("save_skill.\(key): at most \(limit) characters.") }
        guard value.rangeOfCharacter(from: .newlines) == nil else { throw ToolError("save_skill.\(key): expected one line.") }
        return value
    }

    static func aspectLabel(width: Int, height: Int) -> String {
        guard width > 0, height > 0 else { return "16:9" }
        func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }
        let d = gcd(width, height)
        return "\(width / d):\(height / d)"
    }
}
