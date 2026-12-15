import Foundation

extension ToolExecutor {
    fileprivate struct ApplyEffectInput: DecodableToolArgs {
        struct Entry: Decodable {
            let type: String
            let params: [String: Double]?
            let enabled: Bool?
        }
        let clipIds: [String]?
        let maskTargets: [MaskTarget]?
        let effects: [Entry]?
        let remove: [String]?
        static let allowedKeys: Set<String> = ["clipIds", "maskTargets", "effects", "remove", "projectId", "timelineId"]
    }

    /// Generic, registry-driven effect stack editing for non-color effects (apply_color owns color.*).
    func applyEffect(_ editor: EditorViewModel, _ args: [String: Any]) throws -> ToolResult {
        let input: ApplyEffectInput = try decodeToolArgs(args, path: "apply_effect")
        let scope = try resolveEffectScope(editor, clipIds: input.clipIds, maskTargets: input.maskTargets, tool: "apply_effect")
        let adds = input.effects ?? []
        let removes = input.remove ?? []
        guard !adds.isEmpty || !removes.isEmpty else {
            throw ToolError("Provide effects to add/update or remove types to delete.")
        }

        for e in adds {
            guard let d = EffectRegistry.descriptor(id: e.type) else {
                throw ToolError("Unknown effect '\(e.type)'. See the apply_effect description for available types.")
            }
            guard !e.type.hasPrefix("color.") else {
                throw ToolError("'\(e.type)' is a color grade — use apply_color, not apply_effect.")
            }
            if let params = e.params {
                let allowed = Set(d.params.map(\.key))
                let unknown = Set(params.keys).subtracting(allowed)
                guard unknown.isEmpty else {
                    throw ToolError("\(e.type): unknown param(s) '\(unknown.sorted().joined(separator: "', '"))'. Allowed: \(allowed.sorted().joined(separator: ", ")).")
                }
            }
        }
        let clearsBlur = adds.contains { $0.type == Effect.gaussianBlurType && $0.params?[Effect.gaussianBlurRadiusKey] != nil }
        let clearedBlurIds = clearsBlur && scope.maskIds == nil
            ? scope.clipIds.filter { editor.clipFor(id: $0)?.blurKeyframeTrack != nil } : []

        let snapshot = timelineSnapshot(editor)
        let actionName = scope.clipIds.count == 1 ? "Apply Effect (Agent)" : "Apply Effect ×\(scope.clipIds.count) (Agent)"
        editor.undo.perform(actionName) {
            editor.mutateEffectStacks(scope, actionName: actionName) { stack in
                for type in removes { stack.removeAll { $0.type == type } }
                for e in adds {
                    guard let d = EffectRegistry.descriptor(id: e.type) else { continue }
                    var effect = stack.first { $0.type == e.type } ?? d.makeEffect()
                    if let enabled = e.enabled { effect.enabled = enabled }
                    if let params = e.params {
                        for spec in d.params where params[spec.key] != nil {
                            let v = min(spec.range.upperBound, max(spec.range.lowerBound, params[spec.key]!))
                            effect.params[spec.key] = EffectParam(value: (v * 1000).rounded() / 1000)
                        }
                    }
                    stack.removeAll { $0.type == e.type }
                    stack.insert(effect, at: EffectRegistry.insertIndex(stack, for: e.type))
                }
            }
        }
        let notes = clearedBlurIds.isEmpty ? [] : ["Static blur cleared existing blur keyframes on: \(clearedBlurIds.joined(separator: ", "))."]
        return mutationResult(editor, since: snapshot, touched: scope.clipIds, notes: notes)
    }
}

/// A mask scope from get_timeline: effects or a grade applied only inside that mask.
struct MaskTarget: Decodable {
    let clipId: String
    let maskId: String
}

extension ToolExecutor {
    /// Validates clipIds xor maskTargets; every clip must be video/image and every mask must exist.
    func resolveEffectScope(
        _ editor: EditorViewModel, clipIds: [String]?, maskTargets: [MaskTarget]?, tool: String
    ) throws -> EditorViewModel.EffectScope {
        let clipIds = clipIds ?? [], targets = maskTargets ?? []
        guard clipIds.isEmpty != targets.isEmpty else {
            throw ToolError("\(tool): provide clipIds or maskTargets, not both or neither.")
        }
        var maskIds: [String: [String]]?
        if !targets.isEmpty {
            var grouped: [String: [String]] = [:]
            for target in targets {
                do {
                    let clip = try editor.maskedClip(target.clipId)
                    _ = try editor.mask(target.maskId, in: clip)
                } catch { throw ToolError("\(tool).maskTargets: \(error.localizedDescription)") }
                if !(grouped[target.clipId]?.contains(target.maskId) ?? false) { grouped[target.clipId, default: []].append(target.maskId) }
            }
            maskIds = grouped
        }
        let ids = maskIds.map { Array($0.keys).sorted() } ?? clipIds
        for id in ids {
            guard let clip = editor.clipFor(id: id) else { throw ToolError("Clip not found: \(id)") }
            guard clip.mediaType == .video || clip.mediaType == .image else {
                throw ToolError("Clip \(id) is a \(clip.mediaType.rawValue) clip; \(tool) needs a video or image clip.")
            }
        }
        return EditorViewModel.EffectScope(clipIds: ids, maskIds: maskIds)
    }
}
