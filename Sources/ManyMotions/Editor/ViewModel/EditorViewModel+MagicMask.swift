import Foundation

/// Clip masks: subject masks tracked on device, shape masks, and subject cutouts. Shared by the
/// inspector, the viewer overlays and the Agent; every intent is one undo step.
extension EditorViewModel {

    enum MaskEditError: LocalizedError, Equatable {
        case clipNotFound(String)
        case unsupportedClip(String)
        case maskNotFound(String)
        case notSubjectMask(String)
        case frameOutsideClip(Int)
        case noProject

        var errorDescription: String? {
            switch self {
            case .clipNotFound(let id): "Clip not found: \(id)"
            case .unsupportedClip(let id): "Clip \(id) can't take masks; masks work on video and image clips."
            case .maskNotFound(let id): "Mask not found: \(id)"
            case .notSubjectMask(let id): "Mask \(id) is a shape mask; tracking and brush refinement apply to subject masks."
            case .frameOutsideClip(let frame): "Frame \(frame) is outside the clip."
            case .noProject: "Open a project before creating subject masks."
            }
        }
    }

    // MARK: - Lookup

    func maskedClip(_ clipId: String) throws -> Clip {
        guard let clip = clipFor(id: clipId) else { throw MaskEditError.clipNotFound(clipId) }
        guard clip.supportsMasks else { throw MaskEditError.unsupportedClip(clipId) }
        return clip
    }

    func mask(_ maskId: String, in clip: Clip) throws -> ClipMask {
        guard let mask = clip.masks?.first(where: { $0.id == maskId }) else { throw MaskEditError.maskNotFound(maskId) }
        return mask
    }

    func maskStatus(_ mask: ClipMask) -> MagicMaskStore.Status {
        guard let subject = mask.subject else { return .ready }
        return magicMasks.status(version: subject.version)
    }

    /// Ready subject mask versions → package URLs, snapshotted for render and export.
    func readyMaskURLs() -> [String: URL] {
        let directory = projectURL?.appendingPathComponent(Project.mediaDirectoryName, isDirectory: true)
            ?? FileManager.default.temporaryDirectory
        return Dictionary(uniqueKeysWithValues: magicMasks.ready.map {
            ($0, directory.appendingPathComponent(SubjectMask.fileName(version: $0), isDirectory: false))
        })
    }

    // MARK: - Subject masks

    /// Adds a subject mask seeded at `frame` (timeline) and starts tracking it in the background.
    @discardableResult
    func addSubjectMask(
        clipId: String,
        target: SubjectMask.Target,
        points: [MaskPoint],
        atFrame frame: Int?,
        direction: SubjectMask.Direction = .both,
        mode: ClipMask.Mode = .cutout,
        feather: Double = 0.004,
        actionName: String = "Add Magic Mask",
        cloudPrompt: String? = nil
    ) throws -> ClipMask {
        let clip = try maskedClip(clipId)
        let seedFrame = frame ?? clip.startFrame
        guard clip.contains(timelineFrame: seedFrame) else { throw MaskEditError.frameOutsideClip(seedFrame) }
        let mask = ClipMask(
            kind: .subject,
            mode: mode,
            feather: feather,
            subject: SubjectMask(target: target, pass: pass(for: clip, frame: seedFrame, direction: direction, points: points),
                                 mediaRef: clip.mediaRef, cloudPrompt: cloudPrompt)
        )
        if let version = mask.subject?.version, cloudPrompt != nil { cloudMaskRequests.insert(version) }
        mutateClips(ids: [clipId], actionName: actionName) { $0.masks = ($0.masks ?? []) + [mask] }
        startMagicMaskJobs()
        return mask
    }

    /// Re-tracks from `frame` toward `direction`, keeping frames outside the new pass.
    @discardableResult
    func retrackSubjectMask(clipId: String, maskId: String, atFrame frame: Int, direction: SubjectMask.Direction,
                            points: [MaskPoint]?) throws -> ClipMask {
        let clip = try maskedClip(clipId)
        var mask = try self.mask(maskId, in: clip)
        guard var subject = mask.subject else { throw MaskEditError.notSubjectMask(maskId) }
        guard clip.contains(timelineFrame: frame) else { throw MaskEditError.frameOutsideClip(frame) }
        let parent = magicMasks.ready.contains(subject.version) ? subject.version : subject.parentVersion
        subject = SubjectMask(
            parentVersion: parent,
            target: subject.target,
            pass: pass(for: clip, frame: frame, direction: direction, points: points ?? subject.pass?.points ?? []),
            strokes: [],
            mediaRef: clip.mediaRef
        )
        mask.subject = subject
        replaceMask(mask, clipId: clipId, actionName: "Track Magic Mask")
        startMagicMaskJobs()
        return mask
    }

