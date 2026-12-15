import Foundation

extension ToolExecutor {
    private static let manageMasksAllowedKeys: Set<String> = [
        "projectId", "timelineId", "action", "clipId", "maskId", "type", "geometry", "feather", "expansion", "inverted",
        "enabled", "name", "prompt", "engine", "removesBackground", "opacity", "points", "frame", "direction", "keyframes",
        "strokes", "waitSeconds",
    ]
    private static let subjectFrontAllowedKeys: Set<String> = [
        "projectId", "timelineId", "clipId", "prompt", "target", "points", "frame", "waitSeconds",
    ]
    static let maximumMaskWaitSeconds = 300.0
    /// Tool feather 0–100 maps to 0–25% of the clip's shorter side.
    static let featherScale = 400.0

    // MARK: manage_masks

    func manageMasks(_ editor: EditorViewModel, _ args: [String: Any]) async throws -> ToolResult {
        try validateUnknownKeys(args, allowed: Self.manageMasksAllowedKeys, path: "manage_masks")
        guard let action = args.string("action") else { throw ToolError("manage_masks: action is required (create, update, delete)") }
        guard let clipId = args.string("clipId") else { throw ToolError("manage_masks: clipId is required") }
        let clip: Clip
        do { clip = try editor.maskedClip(clipId) } catch { throw ToolError(error.localizedDescription) }
        let snapshot = timelineSnapshot(editor)
        var notes: [String] = []
        var touchedMask: String?

        do {
            switch action {
            case "create":
                guard let rawType = args.string("type"), let type = MaskToolType(rawValue: rawType) else {
                    throw ToolError("manage_masks: type is required for create (ellipse, rectangle, linear, magic)")
                }
                let props = try Self.maskProperties(args)
                if type == .magic {
                    guard args["geometry"] == nil, args["keyframes"] == nil else {
                        throw ToolError("manage_masks: magic masks take a prompt or points, never geometry")
                    }
                    let points = try Self.maskPoints(args["points"], path: "manage_masks.points")
                    let cloud = try Self.cloudMaskPrompt(args, clip: clip)
                    let resolved = try SubjectPrompt.resolve(args.string("prompt"), hasPoints: !points.isEmpty)
                    if let note = resolved.note, cloud == nil { notes.append(note) }
                    let frame = try Self.maskFrame(args, clip: clip, editor: editor)
                    let mask = try editor.undo.perform("Magic Mask (Agent)") { () throws -> ClipMask in
                        let mask = try editor.addSubjectMask(
                            clipId: clipId, target: resolved.target, points: points, atFrame: frame,
                            direction: try Self.maskDirection(args),
                            mode: props.removesBackground == true ? .cutout : .effects,
                            feather: props.feather ?? 0.004, actionName: "Magic Mask (Agent)",
                            cloudPrompt: cloud
                        )
                        try editor.updateMask(clipId: clipId, maskId: mask.id, actionName: "Magic Mask (Agent)") {
                            props.apply(to: &$0)
                            if $0.name == nil { $0.name = args.string("prompt") }
                        }
                        return mask
                    }
                    touchedMask = mask.id
                    notes.append(cloud == nil
                        ? "Tracking runs on this Mac in the background (no credits). Status is on the mask in get_timeline; pass waitSeconds to block until ready."
                        : "The ManyMotions server segments \"\(cloud!)\" across the clip (credits per second of clip). Status is on the mask in get_timeline; pass waitSeconds to block until ready.")
                } else {
                    guard let kind = type.shapeKind else { throw ToolError("manage_masks: unsupported type") }
                    let shape = try Self.maskGeometry(args["geometry"], kind: kind, base: MaskShape())
                    let keys = try Self.maskShapeKeyframes(args, clip: clip)
                    let mask = try editor.undo.perform("Shape Mask (Agent)") { () throws -> ClipMask in
                        let mask = try editor.addShapeMask(clipId: clipId, kind: kind, shape: shape, feather: props.feather ?? 0.03,
                                                           mode: props.removesBackground == true ? .cutout : .effects)
                        try editor.updateMask(clipId: clipId, maskId: mask.id, actionName: "Shape Mask (Agent)") {
                            props.apply(to: &$0)
                            if let keys, keys.isActive { $0.shapeTrack = keys; $0.shape = keys.keyframes[0].value }
                        }
                        return mask
                    }
                    touchedMask = mask.id
                }
            case "update":
                let maskId = try Self.requiredMaskId(args)
                let current = try editor.mask(maskId, in: clip)
                guard args["prompt"] == nil, args["type"] == nil else {
                    throw ToolError("manage_masks: type and prompt can't change on update; delete and create instead")
                }
                let props = try Self.maskProperties(args)
                let shape = try args["geometry"].map { raw -> MaskShape in
                    guard current.kind != .subject else { throw ToolError("manage_masks: geometry applies to ellipse, rectangle, and linear masks") }
                    return try Self.maskGeometry(raw, kind: current.kind, base: current.shape)
                }
                let keys = try Self.maskShapeKeyframes(args, clip: clip)
                if keys != nil, current.kind == .subject { throw ToolError("manage_masks: keyframes apply to shape masks") }
                let retrack = args["frame"] != nil || args["direction"] != nil || args["points"] != nil
                let strokes = args["strokes"] == nil ? nil : try Self.maskStrokes(args["strokes"], clip: clip, editor: editor)
                if (retrack || strokes != nil), current.kind != .subject {
                    throw ToolError("manage_masks: frame, direction, points, and strokes apply to magic masks")
                }
                let points = args["points"] == nil ? nil : try Self.maskPoints(args["points"], path: "manage_masks.points")
                let frame = retrack ? try Self.maskFrame(args, clip: clip, editor: editor) ?? clip.startFrame : nil
                let before = clip
                try editor.undo.perform("Edit Mask (Agent)") {
                    try editor.updateMask(clipId: clipId, maskId: maskId, actionName: "Edit Mask (Agent)") { mask in
                        props.apply(to: &mask)
                        if let shape { mask.shape = shape; mask.shapeTrack = nil }
                        if let keys { mask.shapeTrack = keys.isActive ? keys : nil; if keys.isActive { mask.shape = keys.keyframes[0].value } }
                    }
                    if let frame {
                        try editor.retrackSubjectMask(clipId: clipId, maskId: maskId, atFrame: frame,
                                                      direction: try Self.maskDirection(args), points: points)
                    }
                    if let strokes { try editor.refineSubjectMask(clipId: clipId, maskId: maskId, strokes: strokes) }
                }
                if editor.clipFor(id: clipId) == before { notes.append("No change: the mask already had those values.") }
                touchedMask = maskId
            case "delete":
                let maskId = try Self.requiredMaskId(args)
                try editor.undo.perform("Remove Mask (Agent)") { try editor.removeMask(clipId: clipId, maskId: maskId) }
            default:
                throw ToolError("manage_masks: action must be create, update, or delete")
            }
        } catch let error as EditorViewModel.MaskEditError {
            throw ToolError(error.localizedDescription)
        }

        editor.startMagicMaskJobs()
        if let wait = try Self.optionalUnit(args, "waitSeconds", range: 0...Self.maximumMaskWaitSeconds), wait > 0,
           !(await waitForMasks(editor, clipId: clipId, seconds: wait)) {
            notes.append("Still tracking after \(Int(wait)) s; read status from get_timeline.")
        }
        let masks = (editor.clipFor(id: clipId)?.masks ?? []).map { Self.maskSummary($0, editor: editor) }
        var extra: [String: Any] = ["clipId": clipId, "masks": masks]
        if let touchedMask { extra["maskId"] = touchedMask }
        return mutationResult(editor, since: snapshot, touched: [clipId], extra: extra, notes: notes)
    }

