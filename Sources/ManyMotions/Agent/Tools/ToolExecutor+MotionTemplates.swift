import Foundation

/// get_motion_templates / apply_motion_template: motion graphics placed as clips — native Lottie templates,
/// plus Remotion compositions when that optional renderer is switched on.
extension ToolExecutor {
    nonisolated static let motionPropKeys: Set<String> = [
        "title", "subtitle", "label", "items", "value", "prefix", "suffix", "highlight", "name", "role", "url",
        "accent", "background", "ink", "font", "transparent", "plate", "plateInk",
    ]

    func getMotionTemplates(_ args: [String: Any]) throws -> ToolResult {
        try validateUnknownKeys(args, allowed: ["id", "category", "tag"], path: "get_motion_templates")
        let catalog = MotionCatalog.shared
        if let id = args.string("id") {
            guard let template = catalog.template(id) else {
                throw ToolError("Unknown motion template '\(id)'. Call get_motion_templates without id for the list.")
            }
            return .ok(Self.jsonString(Self.motionDetail(template, catalog: catalog)) ?? "{}")
        }
        if let category = args.string("category"), !MotionCatalog.categories.contains(category) {
            throw ToolError("get_motion_templates.category: expected one of \(MotionCatalog.categories.joined(separator: ", ")).")
        }
        let rows: [[String: Any]] = catalog.templates.filter { template in
            (args.string("category").map { template.category == $0 } ?? true)
                && (args.string("tag").map { tag in template.tags.contains { $0.lowercased() == tag.lowercased() } } ?? true)
        }.map { template in
            var row: [String: Any] = [
                "id": template.id, "title": template.title, "category": template.category,
                "kind": template.kind.rawValue, "seconds": template.seconds, "description": template.description,
            ]
            if !template.tags.isEmpty { row["tags"] = template.tags }
            if template.slotCount > 0 { row["clips"] = template.slotCount }
            return row
        }
        return .ok(Self.jsonString([
            "templates": rows, "count": rows.count,
            "note": "Read one with get_motion_templates(id) for its fields, then place it with apply_motion_template.",
        ] as [String: Any]) ?? "{}")
    }

    nonisolated static func motionDetail(_ template: MotionTemplate, catalog: MotionCatalog) -> [String: Any] {
        var fields: [String: Any] = [:]
        for key in template.fields { fields[key] = (template.props[key] ?? catalog.defaults[key])?.json ?? "" }
        var payload: [String: Any] = [
            "id": template.id, "title": template.title, "category": template.category, "kind": template.kind.rawValue,
            "description": template.description, "seconds": template.seconds, "fields": fields,
            "style": ["accent": "#E02E24", "background": "#F4F2EE", "ink": "#111111", "font": "Inter", "fonts": ["Inter", "Geist", "Geist Mono", "Playfair", "Space Grotesk", "Anton"]],
            "aspects": MotionCatalog.aspects,
        ]
        switch template.kind {
        case .overlay: payload["placement"] = "Overlay with alpha (ProRes 4444) on a new top track; footage shows through."
        case .full: payload["placement"] = template.optionalSlot == true
            ? "Full-frame; pass clipId to build it over that clip, otherwise it renders on its own ground."
            : "Full-frame graphic on its own ground; transparent: true renders it with alpha instead."
        case .slot: payload["placement"] = "Built around the user's clip: pass clipId (and clipId2 for a second clip). It covers that clip's span on a new top track; the clip's own audio keeps playing underneath."
        }
        if template.fields.contains("items") { payload["itemsFormat"] = "Array of strings; see the example in fields for any 'a|b' or 'a:b' pairs." }
        if template.isLottie {
            payload["engine"] = "lottie"
            payload["style"] = template.kind == .overlay
                ? ["accent": "#E02E24", "plate": "#FFFFFF", "plateInk": "#111111"]
                : ["accent": "#E02E24", "background": "#F4F2EE", "ink": "#111111"]
            if let limits = template.maxChars { payload["maxChars"] = limits }
            if let instructions = template.instructions { payload["instructions"] = instructions }
            if template.category == "Transition" { payload["placement"] = "Transparent transition with a fixed length; centre it on a cut." }
        }
        return payload
    }