    /// Bakes brush strokes into a new mask version; they follow the subject to other frames.
    @discardableResult
    func refineSubjectMask(clipId: String, maskId: String, strokes: [MaskStroke]) throws -> ClipMask {
        let clip = try maskedClip(clipId)
        var mask = try self.mask(maskId, in: clip)
        guard let subject = mask.subject else { throw MaskEditError.notSubjectMask(maskId) }
        guard !strokes.isEmpty else { return mask }
        mask.subject = SubjectMask(parentVersion: subject.version, target: subject.target, pass: nil,
                                   strokes: strokes, mediaRef: clip.mediaRef)
        replaceMask(mask, clipId: clipId, actionName: strokes.allSatisfy(\.erase) ? "Erase Mask" : "Paint Mask")
        startMagicMaskJobs()
        return mask
    }

    private func pass(for clip: Clip, frame: Int, direction: SubjectMask.Direction, points: [MaskPoint]) -> SubjectMask.Pass {
        let range = clip.sourceRangeSeconds(fps: timeline.fps)
        return SubjectMask.Pass(
            seedSeconds: clip.sourceSeconds(atTimelineFrame: frame, fps: timeline.fps),
            startSeconds: range.lowerBound,
            endSeconds: range.upperBound,
            direction: direction,
            points: points
        )
    }

    // MARK: - Shape masks and edits

    @discardableResult
    func addShapeMask(clipId: String, kind: ClipMask.Kind, shape: MaskShape = MaskShape(), feather: Double = 0.03,
                      mode: ClipMask.Mode = .cutout) throws -> ClipMask {
        _ = try maskedClip(clipId)
        var mask = ClipMask(kind: kind, mode: mode, feather: feather, shape: shape)
        if kind == .linear {
            mask.shape.height = 1
            if shape == MaskShape() { mask.shape.width = 0.15 }
        }
        mutateClips(ids: [clipId], actionName: "Add \(kind == .ellipse ? "Ellipse" : kind == .rectangle ? "Rectangle" : "Linear") Mask") {
            $0.masks = ($0.masks ?? []) + [mask]
        }
        return mask
    }

    /// Applies one edit to one mask as one undo step; no-ops register nothing.
    func updateMask(clipId: String, maskId: String, actionName: String = "Edit Mask", _ modify: (inout ClipMask) -> Void) throws {
        let clip = try maskedClip(clipId)
        var mask = try self.mask(maskId, in: clip)
        let before = mask
        modify(&mask)
        mask.feather = min(ClipMask.featherRange.upperBound, max(ClipMask.featherRange.lowerBound, mask.feather))
        mask.opacity = min(1, max(0, mask.opacity))
        guard mask != before else { return }
        replaceMask(mask, clipId: clipId, actionName: actionName)
    }

    func removeMask(clipId: String, maskId: String) throws {
        let clip = try maskedClip(clipId)
        _ = try mask(maskId, in: clip)
        mutateClips(ids: [clipId], actionName: "Remove Mask") { clip in
            clip.masks?.removeAll { $0.id == maskId }
            if clip.masks?.isEmpty == true { clip.masks = nil }
        }
    }

    /// Records the shape at `frame` as a keyframe (clip-relative), creating the track on first use.
    func keyMaskShape(clipId: String, maskId: String, atFrame frame: Int, shape: MaskShape) throws {
        let clip = try maskedClip(clipId)
        guard clip.contains(timelineFrame: frame) else { throw MaskEditError.frameOutsideClip(frame) }
        try updateMask(clipId: clipId, maskId: maskId, actionName: "Keyframe Mask") { mask in
            var track = mask.shapeTrack ?? KeyframeTrack<MaskShape>()
            if !track.isActive { mask.shape = shape }
            track.upsert(Keyframe(frame: frame - clip.startFrame, value: shape))
            mask.shapeTrack = track
        }
    }

    private func replaceMask(_ mask: ClipMask, clipId: String, actionName: String) {
        mutateClips(ids: [clipId], actionName: actionName) { clip in
            guard let index = clip.masks?.firstIndex(where: { $0.id == mask.id }) else { return }
            clip.masks?[index] = mask
        }
    }

    // MARK: - Cutouts

    struct CutoutReceipt: Equatable {
        let frontClipId: String
        let trackId: String
        let mask: ClipMask
        let reused: Bool
    }