    private enum MaskToolType: String {
        case ellipse, rectangle, linear, magic

        var shapeKind: ClipMask.Kind? {
            switch self {
            case .ellipse: .ellipse
            case .rectangle: .rectangle
            case .linear: .linear
            case .magic: nil
            }
        }
    }

    /// Optional mask properties shared by create and update, validated before any mutation.
    private struct MaskProperties {
        var name: String?
        var enabled: Bool?
        var inverted: Bool?
        var feather: Double?
        var expansion: Double?
        var opacity: Double?
        var removesBackground: Bool?

        func apply(to mask: inout ClipMask) {
            if let name { mask.name = name.isEmpty ? nil : name }
            if let enabled { mask.enabled = enabled }
            if let inverted { mask.inverted = inverted }
            if let feather { mask.feather = feather }
            if let expansion { mask.expansion = expansion }
            if let opacity { mask.opacity = opacity }
            if let removesBackground { mask.mode = removesBackground ? .cutout : .effects }
        }
    }

    private static func maskProperties(_ args: [String: Any]) throws -> MaskProperties {
        if let name = args.string("name"), name.count > 80 { throw ToolError("manage_masks: name is limited to 80 characters") }
        return MaskProperties(
            name: args.string("name"),
            enabled: args.bool("enabled"),
            inverted: args.bool("inverted"),
            feather: try optionalUnit(args, "feather", range: 0...100).map { $0 / featherScale },
            expansion: try optionalUnit(args, "expansion", range: ClipMask.expansionRange),
            opacity: try optionalUnit(args, "opacity", range: 0...1),
            removesBackground: args.bool("removesBackground")
        )
    }

