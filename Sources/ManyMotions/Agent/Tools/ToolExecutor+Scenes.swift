import Foundation

extension ToolExecutor {
    private static let detectScenesAllowedKeys: Set<String> = ["mediaRef", "timelineId", "startFrame", "endFrame"]

    // MARK: detect_scenes

    func detectScenes(_ editor: EditorViewModel, _ args: [String: Any]) async throws -> ToolResult {
        try validateUnknownKeys(args, allowed: Self.detectScenesAllowedKeys, path: "detect_scenes")
        if let mediaRef = args.string("mediaRef") {
            guard args["startFrame"] == nil, args["endFrame"] == nil, args["timelineId"] == nil else {
                throw ToolError("detect_scenes with mediaRef returns source cuts; omit timelineId, startFrame, and endFrame.")
            }
            let asset = try asset(mediaRef, editor: editor)
            guard asset.type == .video else { throw ToolError("\(mediaRef) is \(asset.type.rawValue); scene detection reads video.") }
            let analysis: SceneAnalysis
            do {
                analysis = try await SceneDetector.analysis(for: asset.url, mediaRef: asset.id)
            } catch {
                throw ToolError("detect_scenes: \(error.localizedDescription)")
            }
            return try scenesJSON([
                "mediaRef": mediaRef,
                "durationSeconds": analysis.duration,
                "cuts": analysis.cuts.map { ["seconds": $0.seconds, "transition": $0.transition.rawValue, "confidence": $0.confidence] },
            ])
        }

        let timelineId = try args.string("timelineId").map { try Self.resolveTimelineId($0, in: editor) } ?? editor.activeTimelineId
        guard let timeline = editor.timeline(for: timelineId) else { throw ToolError("Timeline not found: \(timelineId)") }
        let start = args.int("startFrame") ?? 0
        let end = args.int("endFrame") ?? timeline.totalFrames
        guard start >= 0, end > start else { throw ToolError("endFrame must be greater than startFrame (>= 0).") }

        var candidates: [(trackIndex: Int, clip: Clip)] = []
        var sources: [String: MediaAsset] = [:]
        var skipped: [String: String] = [:]
        for (trackIndex, track) in timeline.tracks.enumerated() where track.type == .video && !track.hidden {
            for clip in track.clips where clip.endFrame > start && clip.startFrame < end && EditorViewModel.fillsFrame(clip) {
                guard let asset = editor.mediaAssets.first(where: { $0.id == clip.mediaRef }), asset.type == .video else {
                    skipped[clip.mediaRef] = "not a video file in the media library"
                    continue
                }
                candidates.append((trackIndex, clip))
                sources[asset.id] = asset
            }
        }
        var analyses: [String: SceneAnalysis] = [:]
        for (id, asset) in sources.sorted(by: { $0.key < $1.key }) {
            try Task.checkCancellation()
            do {
                analyses[id] = try await SceneDetector.analysis(for: asset.url, mediaRef: id)
            } catch {
                skipped[id] = error.localizedDescription
            }
        }
        var cuts: [[String: Any]] = []
        for candidate in candidates {
            guard let analysis = analyses[candidate.clip.mediaRef] else { continue }
            for cut in EditorViewModel.sceneCuts(in: candidate.clip, trackIndex: candidate.trackIndex, analysis: analysis, fps: timeline.fps)
            where cut.frame >= start && cut.frame < end {
                guard editor.mainPictureClip(at: cut.frame, in: timeline)?.clip.id == cut.clipId else { continue }
                cuts.append([
                    "frame": cut.frame,
                    "clipId": cut.clipId,
                    "mediaRef": cut.mediaRef,
                    "sourceSeconds": cut.sourceSeconds,
                    "transition": cut.cut.transition.rawValue,
                    "confidence": cut.cut.confidence,
                ])
            }
        }
        cuts.sort { ($0["frame"] as? Int ?? 0) < ($1["frame"] as? Int ?? 0) }
        var payload: [String: Any] = ["timelineId": timelineId, "cuts": cuts]
        if !skipped.isEmpty {
            payload["skipped"] = skipped.sorted { $0.key < $1.key }.map { ["mediaRef": $0.key, "reason": $0.value] }
        }
        return try scenesJSON(payload)
    }

    private func scenesJSON(_ payload: [String: Any]) throws -> ToolResult {
        guard let json = Self.jsonString(roundJSONFloatingPointNumbers(payload, toPlaces: 3)) else {
            throw ToolError("detect_scenes: failed to encode result")
        }
        return .ok(json)
    }
}