    /// The cutout stacked above `clipId`, if one exists.
    func subjectCutout(of clipId: String) -> Clip? {
        for track in timeline.tracks {
            if let clip = track.clips.first(where: { $0.cutoutOfClipId == clipId }) { return clip }
        }
        return nil
    }

    /// Duplicates the clip on a new top track keeping only its subject, so layers between sit behind
    /// the subject. Re-raises an existing cutout instead of making a second one. One undo step.
    @discardableResult
    func bringSubjectToFront(clipId: String, target: SubjectMask.Target = .person, points: [MaskPoint] = [],
                             atFrame frame: Int? = nil) throws -> CutoutReceipt {
        let clip = try maskedClip(clipId)
        guard clip.cutoutOfClipId == nil else { throw MaskEditError.unsupportedClip(clipId) }
        let existing = subjectCutout(of: clipId)
        let reuseMask = existing?.subjectMasks.first ?? clip.subjectMasks.first(where: { $0.mode == .cutout })
        let mask: ClipMask
        if let reuseMask {
            var copy = reuseMask
            copy.mode = .cutout
            copy.inverted = false
            mask = copy
        } else {
            let seedFrame = frame ?? clip.startFrame
            guard clip.contains(timelineFrame: seedFrame) else { throw MaskEditError.frameOutsideClip(seedFrame) }
            mask = ClipMask(kind: .subject, feather: 0.003,
                            subject: SubjectMask(target: target, pass: pass(for: clip, frame: seedFrame, direction: .both, points: points),
                                                 mediaRef: clip.mediaRef))
        }
        var front = existing ?? clip
        if existing == nil {
            front.id = UUID().uuidString
            front.cutoutOfClipId = clip.id
            front.masks = [mask]
            front.captionGroupId = nil
            front.multicamGroupId = nil
        }
        let linkGroupId = clip.linkGroupId ?? UUID().uuidString
        front.linkGroupId = linkGroupId
        let topTrack = Track(type: .video)
        withTimelineSwap(actionName: "Bring Subject to Front") {
            for ti in timeline.tracks.indices {
                if let ci = timeline.tracks[ti].clips.firstIndex(where: { $0.id == clip.id }) {
                    timeline.tracks[ti].clips[ci].linkGroupId = linkGroupId
                    // The clip underneath keeps its full frame so the background stays behind the titles.
                    if reuseMask != nil, existing == nil {
                        timeline.tracks[ti].clips[ci].masks?.removeAll { $0.id == reuseMask?.id }
                        if timeline.tracks[ti].clips[ci].masks?.isEmpty == true { timeline.tracks[ti].clips[ci].masks = nil }
                    }
                }
                timeline.tracks[ti].clips.removeAll { $0.id == front.id }
            }
            var track = topTrack
            track.name = "Subject"
            track.clips = [front]
            timeline.tracks.insert(track, at: 0)
            pruneEmptyTracks()
        }
        startMagicMaskJobs()
        let trackId = timeline.tracks.first { $0.clips.contains { $0.id == front.id } }?.id ?? topTrack.id
        return CutoutReceipt(frontClipId: front.id, trackId: trackId, mask: mask, reused: existing != nil)
    }

    // MARK: - Jobs

    /// Starts tracking for every referenced mask version that has no rendered file and no running job.
    func startMagicMaskJobs() {
        var subjects: [(SubjectMask, isImage: Bool)] = []
        var seen = Set<String>()
        for timeline in timelines {
            for track in timeline.tracks {
                for clip in track.clips {
                    for mask in clip.subjectMasks {
                        guard let subject = mask.subject, seen.insert(subject.version).inserted else { continue }
                        subjects.append((subject, clip.mediaType == .image))
                    }
                }
            }
        }
        guard !subjects.isEmpty else { return }
        guard magicMasks.hasScannedPackage else {
            magicMasks.scanPackage(mediaDirectory: projectURL?.appendingPathComponent(Project.mediaDirectoryName, isDirectory: true)) {
                [weak self] foundAny in
                self?.startMagicMaskJobs()
                if foundAny { self?.videoEngine?.rebuild() }
            }
            return
        }
        for (subject, isImage) in subjects where magicMasks.status(version: subject.version) == .pending {
            // A cloud mask is paid: it only runs for the request that created it, never again on reopen.
            if subject.cloudPrompt != nil, !cloudMaskRequests.contains(subject.version) {
                magicMasks.finish(subject.version, failure: "The cloud mask was interrupted before it finished. Create it again.")
                continue
            }
            startMagicMaskJob(subject, isImage: isImage)
        }
    }