    func applyMotionTemplate(_ editor: EditorViewModel, _ args: [String: Any]) async throws -> ToolResult {
        try validateUnknownKeys(args, allowed: ["id", "props", "startFrame", "durationFrames", "clipId", "clipId2", "aspect"], path: "apply_motion_template")
        let catalog = MotionCatalog.shared
        guard let id = args.string("id"), let template = catalog.template(id) else {
            throw ToolError("apply_motion_template.id: unknown template. Call get_motion_templates for ids.")
        }
        guard editor.projectURL != nil else { throw ToolError("No project is open.") }
        if template.isLottie { return try await applyLottieTemplate(editor, template, args) }

        var overrides: [String: MotionValue] = [:]
        if let raw = args["props"] {
            guard let props = raw as? [String: Any] else { throw ToolError("apply_motion_template.props: expected an object.") }
            for (key, value) in props {
                guard Self.motionPropKeys.contains(key) else {
                    throw ToolError("apply_motion_template.props.\(key): not a template field. Fields: \(Self.motionPropKeys.sorted().joined(separator: ", ")).")
                }
                guard let parsed = MotionValue.from(value, like: template.props[key] ?? catalog.defaults[key]) else {
                    throw ToolError("apply_motion_template.props.\(key): unsupported value.")
                }
                overrides[key] = parsed
            }
        }

        let timeline = editor.timeline
        let fps = max(timeline.fps, 1)
        let aspect = args.string("aspect") ?? Self.motionAspect(width: timeline.width, height: timeline.height)
        guard MotionCatalog.aspects.contains(aspect) else {
            throw ToolError("apply_motion_template.aspect: expected one of \(MotionCatalog.aspects.joined(separator: ", ")).")
        }
        overrides["aspect"] = .string(aspect)

        var startFrame = args.int("startFrame")
        var durationFrames = args.int("durationFrames")
        for (key, slot) in [("clipId", "video"), ("clipId2", "video2")] {
            guard let clipId = args.string(key) else { continue }
            guard template.slotCount > 0 || template.optionalSlot == true else {
                throw ToolError("apply_motion_template.\(key): '\(template.id)' has no clip slot.")
            }
            guard let location = editor.findClip(id: clipId) else { throw ToolError("Clip not found: \(clipId)") }
            let clip = timeline.tracks[location.trackIndex].clips[location.clipIndex]
            let media = try asset(clip.mediaRef, editor: editor)
            guard media.type == .video || media.type == .image else {
                throw ToolError("apply_motion_template.\(key): \(clipId) must be a video or image clip.")
            }
            overrides[slot == "video" && media.type == .image ? "image" : slot] = .string(media.url.path)
            if key == "clipId" {
                overrides["videoStart"] = .number(Double(clip.trimStartFrame) / Double(fps) * clip.speed)
                startFrame = startFrame ?? clip.startFrame
                durationFrames = durationFrames ?? clip.durationFrames
            }
        }
        if template.kind == .slot, overrides["video"] == nil {
            throw ToolError("apply_motion_template.clipId: '\(template.id)' is built around a clip; pass the clip to use.")
        }
        let start = max(0, startFrame ?? 0)
        let frames = durationFrames ?? Int((template.seconds * Double(fps)).rounded())
        guard frames >= fps / 2, frames <= fps * 60 else {
            throw ToolError("apply_motion_template.durationFrames: between half a second and 60 seconds (\(fps / 2)...\(fps * 60)).")
        }
        overrides["seconds"] = .number(Double(frames) / Double(fps))

        let props = catalog.resolvedProps(template, overrides: overrides)
        let transparent = props["transparent"] == .bool(true)
        let format: MotionOutputFormat = transparent ? .prores4444 : .h264
        let folder = try await Self.motionOutputFolder(for: editor)
        let output = folder.appendingPathComponent("\(template.id)-\(UUID().uuidString.prefix(6)).\(format == .prores4444 ? "mov" : "mp4")")
        let job = MotionRenderJob(templateId: template.id, props: props, format: format, output: output)
        do {
            try await MotionRenderer.shared.render(job)
        } catch {
            throw ToolError((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }

        let installed = try await editor.commitStagedProjectMedia(output, filename: output.lastPathComponent)
        let imported = try await importMedia(editor, ["source": ["path": installed.path], "name": template.title])
        guard let mediaRef = Self.jsonObject(imported)?["mediaRef"] as? String else {
            throw ToolError("The rendered template couldn't be imported.")
        }
        let placed = try addClips(editor, ["entries": [["mediaRef": mediaRef, "startFrame": start, "endFrame": start + frames]]])
        var payload = Self.jsonObject(placed) ?? [:]
        payload["template"] = template.id
        payload["mediaRef"] = mediaRef
        payload["format"] = transparent ? "prores4444 (alpha)" : "h264"
        return .ok(Self.jsonString(payload) ?? "{}")
    }

    nonisolated static func motionAspect(width: Int, height: Int) -> String {
        guard width > 0, height > 0 else { return "16:9" }
        let ratio = Double(width) / Double(height)
        if ratio > 1.2 { return "16:9" }
        if ratio < 0.8 { return "9:16" }
        return "1:1"
    }

    nonisolated static func jsonObject(_ result: ToolResult) -> [String: Any]? {
        let text = result.content.compactMap { block -> String? in
            if case .text(let text) = block { return text }
            return nil
        }.joined()
        return try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any]
    }

    /// Renders are staged in the temp folder, then installed into the project package.
    private static func motionOutputFolder(for editor: EditorViewModel) async throws -> URL {
        try await Task.detached(priority: .utility) {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ManyMotions-Motion", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return folder
        }.value
    }
}
