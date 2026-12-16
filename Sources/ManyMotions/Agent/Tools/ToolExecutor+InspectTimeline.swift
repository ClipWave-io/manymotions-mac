import AVFoundation
import CoreGraphics
import Foundation

extension ToolExecutor {
    private static let inspectTimelineAllowedKeys: Set<String> = ["startFrame", "endFrame", "maxFrames", "region", "maskId"]
    private static let inspectTimelineDefaultFrames = 6
    private static let inspectTimelineMaxFrames = 12
    private static let inspectTimelineMaxDimension: CGFloat = 512
    private static let inspectTimelineJPEGQuality: CGFloat = 0.7

    /// Renders the composited timeline at one or more frames
    func inspectTimeline(_ editor: EditorViewModel, _ args: [String: Any]) async throws -> ToolResult {
        try validateUnknownKeys(args, allowed: Self.inspectTimelineAllowedKeys, path: "inspect_timeline")

        let region = try InspectRegion.parse(args["region"], path: "inspect_timeline.region")
        var timeline = editor.timeline
        if let maskId = args.string("maskId") {
            timeline = try Self.tintingMask(maskId, in: timeline)
        }
        let totalFrames = timeline.totalFrames
        guard totalFrames > 0 else { throw ToolError("Timeline is empty — nothing to render.") }

        let startFrame = args.int("startFrame") ?? 0
        guard startFrame >= 0, startFrame < totalFrames else {
            throw ToolError("startFrame \(startFrame) out of range [0, \(totalFrames)).")
        }

        let sampledFrames: [Int]
        if let rawEnd = args.int("endFrame"), rawEnd != 0 {
            let endFrame = min(rawEnd, totalFrames)
            guard endFrame > startFrame else {
                throw ToolError("endFrame must be greater than startFrame (\(startFrame)).")
            }
            let span = endFrame - startFrame
            let count = max(1, min(args.int("maxFrames") ?? Self.inspectTimelineDefaultFrames, Self.inspectTimelineMaxFrames, span))
            sampledFrames = (0..<count).map {
                startFrame + Int((Double(span) * (Double($0) + 0.5) / Double(count)).rounded(.down))
            }
        } else {
            sampledFrames = [startFrame]
        }

        let canvas = CGSize(width: timeline.width, height: timeline.height)
        let renderSize = region == nil ? Self.fit(canvas, longestEdge: Self.inspectTimelineMaxDimension) : canvas
        var imageBlocks: [ToolResult.Block] = []
        var renderedFrames: [Int] = []
        for (frame, videoCG) in try await renderTimelineFrames(timeline, frames: sampledFrames, editor: editor, maximumSize: renderSize) {
            // videoComposition already composites text via CustomVideoCompositor.
            guard let picture = region.map({ $0.crop(videoCG) }) ?? videoCG else { continue }
            let labeled = InspectFrameOverlay.apply(picture, caption: "f\(frame)", region: region)
            guard let jpeg = ImageEncoder.encodeJPEG(labeled, quality: Self.inspectTimelineJPEGQuality) else { continue }
            imageBlocks.append(.image(base64: jpeg.base64EncodedString(), mediaType: "image/jpeg"))
            renderedFrames.append(frame)
        }
        guard !imageBlocks.isEmpty else { throw ToolError("Failed to render timeline frames.") }

        var meta: [String: Any] = [
            "fps": timeline.fps,
            "width": Int(renderSize.width),
            "height": Int(renderSize.height),
            "totalFrames": totalFrames,
            "coordinateGrid": InspectFrameOverlay.metadataNote,
            "frames": renderedFrames.map { frame -> [String: Any] in
                ["frame": frame, "clips": Self.visibleClips(at: frame, in: timeline)]
            },
        ]
        if let region {
            meta["region"] = region.payload
            meta["coordinateGrid"] = "grid labels are whole-canvas 0-1 coordinates, origin top-left"
        }
        if let maskId = args.string("maskId") { meta["tintedMaskId"] = maskId }
        guard let metaJSON = Self.jsonString(meta) else { throw ToolError("Failed to encode metadata") }
        return ToolResult(content: imageBlocks + [.text(metaJSON)], isError: false)
    }

    /// Composited frames of `timeline` (not necessarily the project's live one), skipping frames that fail to render.
    func renderTimelineFrames(
        _ timeline: Timeline,
        frames: [Int],
        editor: EditorViewModel,
        maximumSize: CGSize
    ) async throws -> [(frame: Int, image: CGImage)] {
        let canvas = CGSize(width: timeline.width, height: timeline.height)
        let mediaURLs = editor.mediaResolver.expectedURLMap()
        let maskURLs = editor.readyMaskURLs()
        let composition = try await CompositionBuilder.build(
            timeline: timeline,
            resolveURL: { mediaURLs[$0] },
            resolveTimeline: editor.timelineResolver(),
            missingMediaRefs: editor.missingMediaRefs,
            renderSize: canvas,
            resolveMaskURL: { maskURLs[$0] }
        )
        guard (try? await composition.composition.loadTracks(withMediaType: .video).first) != nil else {
            throw ToolError("No video track available in timeline.")
        }
        let generator = AVAssetImageGenerator(asset: composition.composition)
        generator.videoComposition = composition.videoComposition
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = maximumSize
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let timescale = CMTimeScale(timeline.fps)
        var out: [(frame: Int, image: CGImage)] = []
        for frame in frames {
            let time = CMTime(value: CMTimeValue(frame), timescale: timescale)
            guard let image = try? await generator.image(at: time).image else { continue }
            out.append((frame, image))
        }
        return out
    }

    /// A render-only copy of the timeline where one mask's area is tinted, so it shows without touching the project.
    static func tintingMask(_ maskId: String, in timeline: Timeline) throws -> Timeline {
        var copy = timeline
        for t in copy.tracks.indices {
            for c in copy.tracks[t].clips.indices {
                guard var masks = copy.tracks[t].clips[c].masks,
                      let m = masks.firstIndex(where: { $0.id == maskId }) else { continue }
                masks[m].enabled = true
                if masks[m].mode == .cutout { masks[m].mode = .effects }
                masks[m].effects.append(Effect(type: "color.temperature", params: [
                    "temperature": EffectParam(value: 2000), "tint": EffectParam(value: 100),
                ]))
                masks[m].effects.append(Effect(type: "color.exposure", params: ["ev": EffectParam(value: 0.6)]))
                copy.tracks[t].clips[c].masks = masks
                return copy
            }
        }
        throw ToolError("Mask not found on this timeline: \(maskId). get_timeline lists each clip's masks.")
    }

    /// Ids of visual clips on screen at `frame`, top track first; caption clips report their group id once.
    static func visibleClips(at frame: Int, in timeline: Timeline) -> [String] {
        var ids: [String] = []
        var seenGroups = Set<String>()
        for track in timeline.tracks where track.type == .video && !track.hidden {
            for clip in track.clips where clip.startFrame <= frame && frame < clip.startFrame + clip.durationFrames {
                if let gid = clip.captionGroupId {
                    if seenGroups.insert(gid).inserted { ids.append(gid) }
                } else {
                    ids.append(clip.id)
                }
            }
        }
        return ids
    }

    /// Aspect-preserving size whose longest edge is at most `longestEdge`.
    private static func fit(_ size: CGSize, longestEdge: CGFloat) -> CGSize {
        let longest = max(size.width, size.height)
        guard longest > longestEdge else { return size }
        let scale = longestEdge / longest
        return CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
    }
}