    func cancelMagicMaskJob(version: String) {
        magicMasks.cancel(version)
        magicMasks.finish(version, failure: "Cancelled")
    }

    func retryMagicMaskJob(version: String) {
        magicMasks.clearFailure(version)
        startMagicMaskJobs()
    }

    private func startMagicMaskJob(_ subject: SubjectMask, isImage: Bool) {
        guard let sourceURL = mediaResolver.expectedURL(for: subject.mediaRef) else {
            magicMasks.finish(subject.version, failure: "The clip's media is offline.")
            return
        }
        guard projectURL != nil else {
            magicMasks.finish(subject.version, failure: MaskEditError.noProject.localizedDescription)
            return
        }
        // A parent that isn't rendered yet blocks this version until it is.
        if let parent = subject.parentVersion, !magicMasks.ready.contains(parent) {
            guard magicMasks.isRunning(parent) else {
                magicMasks.finish(subject.version, failure: "The mask this edit builds on is not available. Track the mask again.")
                return
            }
            return
        }
        let parentURL = subject.parentVersion.flatMap { readyMaskURLs()[$0] }?
            .deletingLastPathComponent()
            .appendingPathComponent(SubjectMask.framesFileName(version: subject.parentVersion ?? ""))
        let version = subject.version
        let store = magicMasks
        Log.preview.notice("magic mask start version=\(version.prefix(8)) target=\(subject.target.rawValue) refine=\(subject.pass == nil)")
        let task = Task { [weak self] in
            do {
                let parent: MagicMaskFrames? = if let parentURL { try await MagicMaskFiles.loadFrames(at: parentURL) } else { nil }
                let frames: MagicMaskFrames
                if let prompt = subject.cloudPrompt, let pass = subject.pass, parent == nil {
                    frames = try await CloudSmartMask.run(
                        sourceURL: sourceURL, startSeconds: pass.startSeconds, endSeconds: pass.endSeconds, prompt: prompt
                    ) { value in
                        Task { @MainActor in store.report(version, progress: value) }
                    }
                } else {
                    let job = MagicMaskTracker.Job(sourceURL: sourceURL, isImage: isImage, target: subject.target,
                                                   pass: subject.pass, parent: parent, strokes: subject.strokes)
                    frames = try await MagicMaskTracker.run(job) { value in
                        Task { @MainActor in store.report(version, progress: value) }
                    }
                }
                let staged = try await MagicMaskFiles.stage(frames)
                guard let self, !Task.isCancelled else {
                    try? FileManager.default.removeItem(at: staged.video)
                    try? FileManager.default.removeItem(at: staged.frames)
                    return
                }
                _ = try await self.commitStagedProjectMedia(staged.frames, filename: SubjectMask.framesFileName(version: version))
                _ = try await self.commitStagedProjectMedia(staged.video, filename: SubjectMask.fileName(version: version))
                store.finish(version, failure: nil)
                Log.preview.notice("magic mask ready version=\(version.prefix(8)) frames=\(frames.frames.count)")
                self.startMagicMaskJobs()
                self.videoEngine?.rebuild()
            } catch is CancellationError {
                Log.preview.notice("magic mask cancelled version=\(version.prefix(8)) taskCancelled=\(Task.isCancelled)")
                store.finish(version, failure: "Cancelled")
            } catch {
                Log.preview.error("magic mask failed version=\(version.prefix(8)): \(Log.detail(error))")
                store.finish(version, failure: error.localizedDescription)
                self?.startMagicMaskJobs()
            }
        }
        magicMasks.begin(version, task: task)
    }
}

extension EditorViewModel {
    /// Clip effect stacks, or the effect stacks of specific masks on those clips.
    struct EffectScope {
        let clipIds: [String]
        /// clip id → mask ids; nil targets the clips' own stacks.
        let maskIds: [String: [String]]?
    }

    /// One undo step that rewrites each scoped stack with the same edit.
    func mutateEffectStacks(_ scope: EffectScope, actionName: String, _ edit: (inout [Effect]) -> Void) {
        mutateClips(ids: Set(scope.clipIds), actionName: actionName) { clip in
            guard let maskIds = scope.maskIds?[clip.id] else {
                var stack = clip.effects ?? []
                edit(&stack)
                clip.effects = stack.isEmpty ? nil : stack
                return
            }
            for index in (clip.masks ?? []).indices where maskIds.contains(clip.masks![index].id) {
                edit(&clip.masks![index].effects)
            }
        }
    }
}