    private static func maskGeometry(_ raw: Any?, kind: ClipMask.Kind, base: MaskShape) throws -> MaskShape {
        guard let raw else { return kind == .linear ? MaskShape(width: 0.15, height: 1) : base }
        guard let geometry = raw as? [String: Any] else { throw ToolError("manage_masks.geometry: expected an object") }
        try validateUnknownKeys(geometry, allowed: ["centerX", "centerY", "width", "height", "rotation"], path: "manage_masks.geometry")
        if kind == .linear, geometry["height"] != nil { throw ToolError("manage_masks.geometry: linear masks take no height") }
        var shape = base
        if let v = try optionalUnit(geometry, "centerX", range: -1...2) { shape.centerX = v }
        if let v = try optionalUnit(geometry, "centerY", range: -1...2) { shape.centerY = v }
        if let v = try optionalUnit(geometry, "width", range: 0.001...4) { shape.width = v }
        if let v = try optionalUnit(geometry, "height", range: 0.001...4) { shape.height = v }
        if let v = try optionalUnit(geometry, "rotation", range: -3600...3600) { shape.rotation = v }
        return shape
    }

    // MARK: subject_front

    func subjectFront(_ editor: EditorViewModel, _ args: [String: Any]) async throws -> ToolResult {
        try validateUnknownKeys(args, allowed: Self.subjectFrontAllowedKeys, path: "subject_front")
        guard let clipId = args.string("clipId") else { throw ToolError("subject_front: clipId is required") }
        let clip: Clip
        do { clip = try editor.maskedClip(clipId) } catch { throw ToolError(error.localizedDescription) }
        guard clip.cutoutOfClipId == nil else {
            throw ToolError("Clip \(clipId) is already a subject cutout; pass the clip underneath (\(clip.cutoutOfClipId ?? "")).")
        }
        let points = try Self.maskPoints(args["points"], path: "subject_front.points")
        let target: SubjectMask.Target
        if args["prompt"] != nil {
            target = try SubjectPrompt.resolve(args.string("prompt"), hasPoints: !points.isEmpty).target
        } else {
            target = try Self.maskTarget(args)
        }
        let frame = try Self.maskFrame(args, clip: clip, editor: editor)
        let snapshot = timelineSnapshot(editor)
        let receipt: EditorViewModel.CutoutReceipt
        do {
            receipt = try editor.undo.perform("Subject to Front (Agent)") {
                try editor.bringSubjectToFront(clipId: clipId, target: target, points: points, atFrame: frame)
            }
        } catch let error as EditorViewModel.MaskEditError {
            throw ToolError(error.localizedDescription)
        }
        var notes = ["Layers on tracks between the cutout (trackIndex 0) and the original clip now sit behind the subject. Titles added later on a new top track land in front of it; call subject_front again to re-raise the cutout."]
        if receipt.reused { notes.append("The clip already had a cutout; it was moved back to the top track.") }
        if let wait = try Self.optionalUnit(args, "waitSeconds", range: 0...Self.maximumMaskWaitSeconds), wait > 0,
           !(await waitForMasks(editor, clipId: receipt.frontClipId, seconds: wait)) {
            notes.append("Mask still tracking after \(Int(wait)) s; read its status in get_timeline.")
        }
        let mask = editor.clipFor(id: receipt.frontClipId)?.masks?.first ?? receipt.mask
        return mutationResult(editor, since: snapshot, touched: [receipt.frontClipId, clipId], extra: [
            "frontClipId": receipt.frontClipId,
            "trackIndex": editor.findClip(id: receipt.frontClipId)?.trackIndex ?? 0,
            "mask": Self.maskSummary(mask, editor: editor),
            "reused": receipt.reused,
        ], notes: notes)
    }

