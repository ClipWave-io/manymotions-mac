import AVFoundation

enum ExportFormat {
    case h264, h265, prores, xml, fcpxml
    /// Transparent background: ProRes 4444 and HEVC with alpha (QuickTime).
    case proresAlpha, hevcAlpha
    /// HEVC Main10, BT.2020 + HLG — preserves 10-bit HDR (via AVAssetWriter).
    case hevcHDR
    /// Audio-only mixdowns.
    case aac, wav

    var fileExtension: String {
        switch self {
        case .h264, .h265: "mp4"
        case .prores, .hevcHDR, .proresAlpha, .hevcAlpha: "mov"
        case .xml: "xml"
        case .fcpxml: "fcpxml"
        case .aac: "m4a"
        case .wav: "wav"
        }
    }

    var utType: AVFileType? {
        switch self {
        case .h264, .h265: .mp4
        case .prores, .hevcHDR, .proresAlpha, .hevcAlpha: .mov
        case .xml, .fcpxml: nil
        case .aac: .m4a
        case .wav: .wav
        }
    }

    var isHDR: Bool { self == .hevcHDR }
    var isAudioOnly: Bool { self == .aac || self == .wav }
}

enum ExportResolution: String, CaseIterable, Identifiable {
    case r720p = "720p"
    case r1080p = "1080p"
    case r1440p = "2K"
    case r4k = "4K"
    case matchTimeline = "Match Timeline"

    var id: String { rawValue }

    var title: String {
        self == .matchTimeline ? L10n.key("Match Timeline") : rawValue
    }

    var shortSidePixels: Int? {
        switch self {
        case .r720p: 720
        case .r1080p: 1080
        case .r1440p: 1440
        case .r4k: 2160
        case .matchTimeline: nil
        }
    }

    func renderSize(for canvas: CGSize) -> CGSize {
        guard let shortSidePixels else { return evenSize(canvas) }
        let canvasShort = min(canvas.width, canvas.height)
        guard canvasShort > 0 else { return canvas }
        let scale = Double(shortSidePixels) / Double(canvasShort)
        return evenSize(CGSize(width: canvas.width * scale, height: canvas.height * scale))
    }

    private func evenSize(_ size: CGSize) -> CGSize {
        let w = (Int(size.width.rounded()) / 2) * 2
        let h = (Int(size.height.rounded()) / 2) * 2
        return CGSize(width: max(2, w), height: max(2, h))
    }
}

enum VideoCodec: String, CaseIterable, Identifiable {
    case h264 = "H.264"
    case h265 = "H.265"
    case prores = "ProRes"
    case proresAlpha = "ProRes 4444 (Alpha)"
    case hevcAlpha = "HEVC with Alpha"
    case hdr = "HEVC 10-bit HDR"

    var id: String { rawValue }

    var containerLabel: String {
        switch self {
        case .h264, .h265: "MPEG-4 (.mp4)"
        case .prores, .hdr, .proresAlpha, .hevcAlpha: "QuickTime (.mov)"
        }
    }

    var exportFormat: ExportFormat {
        switch self {
        case .h264: .h264
        case .h265: .h265
        case .prores: .prores
        case .proresAlpha: .proresAlpha
        case .hevcAlpha: .hevcAlpha
        case .hdr: .hevcHDR
        }
    }

    init?(exportFormat: ExportFormat) {
        switch exportFormat {
        case .h264: self = .h264
        case .h265: self = .h265
        case .prores: self = .prores
        case .proresAlpha: self = .proresAlpha
        case .hevcAlpha: self = .hevcAlpha
        case .hevcHDR: self = .hdr
        case .xml, .fcpxml, .aac, .wav: return nil
        }
    }
}

extension ExportFormat {
    /// Renders over a transparent canvas instead of black.
    var preservesAlpha: Bool { self == .proresAlpha || self == .hevcAlpha }

    var displayName: String {
        switch self {
        case .xml: "XML"
        case .fcpxml: "FCPXML"
        case .aac: "AAC"
        case .wav: "WAV"
        default: VideoCodec(exportFormat: self)?.rawValue ?? "Video"
        }
    }
}
