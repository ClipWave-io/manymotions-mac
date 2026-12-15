import Foundation

/// Speed ramps and smooth slow motion: one retime operation shared by the inspector and the Agent.
extension EditorViewModel {

    struct SpeedRampReceipt: Equatable {
        var changedClipIds: [String] = []
        var unchangedClipIds: [String] = []
        var skippedClipIds: [String] = []
    }

    /// Clips a ramp edit targets: the request plus linked partners, minus clips that can't be retimed.
    func speedRampTargets(for clipIds: [String]) -> (retimable: [String], skipped: [String]) {
        let requested = Set(clipIds)
        let all = requested.union(timingPropagationPartners(of: requested))
        var retimable: [String] = []
        var skipped: [String] = []
        for id in all.sorted() {
            guard let clip = clipFor(id: id) else { continue }
            if clip.supportsRetiming, clip.mediaType != .text, clip.mediaType != .image {
                retimable.append(id)
            } else {
                skipped.append(id)
            }
        }
        return (retimable, skipped)
    }

    /// Applies or clears a speed ramp as one undo step; linked partners follow so picture and sound stay in sync.
    @discardableResult
    func setSpeedRamp(_ ramp: SpeedRamp?, clipIds: [String], actionName: String = "Speed Ramp") -> SpeedRampReceipt {
        var receipt = SpeedRampReceipt()
        guard !refusesMulticamRetime(clipIds: clipIds) else { return receipt }
        let targets = speedRampTargets(for: clipIds)
        receipt.skippedClipIds = targets.skipped
        withTimelineSwap(actionName: actionName) {
            for id in targets.retimable {
                guard let loc = findClip(id: id) else { continue }
                let before = timeline.tracks[loc.trackIndex].clips[loc.clipIndex]
                retimeClip(at: loc) { $0.applySpeedRamp(ramp) }
                if clipFor(id: id) == before {
                    receipt.unchangedClipIds.append(id)
                } else {
                    receipt.changedClipIds.append(id)
                }
            }
        }
        return receipt
    }

    /// Video clips only; audio of a slowed clip keeps its pitch-corrected time stretch.
    @discardableResult
    func setSmoothSlowMotion(_ enabled: Bool, clipIds: [String]) -> [String] {
        let ids = Set(clipIds.filter { id in
            guard let clip = clipFor(id: id) else { return false }
            return clip.mediaType == .video && clip.smoothSlowMotion != enabled
        })
        guard !ids.isEmpty else { return [] }
        mutateClips(ids: ids, actionName: enabled ? "Enable Smooth Slow Motion" : "Disable Smooth Slow Motion") {
            $0.smoothSlowMotion = enabled
        }
        return ids.sorted()
    }

    func smoothSlowMotionStatus(for clip: Clip) -> SmoothSlowMotionStatus {
        guard clip.smoothSlowMotion else { return .off }
        if let message = smoothSlowMotionFailures[clip.mediaRef] { return .failed(message) }
        if smoothSlowMotionReady.contains(clip.mediaRef) { return .ready }
        return .rendering
    }

    func renderPendingSmoothSlowMotion() {
        for track in timeline.tracks {
            for clip in track.clips where clip.smoothSlowMotion && clip.mediaType == .video {
                renderSmoothSlowMotionIfNeeded(mediaRef: clip.mediaRef)
            }
        }
    }

    private func renderSmoothSlowMotionIfNeeded(mediaRef: String) {
        guard !smoothSlowMotionReady.contains(mediaRef),
              !smoothSlowMotionRendering.contains(mediaRef),
              smoothSlowMotionFailures[mediaRef] == nil,
              let url = mediaResolver.resolveURL(for: mediaRef)
        else { return }
        smoothSlowMotionRendering.insert(mediaRef)
        Task { [weak self] in
            let outcome: Result<URL, Error>
            do {
                outcome = .success(try await SmoothSlowMotion.render(sourceURL: url, mediaRef: mediaRef))
            } catch {
                outcome = .failure(error)
            }
            guard let self else { return }
            self.smoothSlowMotionRendering.remove(mediaRef)
            switch outcome {
            case .success:
                self.smoothSlowMotionReady.insert(mediaRef)
                self.videoEngine?.rebuild()
            case .failure(let error):
                Log.preview.error("smooth slow motion render failed mediaRef=\(mediaRef): \(error.localizedDescription)")
                self.smoothSlowMotionFailures[mediaRef] = error.localizedDescription
            }
        }
    }
}

enum SmoothSlowMotionStatus: Equatable {
    case off, rendering, ready
    case failed(String)

    var agentValue: String {
        switch self {
        case .off: "off"
        case .rendering: "rendering"
        case .ready: "ready"
        case .failed: "failed"
        }
    }
}
