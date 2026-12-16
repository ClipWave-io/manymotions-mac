import CoreGraphics
import Foundation

extension ToolExecutor {
    private static let reviewEditAllowedKeys: Set<String> = ["startFrame", "endFrame", "maxFrames"]
    private static let reviewEditDefaultFrames = 6
    private static let reviewEditMaxFrames = 12
    private static let reviewEditMaxDimension: CGFloat = 512

    /// Renders the cut at chosen frames, measures every text layer against faces, the salient subject and safe areas,
    /// and checks the cut rhythm; returns one annotated contact sheet plus numbers and a list of issues to fix.
    func reviewEdit(_ editor: EditorViewModel, _ args: [String: Any]) async throws -> ToolResult {
        try validateUnknownKeys(args, allowed: Self.reviewEditAllowedKeys, path: "review_edit")
        let timeline = editor.timeline
        let total = timeline.totalFrames
        guard total > 0 else { throw ToolError("Timeline is empty — nothing to review.") }
        let start = max(0, min(args.int("startFrame") ?? 0, total - 1))
        let end = min(total, max(start + 1, args.int("endFrame").flatMap { $0 > 0 ? $0 : nil } ?? total))
        let even = max(1, min(args.int("maxFrames") ?? Self.reviewEditDefaultFrames, Self.reviewEditMaxFrames))
        let frames = Self.reviewFrames(timeline, range: start..<end, even: even)

        let canvas = CGSize(width: timeline.width, height: timeline.height)
        let renderSize = Self.reviewFit(canvas)
        var plateTimeline = timeline
        for t in plateTimeline.tracks.indices {
            plateTimeline.tracks[t].clips.removeAll { $0.mediaType == .text }
        }
        let hasPicture = timeline.tracks.contains { track in
            track.type == .video && !track.hidden && track.clips.contains(where: EditReview.isPicture)
        }
        let composites: [(frame: Int, image: CGImage)]
        let plates: [(frame: Int, image: CGImage)]
        if hasPicture {
            composites = try await renderTimelineFrames(timeline, frames: frames, editor: editor, maximumSize: renderSize)
            plates = try await renderTimelineFrames(plateTimeline, frames: frames, editor: editor, maximumSize: renderSize)
        } else {
            // Text on an empty canvas: the export shows it over black.
            let rendered = await EditReview.textOverBlack(timeline, frames: frames, size: renderSize)
            composites = rendered.map { ($0.frame, $0.composite) }
            plates = rendered.map { ($0.frame, $0.plate) }
        }
        var inputs: [EditReview.FrameInput] = []
        for (frame, composite) in composites {
            guard let plate = plates.first(where: { $0.frame == frame })?.image else { continue }
            inputs.append(EditReview.FrameInput(
                frame: frame, composite: composite, plate: plate,
                texts: Self.textLayers(at: frame, in: timeline)
            ))
        }
        guard !inputs.isEmpty else { throw ToolError("Failed to render timeline frames.") }

        let aspect = canvas.width / max(1, canvas.height)
        let fps = timeline.fps
        let reports = await EditReview.analyze(inputs, fps: fps, aspect: aspect)
        let sheet = await EditReview.contactSheet(inputs, reports: reports, fps: fps, aspect: aspect)

        var beats: [Int] = []
        var downbeats: [Int] = []
        for track in timeline.tracks where track.type == .audio && !track.muted {
            for clip in track.clips {
                guard let asset = editor.mediaAssets.first(where: { $0.id == clip.mediaRef }),
                      let cached = await BeatDetector.cachedAnalysis(for: asset.url, mediaRef: asset.id) else { continue }
                beats += EditReview.timelineBeats(cached.analysis.beats, clip: clip, fps: fps)
                downbeats += EditReview.timelineBeats(cached.analysis.downbeats, clip: clip, fps: fps)
            }
        }
        let textEarly = timeline.tracks.contains { track in
            !track.hidden && track.clips.contains { $0.mediaType == .text && $0.startFrame < fps }
        }
        let rhythm = EditReview.rhythm(timeline: timeline, beats: beats, downbeats: downbeats, hasCaptionsOrTextBy1s: textEarly)
        var spoken: [EditReview.SpokenWord] = []
        if let session = lastTranscriptSession, session.timelineId == editor.activeTimelineId,
           let transcript = try? await timelineTranscript(editor, session: session) {
            spoken = transcript.words.map { EditReview.SpokenWord(text: $0.text, start: $0.startFrame, end: $0.endFrame) }
        }
        if spoken.isEmpty { spoken = EditReview.captionWords(in: timeline) }
        let timing = EditReview.timingIssues(timeline: timeline, words: spoken, beats: (beats + downbeats).sorted())
        let issues = EditReview.frameIssues(reports, aspect: aspect) + EditReview.animationIssues(timeline)
            + timing.issues + rhythm.issues

        let payload: [String: Any] = [
            "verdict": issues.isEmpty ? "pass" : "fix \(issues.count) issue\(issues.count == 1 ? "" : "s"), then review again",
            "issues": issues.map(\.payload),
            "sheet": "One cell per frame (label f<frame> <seconds>). Yellow = text, green = captions, red = faces, magenta = hands and what they hold, cyan = salient objects, dashed = safe area. Tags match texts[].tag.",
            "coordinates": "boxes are [x, y, w, h], canvas 0-1, origin top-left",
            "safeArea": EditReview.safeArea(aspect: aspect).payload,
            "clearBands": EditReview.clearBands(reports, aspect: aspect),
            "rhythm": rhythm.payload,
            "timing": timing.payload,
            "frames": reports.map { report -> [String: Any] in
                [
                    "frame": report.frame,
                    "seconds": EditReview.round2(report.seconds),
                    "faces": report.faces.map(\.payload),
                    "subjects": report.subjects.map(\.payload),
                    "hands": report.hands.map(\.payload),
                    "texts": report.texts.map { m -> [String: Any] in
                        var out: [String: Any] = [
                            "tag": m.tag,
                            "clipId": m.clipId,
                            "text": m.text,
                            "kind": m.isCaption ? "caption" : "text",
                            "box": m.box.payload,
                            "contrast": EditReview.round2(m.contrast),
                            "visible": EditReview.round2(m.visible),
                            "opacity": EditReview.round2(m.opacity),
                            "saliency": EditReview.round2(m.saliency),
                            "faceCover": EditReview.round2(m.faceCover),
                            "actionCover": EditReview.round2(m.actionCover),
                        ]
                        if m.behindSubject { out["behindSubject"] = true }
                        if !m.settled { out["animating"] = true }
                        if m.moving { out["moving"] = true }
                        return out
                    },
                ]
            },
        ]
        guard let json = Self.jsonString(payload) else { throw ToolError("Failed to encode review.") }
        var blocks: [ToolResult.Block] = []
        if let sheet { blocks.append(.image(base64: sheet.base64EncodedString(), mediaType: "image/jpeg")) }
        blocks.append(.text(json))
        return ToolResult(content: blocks, isError: false)
    }

