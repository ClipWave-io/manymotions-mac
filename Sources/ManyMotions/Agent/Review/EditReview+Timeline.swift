import Foundation

/// Structure checks that need only the timeline model: cut rhythm, beat alignment, black gaps, the opening.
extension EditReview {
    static func isPicture(_ clip: Clip) -> Bool {
        clip.cutoutOfClipId == nil && [.video, .image, .sequence, .lottie].contains(clip.mediaType)
    }

    /// Frames where the picture changes: starts and ends of picture clips, inside (0, totalFrames).
    static func cutFrames(in timeline: Timeline) -> [Int] {
        let total = timeline.totalFrames
        var cuts = Set<Int>()
        for track in timeline.tracks where track.type == .video && !track.hidden {
            for clip in track.clips where isPicture(clip) {
                if clip.startFrame > 0, clip.startFrame < total { cuts.insert(clip.startFrame) }
                if clip.endFrame > 0, clip.endFrame < total { cuts.insert(clip.endFrame) }
            }
        }
        return cuts.sorted()
    }

    /// Spans with no picture at all (black), at least `minimumFrames` long.
    static func blackGaps(in timeline: Timeline, minimumFrames: Int = 2) -> [Range<Int>] {
        let total = timeline.totalFrames
        guard total > 0 else { return [] }
        var spans: [Range<Int>] = []
        for track in timeline.tracks where track.type == .video && !track.hidden {
            for clip in track.clips where isPicture(clip) && clip.durationFrames > 0 {
                spans.append(clip.startFrame..<clip.endFrame)
            }
        }
        spans.sort { $0.lowerBound < $1.lowerBound }
        var gaps: [Range<Int>] = []
        var cursor = 0
        for span in spans {
            if span.lowerBound > cursor, span.lowerBound - cursor >= minimumFrames {
                gaps.append(cursor..<span.lowerBound)
            }
            cursor = max(cursor, span.upperBound)
        }
        if total - cursor >= minimumFrames { gaps.append(cursor..<total) }
        return gaps
    }

    /// Source-second beats of a clip's media mapped onto the timeline frames the clip actually plays.
    static func timelineBeats(_ sourceSeconds: [Double], clip: Clip, fps: Int) -> [Int] {
        guard clip.speed > 0 else { return [] }
        return sourceSeconds.compactMap { t -> Int? in
            let sourceFrame = t * Double(fps) - Double(clip.trimStartFrame)
            guard sourceFrame >= 0 else { return nil }
            let frame = clip.startFrame + Int((sourceFrame / clip.speed).rounded())
            return frame < clip.endFrame ? frame : nil
        }
    }

