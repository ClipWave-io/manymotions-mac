import Foundation

/// Scene detection on the timeline: shared by Split at Scene Cuts, Split into Scenes, and the Agent's detect_scenes.
extension EditorViewModel {
    struct TimelineSceneCut: Equatable {
        let frame: Int
        let clipId: String
        let trackIndex: Int
        let mediaRef: String
        let sourceSeconds: Double
        let cut: SceneCut
    }

    /// Timeline frames inside `clip` where its source changes shot; the clip's own head is not a cut.
    static func sceneCuts(in clip: Clip, trackIndex: Int, analysis: SceneAnalysis, fps: Int) -> [TimelineSceneCut] {
        analysis.cuts.compactMap { cut in
            guard let frame = clip.timelineFrame(sourceSeconds: cut.seconds, fps: fps),
                  frame > clip.startFrame, frame < clip.endFrame else { return nil }
            return TimelineSceneCut(frame: frame, clipId: clip.id, trackIndex: trackIndex,
                                    mediaRef: clip.mediaRef, sourceSeconds: cut.seconds, cut: cut)
        }
    }

    /// Whether a clip is the main picture: a visible video clip that fills the canvas.
    static func fillsFrame(_ clip: Clip) -> Bool {
        clip.mediaType == .video && clip.opacity > 0.99
            && clip.transform.width >= 0.98 && clip.transform.height >= 0.98
    }

    /// The main-picture clip at a frame: the topmost visible full-frame video clip.
    func mainPictureClip(at frame: Int, in timeline: Timeline) -> (trackIndex: Int, clip: Clip)? {
        for (index, track) in timeline.tracks.enumerated() where track.type == .video && !track.hidden {
            if let clip = track.clips.first(where: { $0.startFrame <= frame && frame < $0.endFrame && Self.fillsFrame($0) }) {
                return (index, clip)
            }
        }
        return nil
    }

    /// Splits one clip at every shot change its source shows inside it, as one undoable edit.
    @discardableResult
    func splitAtSceneCuts(clipId: String, analysis: SceneAnalysis) -> Int {
        guard let location = findClip(id: clipId) else { return 0 }
        let clip = timeline.tracks[location.trackIndex].clips[location.clipIndex]
        let cuts = Self.sceneCuts(in: clip, trackIndex: location.trackIndex, analysis: analysis, fps: timeline.fps)
        guard !cuts.isEmpty else { return 0 }
        _ = splitClips(at: cuts.map { (trackIndex: $0.trackIndex, atFrame: $0.frame) })
        return cuts.count
    }

    /// Places each shot of a video as its own clip after the timeline's end, on a new video track.
    @discardableResult
    func placeScenes(of asset: MediaAsset, analysis: SceneAnalysis) -> [String] {
        let bounds = [0] + analysis.cuts.map(\.seconds) + [asset.duration]
        let scenes = zip(bounds, bounds.dropFirst()).filter { $1 - $0 > 0 }
        guard scenes.count > 1 else { return [] }
        return undo.perform("Split into Scenes") {
            let trackIndex = insertTrack(at: 0, type: .video)
            var cursor = timeline.totalFrames
            var placed: [String] = []
            for (start, end) in scenes {
                let duration = max(1, secondsToFrame(seconds: end - start, fps: timeline.fps))
                placed += placeClip(asset: asset, trackIndex: trackIndex, startFrame: cursor,
                                    durationFrames: duration, sourceSegment: start...end)
                cursor += duration
            }
            let ids = placed
            registerTimelineUndo("Split into Scenes") { vm in vm.removeClips(ids: Set(ids)) }
            notifyTimelineChanged()
            return placed
        }
    }

    /// Split at Scene Cuts from the timeline menu: detects, then splits if the clip still exists.
    func splitClipAtSceneCuts(clipId: String) {
        guard let clip = clipFor(id: clipId), let asset = mediaAssets.first(where: { $0.id == clip.mediaRef }) else { return }
        let url = asset.url
        let mediaRef = asset.id
        mediaPanelToast = MediaPanelToast(message: L10n.string("Detecting scenes…"))
        Task { @MainActor [weak self] in
            do {
                let analysis = try await SceneDetector.analysis(for: url, mediaRef: mediaRef)
                guard let self, self.clipFor(id: clipId) != nil else { return }
                let count = self.splitAtSceneCuts(clipId: clipId, analysis: analysis)
                self.mediaPanelToast = MediaPanelToast(message: count == 0
                    ? L10n.string("No scene cuts found in this clip.")
                    : L10n.string("Split at \(count) scene cuts."))
            } catch {
                self?.mediaPanelToast = MediaPanelToast(message: L10n.string("Scene detection failed: \(error.localizedDescription)"), kind: .warning)
            }
        }
    }

    /// Split into Scenes from the media library: each shot becomes its own clip at the end of the timeline.
    func splitAssetIntoScenes(assetId: String) {
        guard let asset = mediaAssets.first(where: { $0.id == assetId }), asset.type == .video else { return }
        let url = asset.url
        mediaPanelToast = MediaPanelToast(message: L10n.string("Detecting scenes…"))
        Task { @MainActor [weak self] in
            do {
                let analysis = try await SceneDetector.analysis(for: url, mediaRef: assetId)
                guard let self, let current = self.mediaAssets.first(where: { $0.id == assetId }), current.url == url else { return }
                let placed = self.placeScenes(of: current, analysis: analysis)
                self.mediaPanelToast = MediaPanelToast(message: placed.isEmpty
                    ? L10n.string("No scene cuts found in this video.")
                    : L10n.string("Added \(analysis.cuts.count + 1) scenes to the timeline."))
            } catch {
                self?.mediaPanelToast = MediaPanelToast(message: L10n.string("Scene detection failed: \(error.localizedDescription)"), kind: .warning)
            }
        }
    }
}
