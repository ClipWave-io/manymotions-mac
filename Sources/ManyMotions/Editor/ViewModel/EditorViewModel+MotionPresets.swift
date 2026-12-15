import Foundation

/// Clip motion presets and cut transitions; shared by the inspector and the Agent.
extension EditorViewModel {

    struct MotionRequest: Equatable {
        var intensity: Double = 1
        var durationFrames: Int?
        var direction: MotionDirection?
    }

    struct TransitionRequest: Equatable {
        var outgoingClipId: String
        var preset: ClipTransitionPreset
        var durationFrames: Int?
        var intensity: Double = 1
        var direction: MotionDirection = .left
    }

    struct TransitionCut: Equatable {
        let outgoingClipId: String
        let incomingClipId: String
        let cutFrame: Int
    }

    enum MotionRefusal: Error, Equatable {
        case clipNotFound(String)
        case unsupported(String)
        case noAdjacentClip(String)
    }

    func motionPresetTargets(_ clipIds: [String]) -> (eligible: [String], skipped: [String]) {
        var eligible: [String] = [], skipped: [String] = []
        for id in clipIds {
            if let clip = clipFor(id: id), clip.supportsMotionPresets, clip.durationFrames >= 2 {
                eligible.append(id)
            } else {
                skipped.append(id)
            }
        }
        return (eligible, skipped)
    }

    /// One undo step; returns the clips that changed.
    @discardableResult
    func applyMotionPreset(_ preset: ClipMotionPreset, clipIds: [String], request: MotionRequest = MotionRequest()) -> [String] {
        let ids = Set(motionPresetTargets(clipIds).eligible)
        guard !ids.isEmpty else { return [] }
        let aspect = Double(timeline.width) / Double(max(1, timeline.height))
        let fps = timeline.fps
        var changed: [String] = []
        mutateClips(ids: ids, actionName: "Apply \(preset.displayName)") { clip in
            let before = clip
            let plan = MotionPresetPlanner.plan(
                preset,
                duration: clip.durationFrames,
                length: request.durationFrames,
                intensity: request.intensity,
                direction: request.direction,
                canvasAspect: aspect,
                fps: fps
            )
            clip.applyMotionPlan(plan)
            if clip != before { changed.append(clip.id) }
        }
        return changed.sorted()
    }

    /// The clip that starts exactly where `clipId` ends on the same track.
    func transitionCut(after clipId: String) -> TransitionCut? {
        guard let loc = findClip(id: clipId) else { return nil }
        let track = timeline.tracks[loc.trackIndex]
        let clip = track.clips[loc.clipIndex]
        guard clip.supportsMotionPresets,
              let next = track.clips.first(where: { $0.id != clip.id && $0.startFrame == clip.endFrame }),
              next.supportsMotionPresets else { return nil }
        return TransitionCut(outgoingClipId: clip.id, incomingClipId: next.id, cutFrame: clip.endFrame)
    }

    func validateTransitions(_ requests: [TransitionRequest]) -> Result<[TransitionCut], MotionRefusal> {
        var cuts: [TransitionCut] = []
        for request in requests {
            guard let clip = clipFor(id: request.outgoingClipId) else { return .failure(.clipNotFound(request.outgoingClipId)) }
            guard clip.supportsMotionPresets else { return .failure(.unsupported(clip.id)) }
            guard let cut = transitionCut(after: clip.id) else { return .failure(.noAdjacentClip(clip.id)) }
            cuts.append(cut)
        }
        return .success(cuts)
    }

    /// Keys both sides of each cut as one undo step. Call `validateTransitions` first.
    @discardableResult
    func addTransitions(_ requests: [TransitionRequest]) -> [TransitionCut] {
        guard case .success(let cuts) = validateTransitions(requests), !cuts.isEmpty else { return [] }
        let defaultLength = ClipTransitionPreset.defaultDurationFrames(fps: timeline.fps)
        var plans: [String: [MotionPlan]] = [:]
        for (request, cut) in zip(requests, cuts) {
            guard let outgoing = clipFor(id: cut.outgoingClipId), let incoming = clipFor(id: cut.incomingClipId) else { continue }
            let pair = MotionPresetPlanner.transitionPlans(
                request.preset,
                outgoingDuration: outgoing.durationFrames,
                incomingDuration: incoming.durationFrames,
                half: max(2, (request.durationFrames ?? defaultLength) / 2),
                intensity: request.intensity,
                direction: request.direction
            )
            plans[cut.outgoingClipId, default: []].append(pair.outgoing)
            plans[cut.incomingClipId, default: []].append(pair.incoming)
        }
        let name = requests.count == 1 ? "Add \(requests[0].preset.displayName) Transition" : "Add Transitions"
        mutateClips(ids: Set(plans.keys), actionName: name) { clip in
            for plan in plans[clip.id] ?? [] { clip.applyMotionPlan(plan) }
        }
        return cuts
    }
}
