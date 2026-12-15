import Foundation

fileprivate struct ApplyMotionInput: DecodableToolArgs {
    let clipIds: [String]
    let preset: String
    let intensity: Double?
    let durationFrames: Int?
    let direction: String?
    static let allowedKeys: Set<String> = ["clipIds", "preset", "intensity", "durationFrames", "direction"]
}

fileprivate struct AddTransitionsInput: DecodableToolArgs {
    struct Cut: Decodable {
        let clipId: String
        let type: String
        let durationFrames: Int?
        let intensity: Double?
        let direction: String?
    }
    let cuts: [Cut]
    static let allowedKeys: Set<String> = ["cuts"]
}

extension ToolExecutor {
    // MARK: apply_motion

    func applyMotion(_ editor: EditorViewModel, _ args: [String: Any]) throws -> ToolResult {
        let input: ApplyMotionInput = try decodeToolArgs(args, path: "apply_motion")
        guard let preset = ClipMotionPreset(rawValue: input.preset) else {
            throw ToolError("Unknown preset '\(input.preset)'. Valid: \(ClipMotionPreset.allCases.map(\.rawValue).joined(separator: ", "))")
        }
        var seen = Set<String>()
        let clipIds = input.clipIds.filter { seen.insert($0).inserted }
        guard !clipIds.isEmpty else { throw ToolError("Provide a non-empty 'clipIds' array") }
        for id in clipIds where editor.clipFor(id: id) == nil { throw ToolError("Clip not found: \(id)") }
        let request = EditorViewModel.MotionRequest(
            intensity: try Self.motionIntensity(input.intensity, path: "intensity"),
            durationFrames: try input.durationFrames.map { try Self.positiveFrames($0, path: "durationFrames") },
            direction: try input.direction.map { try Self.motionDirection($0, path: "direction") }
        )
        let targets = editor.motionPresetTargets(clipIds)
        guard !targets.eligible.isEmpty else {
            throw ToolError("None of these clips can take motion presets (audio clips and clips shorter than 2 frames can't).")
        }
        let snapshot = timelineSnapshot(editor)
        let changed = editor.undo.perform("Apply Motion (Agent)") {
            editor.applyMotionPreset(preset, clipIds: targets.eligible, request: request)
        }
        var notes = ["\(preset.rawValue) wrote position/scale\(preset == .shake || preset == .parallaxFloat ? "/rotation" : "") keyframes\(preset == .kenBurns || preset == .parallaxFloat ? "" : " and motion blur") — edit them later with set_keyframes."]
        if !targets.skipped.isEmpty {
            notes.append("Skipped clips that can't take motion: \(targets.skipped.joined(separator: ", ")).")
        }
        return mutationResult(
            editor, since: snapshot, touched: changed,
            extra: ["changed": !changed.isEmpty, "preset": preset.rawValue, "clipIds": changed],
            notes: notes
        )
    }

    // MARK: add_transitions

    func addTransitions(_ editor: EditorViewModel, _ args: [String: Any]) throws -> ToolResult {
        let input: AddTransitionsInput = try decodeToolArgs(args, path: "add_transitions")
        guard !input.cuts.isEmpty else { throw ToolError("Provide a non-empty 'cuts' array") }
        var outgoing = Set<String>()
        let requests = try input.cuts.enumerated().map { index, cut -> EditorViewModel.TransitionRequest in
            let path = "cuts[\(index)]"
            guard outgoing.insert(cut.clipId).inserted else { throw ToolError("\(path): clip \(cut.clipId) is listed twice") }
            guard let preset = ClipTransitionPreset(rawValue: cut.type) else {
                throw ToolError("\(path).type: unknown '\(cut.type)'. Valid: \(ClipTransitionPreset.allCases.map(\.rawValue).joined(separator: ", "))")
            }
            return EditorViewModel.TransitionRequest(
                outgoingClipId: cut.clipId,
                preset: preset,
                durationFrames: try cut.durationFrames.map { try Self.positiveFrames($0, path: "\(path).durationFrames") },
                intensity: try Self.motionIntensity(cut.intensity, path: "\(path).intensity"),
                direction: try cut.direction.map { try Self.motionDirection($0, path: "\(path).direction") } ?? .left
            )
        }
        switch editor.validateTransitions(requests) {
        case .failure(.clipNotFound(let id)): throw ToolError("Clip not found: \(id)")
        case .failure(.unsupported(let id)): throw ToolError("Clip \(id) can't take a transition (audio clips can't).")
        case .failure(.noAdjacentClip(let id)):
            throw ToolError("Clip \(id) has no clip starting exactly at its end on the same track; transitions key both sides of a hard cut.")
        case .success: break
        }
        let snapshot = timelineSnapshot(editor)
        let cuts = editor.undo.perform("Add Transitions (Agent)") { editor.addTransitions(requests) }
        let rows: [[String: Any]] = zip(requests, cuts).map { request, cut in
            ["type": request.preset.rawValue, "outgoingClipId": cut.outgoingClipId, "incomingClipId": cut.incomingClipId, "cutFrame": cut.cutFrame]
        }
        return mutationResult(
            editor, since: snapshot,
            touched: cuts.flatMap { [$0.outgoingClipId, $0.incomingClipId] },
            extra: ["changed": !cuts.isEmpty, "transitions": rows],
            notes: ["Transitions are keyframes (position, scale, rotation, blur) on both clips around the cut — undo or edit them with set_keyframes."]
        )
    }

    private static func motionIntensity(_ value: Double?, path: String) throws -> Double {
        guard let value else { return 1 }
        guard MotionPresetPlanner.intensityRange.contains(value) else {
            throw ToolError("\(path): must be \(MotionPresetPlanner.intensityRange.lowerBound)–\(MotionPresetPlanner.intensityRange.upperBound)")
        }
        return value
    }

    private static func positiveFrames(_ value: Int, path: String) throws -> Int {
        guard (2...100_000).contains(value) else { throw ToolError("\(path): must be 2–100000 frames") }
        return value
    }

    private static func motionDirection(_ raw: String, path: String) throws -> MotionDirection {
        guard let direction = MotionDirection(rawValue: raw) else {
            throw ToolError("\(path): expected one of \(MotionDirection.allCases.map(\.rawValue).joined(separator: ", "))")
        }
        return direction
    }
}