    /// Even samples plus the moments that fail most often: 0.5 s (hook), each title once settled and mid-entrance.
    static func reviewFrames(_ timeline: Timeline, range: Range<Int>, even: Int) -> [Int] {
        let fps = max(1, timeline.fps)
        var picks: [Int] = []
        func add(_ frame: Int) {
            guard range.contains(frame), !picks.contains(where: { abs($0 - frame) < max(2, fps / 10) }) else { return }
            picks.append(frame)
        }
        add(min(range.upperBound - 1, range.lowerBound + fps / 2))
        let titles = timeline.tracks.filter { !$0.hidden }.flatMap(\.clips)
            .filter { $0.mediaType == .text && $0.captionGroupId == nil && range.overlaps($0.startFrame..<$0.endFrame) }
            .sorted { $0.startFrame < $1.startFrame }
        for clip in titles.prefix(4) {
            add(settledFrame(clip, fps: fps))
        }
        for clip in titles.prefix(4) where EditReview.settleFrames(clip) > 2 {
            add(clip.startFrame + EditReview.settleFrames(clip) / 2)
            if picks.count >= reviewEditMaxFrames - 2 { break }
        }
        for clip in titles.prefix(3) where clip.positionTrack != nil || clip.scaleTrack != nil {
            for q in [0.25, 0.5, 0.75] where picks.count < reviewEditMaxFrames - 1 {
                add(clip.startFrame + Int(Double(clip.durationFrames) * q))
            }
        }
        let span = range.count
        for i in 0..<even where picks.count < reviewEditMaxFrames {
            add(range.lowerBound + Int(Double(span) * (Double(i) + 0.5) / Double(even)))
        }
        return picks.sorted()
    }

    /// First frame where the title has landed, or its last frame when it never does.
    static func settledFrame(_ clip: Clip, fps: Int) -> Int {
        let settle = EditReview.settleFrames(clip)
        let target = settle > 0 ? settle + 1 : min(clip.durationFrames / 2, fps / 2)
        return clip.startFrame + min(max(0, clip.durationFrames - 1), target)
    }

    /// Text layers on screen at `frame`, flagged when a cutout of the footage sits on a track above them.
    static func textLayers(at frame: Int, in timeline: Timeline) -> [EditReview.TextLayer] {
        let fps = max(1, timeline.fps)
        var layers: [EditReview.TextLayer] = []
        for (index, track) in timeline.tracks.enumerated() where track.type == .video && !track.hidden {
            for clip in track.clips where clip.mediaType == .text && clip.startFrame <= frame && frame < clip.endFrame {
                let behind = timeline.tracks[..<index].contains { above in
                    !above.hidden && above.clips.contains {
                        $0.cutoutOfClipId != nil && $0.startFrame <= frame && frame < $0.endFrame
                    }
                }
                let settled = clip.captionGroupId != nil
                    ? frame - clip.startFrame >= min(clip.durationFrames - 1, EditReview.settleFrames(clip))
                    : frame >= settledFrame(clip, fps: fps)
                layers.append(EditReview.TextLayer(
                    clip: clip, isCaption: clip.captionGroupId != nil, behindSubject: behind, settled: settled
                ))
            }
        }
        return layers
    }

    private static func reviewFit(_ size: CGSize) -> CGSize {
        let longest = max(size.width, size.height)
        guard longest > reviewEditMaxDimension else { return size }
        let scale = reviewEditMaxDimension / longest
        return CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
    }
}
