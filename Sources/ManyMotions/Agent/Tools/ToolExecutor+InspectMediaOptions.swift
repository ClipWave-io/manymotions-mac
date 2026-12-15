import AVFoundation
import Foundation
import ImageIO

/// inspect_media's source selection (mediaRef, skill file, asset), zoom region, audio reading, and native media excerpts.
extension ToolExecutor {
    struct InspectMediaOptions {
        let region: InspectRegion?
        let readsAudio: Bool
        let excerpt: String?
        /// Video excerpts replace still frames unless frame options were asked for too.
        let wantsFrames: Bool

        static let excerptLimitSeconds = 120.0

        static func parse(_ args: [String: Any]) throws -> InspectMediaOptions {
            let region = try InspectRegion.parse(args["region"], path: "inspect_media.region")
            var readsAudio = true
            if let raw = args["audio"] {
                guard isJSONBoolean(raw), let value = raw as? Bool else { throw ToolError("inspect_media.audio: expected a boolean.") }
                readsAudio = value
            }
            let excerpt = args.string("media")
            if let excerpt, excerpt != "audio", excerpt != "video" {
                throw ToolError("inspect_media.media: must be audio or video.")
            }
            if region != nil, args.bool("overview") == true {
                throw ToolError("inspect_media: region zooms individual frames; omit overview.")
            }
            let frameOptions = args["maxFrames"] != nil || args["overview"] != nil || region != nil
            return InspectMediaOptions(region: region, readsAudio: readsAudio, excerpt: excerpt,
                                       wantsFrames: excerpt != "video" || frameOptions)
        }
    }

    /// Resolves exactly one of mediaRef, skill, or asset to an inspectable asset.
    func inspectSource(_ args: [String: Any], editor: EditorViewModel) throws -> MediaAsset {
        let given = ["mediaRef", "skill", "asset"].filter { args[$0] != nil }
        guard given.count == 1 else { throw ToolError("inspect_media: pass exactly one of mediaRef, skill, or asset.") }
        if let mediaRef = args.string("mediaRef") { return try asset(mediaRef, editor: editor) }
        if args["asset"] != nil {
            throw ToolError("inspect_media: the shared Assets library isn't available yet. Import the file with import_media and pass its mediaRef.")
        }
        guard let ref = args.string("skill"), ref.hasPrefix("skill:") else {
            throw ToolError("inspect_media.skill: expected a ref like 'skill:<skill-id>/assets/board.jpg'.")
        }
        var relative = String(ref.dropFirst("skill:".count))
        if relative.hasPrefix("local/") { relative.removeFirst("local/".count) }
        let root = SkillStore.directory.standardizedFileURL
        let url = root.appendingPathComponent(relative).standardizedFileURL
        guard url.path.hasPrefix(root.path + "/"), FileManager.default.fileExists(atPath: url.path) else {
            throw ToolError("inspect_media.skill: no file at \(ref).")
        }
        let type: ClipType
        switch url.pathExtension.lowercased() {
        case "jpg", "jpeg", "png", "heic", "webp", "gif", "tif", "tiff": type = .image
        case "mov", "mp4", "m4v": type = .video
        case "m4a", "mp3", "wav", "aif", "aiff", "caf": type = .audio
        default: throw ToolError("inspect_media.skill: \(url.pathExtension) files aren't video, image, or audio.")
        }
        return MediaAsset(id: ref, url: url, type: type, name: url.lastPathComponent, duration: 0)
    }

    /// Loads the duration and audio presence of a file that isn't in the media library.
    static func hydrateTransientAsset(_ asset: MediaAsset) async {
        guard asset.duration <= 0, asset.type != .image else { return }
        let av = AVURLAsset(url: asset.url)
        asset.duration = (try? await av.load(.duration).seconds) ?? 0
        asset.hasAudio = ((try? await av.loadTracks(withMediaType: .audio)) ?? []).isEmpty == false
    }

    /// A compressed excerpt of `[start, end)` as base64 for clients whose model takes native audio or video.
    @concurrent
    static func mediaExcerpt(url: URL, kind: String, start: Double, end: Double) async throws -> ToolResult.Block {
        guard end - start <= InspectMediaOptions.excerptLimitSeconds else {
            throw ToolError("inspect_media.media: narrow the window to \(Int(InspectMediaOptions.excerptLimitSeconds)) seconds or less with startSeconds/endSeconds.")
        }
        let asset = AVURLAsset(url: url)
        let preset = kind == "audio" ? AVAssetExportPresetAppleM4A : AVAssetExportPreset640x480
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
            throw ToolError("inspect_media.media: this file can't be compressed to \(kind).")
        }
        let output = FileManager.default.temporaryDirectory
            .appendingPathComponent("inspect-\(UUID().uuidString).\(kind == "audio" ? "m4a" : "mp4")")
        defer { try? FileManager.default.removeItem(at: output) }
        session.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600),
                                        end: CMTime(seconds: end, preferredTimescale: 600))
        try await session.export(to: output, as: kind == "audio" ? .m4a : .mp4)
        let data = try Data(contentsOf: output)
        return .media(base64: data.base64EncodedString(), mediaType: kind == "audio" ? "audio/mp4" : "video/mp4")
    }

    nonisolated static func soundSegments(url: URL, range: ClosedRange<Double>?) async -> Result<[SoundClassifier.Segment], Error> {
        do { return .success(try await SoundClassifier.segments(for: url, range: range)) } catch { return .failure(error) }
    }

    static func soundMeta(_ result: Result<[SoundClassifier.Segment], Error>) -> [String: Any] {
        do {
            let segments = try result.get()
            return ["sound": segments.map { segment -> [String: Any] in
                var row: [String: Any] = [
                    "start": segment.start, "end": segment.end, "kind": segment.kind.rawValue,
                    "confidence": segment.confidence,
                ]
                if let label = segment.label { row["label"] = label }
                return row
            }]
        } catch {
            return ["soundError": error.localizedDescription]
        }
    }

    /// Full-resolution frame crops for a zoom region.
    nonisolated static func regionFrames(url: URL, region: InspectRegion, times: [Double]) async throws -> [(timestamp: Double, jpeg: Data)] {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        var frames: [(timestamp: Double, jpeg: Data)] = []
        for t in times {
            try Task.checkCancellation()
            guard let image = try? await generator.image(at: CMTime(seconds: t, preferredTimescale: 600)).image,
                  let crop = region.crop(image),
                  let jpeg = ImageEncoder.encodeJPEG(InspectFrameOverlay.apply(crop, region: region), quality: 0.8) else { continue }
            frames.append((t, jpeg))
        }
        return frames
    }

    nonisolated static func regionImage(url: URL, region: InspectRegion) -> Data? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary),
              let crop = region.crop(image) else { return nil }
        return ImageEncoder.encodeJPEG(InspectFrameOverlay.apply(crop, region: region), quality: 0.85)
    }
}