    /// True when every subject mask on the clip reached ready or failed.
    private func waitForMasks(_ editor: EditorViewModel, clipId: String, seconds: Double) async -> Bool {
        let deadline = ContinuousClock.now + .milliseconds(Int(seconds * 1000))
        while ContinuousClock.now < deadline {
            let statuses = (editor.clipFor(id: clipId)?.subjectMasks ?? []).map(editor.maskStatus)
            if statuses.allSatisfy({ if case .tracking = $0 { return false }; return $0 != .pending }) { return true }
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return false }
        }
        return false
    }

    // MARK: - Parsing

    private static func requiredMaskId(_ args: [String: Any]) throws -> String {
        guard let id = args.string("maskId") else { throw ToolError("manage_masks: maskId is required for update and delete") }
        return id
    }

    private static func maskTarget(_ args: [String: Any]) throws -> SubjectMask.Target {
        guard let raw = args.string("target") else { return .person }
        guard let target = SubjectMask.Target(rawValue: raw) else { throw ToolError("target must be person or subject") }
        return target
    }

    private static func maskDirection(_ args: [String: Any]) throws -> SubjectMask.Direction {
        guard let raw = args.string("direction") else { return .both }
        guard let direction = SubjectMask.Direction(rawValue: raw) else { throw ToolError("direction must be forward, backward, or both") }
        return direction
    }

    private static func maskFrame(_ args: [String: Any], clip: Clip, editor: EditorViewModel) throws -> Int? {
        guard args["frame"] != nil else {
            return clip.contains(timelineFrame: editor.currentFrame) ? editor.currentFrame : nil
        }
        guard let frame = args.int("frame") else { throw ToolError("frame must be an integer timeline frame") }
        guard clip.contains(timelineFrame: frame) else {
            throw ToolError("frame \(frame) is outside the clip [\(clip.startFrame), \(clip.endFrame))")
        }
        return frame
    }

    private static func optionalUnit(_ args: [String: Any], _ key: String, range: ClosedRange<Double>) throws -> Double? {
        guard args[key] != nil else { return nil }
        guard let value = args.double(key), value.isFinite, range.contains(value) else {
            throw ToolError("\(key) must be a number in \(range.lowerBound)…\(range.upperBound)")
        }
        return value
    }

    static func maskPoints(_ raw: Any?, path: String, limit: Int = 8) throws -> [MaskPoint] {
        guard let raw else { return [] }
        guard let rows = raw as? [Any], rows.count <= limit else { throw ToolError("\(path): expected up to \(limit) [x, y] pairs") }
        return try rows.enumerated().map { index, row in
            guard let pair = row as? [Any], pair.count == 2,
                  let x = (pair[0] as? NSNumber)?.doubleValue, let y = (pair[1] as? NSNumber)?.doubleValue,
                  (0...1).contains(x), (0...1).contains(y) else {
                throw ToolError("\(path)[\(index)]: expected [x, y] in 0…1 of the clip's frame (top-left origin)")
            }
            return MaskPoint(x: x, y: y)
        }
    }

    private static func maskShapeKeyframes(_ args: [String: Any], clip: Clip) throws -> KeyframeTrack<MaskShape>? {
        guard let raw = args["keyframes"] else { return nil }
        guard let rows = raw as? [Any] else { throw ToolError("keyframes: expected an array") }
        var track = KeyframeTrack<MaskShape>()
        for (index, row) in rows.enumerated() {
            let path = "keyframes[\(index)]"
            guard let values = row as? [Any], values.count == 6 || values.count == 7,
                  let numbers = Optional(values.prefix(6).compactMap { ($0 as? NSNumber)?.doubleValue }), numbers.count == 6,
                  numbers.allSatisfy(\.isFinite) else {
                throw ToolError("\(path): expected [frame, centerX, centerY, width, height, rotation, interp?]")
            }
            let frame = Int(numbers[0])
            guard Double(frame) == numbers[0], (0..<clip.durationFrames).contains(frame) else {
                throw ToolError("\(path): frame must be a clip-relative integer in 0..<\(clip.durationFrames)")
            }
            var interpolation = Interpolation.smooth
            if values.count == 7 {
                guard let rawInterp = values[6] as? String, let parsed = Interpolation(rawValue: rawInterp) else {
                    throw ToolError("\(path): interp must be one of \(Interpolation.allCases.map(\.rawValue).joined(separator: ", "))")
                }
                interpolation = parsed
            }
            track.upsert(Keyframe(frame: frame, value: MaskShape(centerX: numbers[1], centerY: numbers[2], width: numbers[3],
                                                                 height: numbers[4], rotation: numbers[5]),
                                  interpolationOut: interpolation))
        }
        return track
    }

    private static func maskStrokes(_ raw: Any?, clip: Clip, editor: EditorViewModel) throws -> [MaskStroke] {
        guard let rows = raw as? [Any], !rows.isEmpty, rows.count <= 64 else {
            throw ToolError("strokes: expected 1–64 stroke objects")
        }
        return try rows.enumerated().map { index, row in
            let path = "strokes[\(index)]"
            guard let dict = row as? [String: Any] else { throw ToolError("\(path): expected an object") }
            try validateUnknownKeys(dict, allowed: ["frame", "points", "radius", "erase"], path: path)
            guard let frame = dict.int("frame"), clip.contains(timelineFrame: frame) else {
                throw ToolError("\(path).frame: a timeline frame inside the clip is required")
            }
            let points = try maskPoints(dict["points"], path: "\(path).points", limit: 512)
            guard !points.isEmpty else { throw ToolError("\(path).points: at least one point is required") }
            let radius = dict.double("radius") ?? 0.03
            guard radius.isFinite, (0.002...0.3).contains(radius) else { throw ToolError("\(path).radius: 0.002…0.3 of frame height") }
            return MaskStroke(sourceSeconds: clip.sourceSeconds(atTimelineFrame: frame, fps: editor.timeline.fps),
                              points: points, radius: radius, erase: dict.bool("erase") ?? false)
        }
    }


    /// engine "cloud": the prompt to segment on the ManyMotions server, after checking it can run; nil for on-device masks.
    static func cloudMaskPrompt(_ args: [String: Any], clip: Clip) throws -> String? {
        guard let engine = args.string("engine") else { return nil }
        guard engine == "cloud" || engine == "device" else { throw ToolError("manage_masks.engine: device or cloud.") }
        guard engine == "cloud" else { return nil }
        guard let prompt = args.string("prompt")?.trimmingCharacters(in: .whitespacesAndNewlines), !prompt.isEmpty else {
            throw ToolError("manage_masks: engine cloud needs a prompt naming what to mask, e.g. \"red car\".")
        }
        guard clip.mediaType == .video else { throw ToolError("manage_masks: cloud masks are for video clips; use the on-device mask on images.") }
        guard CloudSmartMask.model != nil else { throw ToolError(CloudSmartMask.Failure.unavailable.localizedDescription) }
        guard AccountService.shared.isSignedIn else { throw ToolError("Cloud masks need a ManyMotions sign-in. Tell the user to sign in, or use the on-device mask.") }
        guard AccountService.shared.hasCredits else { throw ToolError("Out of credits for a cloud mask. Use the on-device mask or add credits.") }
        return prompt
    }
}
