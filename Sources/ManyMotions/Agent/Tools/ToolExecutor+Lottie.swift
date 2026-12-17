import AppKit
import Foundation

/// Native Lottie motion templates (apply_motion_template for `engine: lottie`) and check_lottie.
extension ToolExecutor {
    /// Fills a Lottie template, checks the result, saves it into the project and places it as a clip.
    func applyLottieTemplate(_ editor: EditorViewModel, _ template: MotionTemplate, _ args: [String: Any]) async throws -> ToolResult {
        let catalog = MotionCatalog.shared
        var props: [String: MotionValue] = template.props
        if let raw = args["props"] {
            guard let given = raw as? [String: Any] else { throw ToolError("apply_motion_template.props: expected an object.") }
            for (key, value) in given {
                guard template.fields.contains(key) else {
                    throw ToolError("apply_motion_template.props.\(key): not a field of '\(template.id)'. Fields: \(template.fields.joined(separator: ", ")).")
                }
                guard let parsed = MotionValue.from(value, like: template.props[key] ?? catalog.defaults[key]) else {
                    throw ToolError("apply_motion_template.props.\(key): unsupported value.")
                }
                props[key] = parsed
            }
        }
        for (key, limit) in template.maxChars ?? [:] {
            let texts: [String]
            switch props[key] {
            case .string(let s)?: texts = [s]
            case .list(let items)?: texts = items
            default: texts = []
            }
            if let long = texts.first(where: { $0.count > limit }) {
                throw ToolError("apply_motion_template.props.\(key): '\(long)' is \(long.count) characters; this template fits \(limit). Shorten it.")
            }
        }

        let timeline = editor.timeline
        let fps = max(timeline.fps, 1)
        let aspect = args.string("aspect") ?? Self.motionAspect(width: timeline.width, height: timeline.height)
        guard MotionCatalog.aspects.contains(aspect), let source = MotionCatalog.lottieURL(template.id, aspect: aspect),
              let data = try? Data(contentsOf: source) else {
            throw ToolError("apply_motion_template.aspect: '\(template.id)' has no \(aspect) version.")
        }
        var start = max(0, args.int("startFrame") ?? 0)
        var requested = args.int("durationFrames")
        if let clipId = args.string("clipId"), let location = editor.findClip(id: clipId) {
            let clip = timeline.tracks[location.trackIndex].clips[location.clipIndex]
            start = args.int("startFrame") ?? clip.startFrame
            requested = requested ?? clip.durationFrames
        }
        let lottieFPS = 30.0
        var lottieFrames: Int?
        if template.retime != false, let requested {
            lottieFrames = Int((Double(requested) / Double(fps) * lottieFPS).rounded())
            if let minimum = LottieTemplateBinder.minimumFrames(data), lottieFrames! < minimum {
                throw ToolError("apply_motion_template.durationFrames: '\(template.id)' needs at least \(Int((Double(minimum) / lottieFPS * Double(fps)).rounded(.up))) frames.")
            }
        }
        let palette = ["accent": "#E02E24", "ink": "#111111", "background": "#F4F2EE", "plate": "#FFFFFF", "plateInk": "#111111"]
        let bound: Data
        do {
            bound = try LottieTemplateBinder.bind(data, props: props, palette: palette, frames: lottieFrames)
        } catch {
            throw ToolError((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
        let frames = Int(((lottieFrames.map(Double.init) ?? template.seconds * lottieFPS) / lottieFPS * Double(fps)).rounded())

        // The same checks as the test harness, on the filled-in result: catches text that no longer fits.
        let role: LottieLint.Role = template.category == "Transition" ? .transition : (template.kind == .overlay ? .overlay : .full)
        let w = Double(timeline.width), h = Double(timeline.height)
        var options = LottieLint.Options.standard(role: role, width: w, height: h)
        options.renderLongSide = 320
        let layoutIssues = await LottieLint.layout(bound, options: options)
        let blocking = layoutIssues.filter { ["safe-area", "off-canvas", "text-overlap"].contains($0.rule) }
        if !blocking.isEmpty {
            throw ToolError("apply_motion_template: with this text the graphic breaks its layout — \(blocking.map(\.message).joined(separator: " ")) Shorten the text and try again.")
        }

        let staging = FileManager.default.temporaryDirectory.appendingPathComponent("ManyMotions-Lottie", isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        let file = staging.appendingPathComponent("\(template.id)-\(UUID().uuidString.prefix(6)).json")
        try bound.write(to: file)
        let installed = try await editor.commitStagedProjectMedia(file, filename: file.lastPathComponent)
        let imported = try await importMedia(editor, ["source": ["path": installed.path], "name": template.title])
        guard let mediaRef = Self.jsonObject(imported)?["mediaRef"] as? String else {
            throw ToolError("The template couldn't be imported.")
        }
        let placed = try addClips(editor, ["entries": [["mediaRef": mediaRef, "startFrame": start, "endFrame": start + frames]]])
        var payload = Self.jsonObject(placed) ?? [:]
        payload["template"] = template.id
        payload["mediaRef"] = mediaRef
        payload["format"] = "lottie (vector, rendered at the timeline's size)"
        payload["checks"] = "layout ok (safe area, edges, overlaps); motion checked by the template harness"
        return .ok(Self.jsonString(payload) ?? "{}")
    }

    /// check_lottie: motion + layout checks on a Lottie the agent wrote or imported, with sampled frames.
    func checkLottie(_ editor: EditorViewModel, _ args: [String: Any]) async throws -> ToolResult {
        try validateUnknownKeys(args, allowed: ["mediaRef", "path", "json", "role", "frames"], path: "check_lottie")
        let data: Data
        if let ref = args.string("mediaRef") {
            let media = try asset(ref, editor: editor)
            guard media.type == .lottie else { throw ToolError("check_lottie.mediaRef: \(ref) is not a Lottie.") }
            guard media.url.pathExtension.lowercased() == "json", let d = try? Data(contentsOf: media.url) else {
                throw ToolError("check_lottie: only .json Lottie files can be checked (not .lottie archives).")
            }
            data = d
        } else if let path = args.string("path") {
            guard let d = try? Data(contentsOf: URL(fileURLWithPath: path)) else { throw ToolError("check_lottie.path: cannot read \(path).") }
            data = d
        } else if let json = args.string("json") {
            data = Data(json.utf8)
        } else {
            throw ToolError("check_lottie: pass mediaRef, path or json.")
        }
        let role = LottieLint.Role(rawValue: args.string("role") ?? "overlay") ?? .overlay
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let w = root["w"] as? Double, let h = root["h"] as? Double else {
            throw ToolError("check_lottie: not a Lottie composition (needs w, h, fr, ip, op, layers).")
        }
        var issues = LottieLint.motion(data)
        var options = LottieLint.Options.standard(role: role, width: w, height: h)
        options.renderLongSide = 360
        let report = await LottieLint.render(data, options: options)
        issues += report.issues

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("check-lottie-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("check.json")
        try data.write(to: file)
        let count = max(2, min(args.int("frames") ?? 6, 12))
        let (_, frames) = try await LottieVideoGenerator.sampleFrames(fileAt: file, count: count, maxDimension: 480)
        let images: [ToolResult.Block] = frames.compactMap { frame in
            ImageEncoder.encodeJPEG(Self.overGray(frame.image), quality: 0.7).map { .image(base64: $0.base64EncodedString(), mediaType: "image/jpeg") }
        }
        let payload: [String: Any] = [
            "ok": issues.allSatisfy { $0.severity != .error },
            "errors": issues.filter { $0.severity == .error }.map(\.description),
            "warnings": issues.filter { $0.severity == .warning }.map(\.description),
            "entranceSeconds": report.entranceSeconds as Any,
            "sampledFrames": frames.map(\.frameIndex),
            "rules": "Fix every error before placing it. Entrances: expo-out 0.5–0.75 s, opacity cubic-out ≥ 0.25 s; exits cubic-in ~60 % of the entrance; stagger 60–120 ms; overshoot only from a spring, ≤ 12 %; text inside the safe area; one text layer per animated word (lottie-ios ignores per-character position animators); fonts must be installed (Poppins-Bold, Poppins-Regular, Anton-Regular, BebasNeue-Regular, …).",
        ]
        return ToolResult(content: images + [.text(Self.jsonString(payload) ?? "{}")], isError: false)
    }

    private static func overGray(_ image: CGImage) -> CGImage {
        guard let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return image }
        let rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        ctx.setFillColor(CGColor(gray: 0.45, alpha: 1))
        ctx.fill(rect)
        ctx.draw(image, in: rect)
        return ctx.makeImage() ?? image
    }
}