    static func rhythm(
        timeline: Timeline,
        beats: [Int],
        downbeats: [Int],
        hasCaptionsOrTextBy1s: Bool
    ) -> (payload: [String: Any], issues: [Issue]) {
        let fps = Double(max(1, timeline.fps))
        let total = timeline.totalFrames
        let cuts = cutFrames(in: timeline)
        let bounds = [0] + cuts + [total]
        let shots = zip(bounds, bounds.dropFirst()).map { Double($1 - $0) / fps }.filter { $0 > 0 }
        var payload: [String: Any] = [
            "durationSeconds": round2(Double(total) / fps),
            "shots": shots.count,
            "shotSeconds": shots.map(round2),
            "averageShotSeconds": round2(shots.isEmpty ? 0 : shots.reduce(0, +) / Double(shots.count)),
            "longestShotSeconds": round2(shots.max() ?? 0),
        ]
        var issues: [Issue] = []
        if !beats.isEmpty, !cuts.isEmpty {
            let tolerance = max(2, Int((fps * 0.07).rounded()))
            let grid = (beats + downbeats).sorted()
            let onBeat = cuts.filter { cut in grid.contains { abs($0 - cut) <= tolerance } }
            payload["cutsOnBeat"] = "\(onBeat.count)/\(cuts.count)"
            let offBeat = cuts.filter { !onBeat.contains($0) }
            if !offBeat.isEmpty { payload["offBeatCutFrames"] = Array(offBeat.prefix(12)) }
            if Double(onBeat.count) / Double(cuts.count) < 0.6 {
                issues.append(Issue(
                    kind: "off_beat", frame: offBeat.first, clipId: nil,
                    detail: "Only \(onBeat.count) of \(cuts.count) cuts land within \(tolerance) frames of a beat.",
                    fix: "Snap cut points to the music's downbeats (detect_beats → map source seconds through the music clip's start/trim/speed)."
                ))
            }
        }
        let gaps = blackGaps(in: timeline)
        if !gaps.isEmpty {
            payload["blackGaps"] = gaps.map { [$0.lowerBound, $0.upperBound] }
            issues.append(Issue(
                kind: "black_gap", frame: gaps[0].lowerBound, clipId: nil,
                detail: "No picture in \(gaps.map { "[\($0.lowerBound), \($0.upperBound))" }.joined(separator: ", ")).",
                fix: "Close the gap (move clips together or extend a neighbour) unless a black beat is intended."
            ))
        }
        let firstShot = shots.first ?? 0
        let startsBlack = gaps.first?.lowerBound == 0
        payload["hook"] = [
            "firstShotSeconds": round2(firstShot),
            "textBy1s": hasCaptionsOrTextBy1s,
            "startsBlack": startsBlack,
        ]
        if startsBlack || (!hasCaptionsOrTextBy1s && firstShot > 2.5) {
            issues.append(Issue(
                kind: "slow_hook", frame: 0, clipId: nil,
                detail: startsBlack
                    ? "The video opens on black."
                    : "Nothing lands in the first second: no text by 1 s and the first shot runs \(round2(firstShot)) s.",
                fix: "Open on the strongest moment and put a short hook line (or the first caption) on screen by 0.5 s."
            ))
        }
        return (payload, issues)
    }

    /// Frames from a text clip's start until its animation has fully landed (0 when static).
    static func settleFrames(_ clip: Clip) -> Int {
        guard let anim = clip.textAnimation, anim.isActive else { return 0 }
        let content = clip.textContent ?? ""
        let hand = max(1, anim.perWordFrames)
        switch anim.renderMode {
        case .perLetter:
            let letters = content.filter { !$0.isWhitespace }.count
            return TextAnimator.letterTimings(count: max(1, letters), anim: anim).last?.endFrame ?? hand * 2
        case .perLine:
            let lines = max(1, content.split(separator: "\n").count)
            return TextAnimator.lineTiming(index: lines - 1, anim: anim).endFrame
        case .perWord:
            let words = max(1, content.split(whereSeparator: \.isWhitespace).count)
            return (words - 1) * hand + TextAnimator.entranceFrames(anim)
        case .typewriter, .counting, .strokeDraw:
            return clip.durationFrames * 3 / 4
        case .entrance:
            return TextAnimator.entranceFrames(anim)
        }
    }

    /// Titles whose animation never finishes before the clip ends (letters caught mid-flight).
    static func animationIssues(_ timeline: Timeline) -> [Issue] {
        let fps = max(1, timeline.fps)
        var out: [Issue] = []
        for track in timeline.tracks where track.type == .video && !track.hidden {
            for clip in track.clips where clip.mediaType == .text && clip.captionGroupId == nil {
                let settle = settleFrames(clip)
                guard settle > 0, clip.durationFrames < settle + fps / 4 else { continue }
                out.append(Issue(
                    kind: "animation_cut_short", frame: clip.startFrame, clipId: clip.id,
                    detail: "\"\((clip.textContent ?? "").prefix(30))\" lasts \(clip.durationFrames) frames but its \(clip.textAnimation?.preset.rawValue ?? "") animation needs \(settle) to land, so viewers only see it mid-motion.",
                    fix: "Use a fast whole-word entrance (popIn / punchIn, perWordFrames 3-4) for beat-length words, or hold the text longer."
                ))
                if out.count >= 6 { return out }
            }
        }
        return out
    }

    static func round2(_ v: Double) -> Double { (v * 100).rounded() / 100 }
}
