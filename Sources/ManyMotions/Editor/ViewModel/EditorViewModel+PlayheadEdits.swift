import Foundation

struct SourceMarks: Equatable, Sendable {
    var inFrame: Int?
    var outFrame: Int?

    /// Half-open marked span, defaulting the missing side to the media's ends.
    func range(durationFrames: Int) -> Range<Int>? {
        let lower = max(0, inFrame ?? 0)
        let upper = min(durationFrames, outFrame ?? durationFrames)
        guard upper > lower else { return nil }
        return lower..<upper
    }
}

/// Playhead-driven edits (ripple and gap trims), source in/out marks, and timeline navigation helpers.
extension EditorViewModel {

    /// Clips a playhead trim targets: selected clips under the playhead, else the topmost visual clip under it.
    func playheadTrimTargets() -> [Clip] {
        let frame = currentFrame
        let selected = selectedClipIds.compactMap(clipFor(id:)).filter { frame > $0.startFrame && frame < $0.endFrame }
        if !selected.isEmpty { return selected.sorted { $0.id < $1.id } }
        for track in timeline.tracks where !track.hidden {
            if let clip = track.clips.first(where: { frame > $0.startFrame && frame < $0.endFrame }) {
                return [clip]
            }
        }
        return []
    }

    /// Q: removes everything from the clip's start to the playhead and closes the gap.
    func rippleTrimStartToPlayhead() {
        let targets = playheadTrimTargets()
        guard let lead = targets.first else { return }
        let newPlayhead = lead.startFrame
        undo.perform("Ripple Trim Start") {
            for clip in independentOfLinkedPartners(targets) {
                guard let current = clipFor(id: clip.id), currentFrame > current.startFrame, currentFrame < current.endFrame else { continue }
                rippleTrimClip(clipId: clip.id, edge: .left, deltaFrames: currentFrame - current.startFrame, propagateToLinked: true)
            }
        }
        seekToFrame(newPlayhead)
    }

    /// W: removes everything from the playhead to the clip's end and closes the gap.
    func rippleTrimEndToPlayhead() {
        let targets = playheadTrimTargets()
        guard !targets.isEmpty else { return }
        undo.perform("Ripple Trim End") {
            for clip in independentOfLinkedPartners(targets) {
                guard let current = clipFor(id: clip.id), currentFrame > current.startFrame, currentFrame < current.endFrame else { continue }
                rippleTrimClip(clipId: clip.id, edge: .right, deltaFrames: currentFrame - current.endFrame, propagateToLinked: true)
            }
        }
    }

    /// Drops clips whose linked partner is already targeted, since ripple trims propagate to partners.
    private func independentOfLinkedPartners(_ clips: [Clip]) -> [Clip] {
        var covered = Set<String>()
        return clips.filter { clip in
            guard !covered.contains(clip.id) else { return false }
            covered.insert(clip.id)
            covered.formUnion(linkedPartnerIds(of: clip.id))
            return true
        }
    }

    // MARK: - Source in/out

    var activeSourceAssetId: String? {
        if case .mediaAsset(let id, _, let type) = activePreviewTab, type == .video || type == .audio { return id }
        return nil
    }

    func markSourceIn(atFrame frame: Int? = nil) {
        guard let id = activeSourceAssetId else { return }
        let value = min(max(0, frame ?? sourcePlayheadFrame), activePreviewDurationFrames)
        var marks = sourceMarks[id] ?? SourceMarks()
        marks.inFrame = value
        if let out = marks.outFrame, out <= value { marks.outFrame = nil }
        sourceMarks[id] = marks
    }

    func markSourceOut(atFrame frame: Int? = nil) {
        guard let id = activeSourceAssetId else { return }
        let value = min(max(0, frame ?? sourcePlayheadFrame), activePreviewDurationFrames)
        var marks = sourceMarks[id] ?? SourceMarks()
        marks.outFrame = value
        if let start = marks.inFrame, start >= value { marks.inFrame = nil }
        sourceMarks[id] = marks
    }

    func clearSourceMarks() {
        guard let id = activeSourceAssetId else { return }
        sourceMarks[id] = nil
    }

    /// The marked source span in seconds, the drag payload's unit.
    func markedSourceSegment(assetId: String) -> ClosedRange<Double>? {
        guard let marks = sourceMarks[assetId],
              let asset = mediaAssetsById[assetId],
              timeline.fps > 0 else { return nil }
        let duration = secondsToFrame(seconds: asset.duration, fps: timeline.fps)
        guard let range = marks.range(durationFrames: duration) else { return nil }
        let fps = Double(timeline.fps)
        return Double(range.lowerBound) / fps...Double(range.upperBound) / fps
    }

    // MARK: - Timeline zoom

    func zoomTimeline(by factor: Double) {
        zoomScale = min(Zoom.max, max(minZoomScale, zoomScale * factor))
    }

    /// Fits the whole timeline into the visible width and scrolls to its start.
    func zoomToFitTimeline() {
        zoomScale = minZoomScale
        timelineScrollRestoreX = 0
    }
}
