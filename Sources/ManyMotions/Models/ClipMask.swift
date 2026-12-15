import Foundation

/// A mask on a visual clip. Coordinates are normalized to the clip's displayed frame, top-left origin.
struct ClipMask: Codable, Sendable, Equatable, Identifiable {
    enum Kind: String, Codable, Sendable, CaseIterable {
        case subject, ellipse, rectangle, linear
    }

    /// cutout also removes everything outside the mask (background removal); effects only scopes the mask's grade.
    enum Mode: String, Codable, Sendable, CaseIterable {
        case cutout, effects
    }

    static let featherRange = 0.0...0.5
    /// Grow (+) or shrink (−) the edge, in pixels of a 1080-pixel short side.
    static let expansionRange = -50.0...50.0

    var id: String = UUID().uuidString
    var name: String?
    var enabled = true
    var kind: Kind
    var mode: Mode = .cutout
    var expansion: Double = 0
    var inverted = false
    /// Edge softness as a fraction of the frame's shorter side.
    var feather: Double = 0
    var opacity: Double = 1
    /// Effects applied inside the mask (or outside when inverted) in `effects` mode.
    var effects: [Effect] = []
    var shape = MaskShape()
    var shapeTrack: KeyframeTrack<MaskShape>?
    var subject: SubjectMask?

    init(
        id: String = UUID().uuidString,
        name: String? = nil,
        enabled: Bool = true,
        kind: Kind,
        mode: Mode = .cutout,
        expansion: Double = 0,
        inverted: Bool = false,
        feather: Double = 0,
        opacity: Double = 1,
        effects: [Effect] = [],
        shape: MaskShape = MaskShape(),
        shapeTrack: KeyframeTrack<MaskShape>? = nil,
        subject: SubjectMask? = nil
    ) {
        self.id = id
        self.name = name
        self.enabled = enabled
        self.kind = kind
        self.mode = mode
        self.expansion = expansion
        self.inverted = inverted
        self.feather = feather
        self.opacity = opacity
        self.effects = effects
        self.shape = shape
        self.shapeTrack = shapeTrack
        self.subject = subject
    }

    /// Shape at a clip-relative frame offset.
    func shapeAt(offset: Int) -> MaskShape {
        shapeTrack?.sample(at: offset, fallback: shape) ?? shape
    }
}

struct MaskShape: Codable, Sendable, Equatable, Hashable, KeyframeInterpolatable {
    var centerX: Double = 0.5
    var centerY: Double = 0.5
    /// Ellipse/rectangle size; for linear masks `width` is the transition band.
    var width: Double = 0.6
    var height: Double = 0.6
    /// Clockwise degrees. Linear masks keep the side the angle points away from.
    var rotation: Double = 0

    static func keyframeInterpolate(_ a: MaskShape, _ b: MaskShape, t: Double) -> MaskShape {
        MaskShape(
            centerX: a.centerX + (b.centerX - a.centerX) * t,
            centerY: a.centerY + (b.centerY - a.centerY) * t,
            width: a.width + (b.width - a.width) * t,
            height: a.height + (b.height - a.height) * t,
            rotation: a.rotation + (b.rotation - a.rotation) * t
        )
    }

    var isFinite: Bool {
        [centerX, centerY, width, height, rotation].allSatisfy(\.isFinite)
    }
}

/// An on-device subject mask. `version` names the rendered mask in the project package, so the clip
/// stores only the intent: undo and redo swap versions without touching files.
struct SubjectMask: Codable, Sendable, Equatable {
    enum Target: String, Codable, Sendable, CaseIterable {
        /// Every person in frame, or the one under the seed point.
        case person
        /// Any foreground object; the one under the seed point.
        case subject
    }

    enum Direction: String, Codable, Sendable, CaseIterable {
        case forward, backward, both
    }

    /// One tracking request: start from `seedSeconds` and follow the subject toward the range ends.
    struct Pass: Codable, Sendable, Equatable {
        var seedSeconds: Double
        var startSeconds: Double
        var endSeconds: Double
        var direction: Direction
        var points: [MaskPoint]
    }

    var version: String = UUID().uuidString
    /// Version whose frames this one starts from (retrack or refine); nil for a fresh track.
    var parentVersion: String?
    var target: Target
    var pass: Pass?
    var strokes: [MaskStroke] = []
    var mediaRef: String
    /// Set when the mask is segmented by the ManyMotions server from this prompt instead of on this Mac.
    var cloudPrompt: String? = nil

    var fileName: String { Self.fileName(version: version) }
    var framesFileName: String { Self.framesFileName(version: version) }

    static func fileName(version: String) -> String { "mask-\(version).mov" }
    static func framesFileName(version: String) -> String { "mask-\(version).mmask" }
}

struct MaskPoint: Codable, Sendable, Equatable, Hashable {
    var x: Double
    var y: Double
}

/// A brush stroke painted on one source frame; it follows the subject's motion to other frames.
struct MaskStroke: Codable, Sendable, Equatable {
    var sourceSeconds: Double
    var points: [MaskPoint]
    /// Brush radius as a fraction of the frame height.
    var radius: Double
    var erase: Bool
}

extension Clip {
    var hasMasks: Bool { !(masks ?? []).isEmpty }

    var supportsMasks: Bool {
        switch mediaType {
        case .video, .image: true
        default: false
        }
    }

    var subjectMasks: [ClipMask] { (masks ?? []).filter { $0.kind == .subject } }

    /// Source seconds shown at a timeline frame, through trim, speed and ramps.
    func sourceSeconds(atTimelineFrame frame: Int, fps: Int) -> Double {
        let fps = Double(max(1, fps))
        let offset = Double(min(max(0, frame - startFrame), max(0, durationFrames - 1)))
        return (Double(trimStartFrame) + sourceOffset(atTimelineOffset: offset)) / fps
    }

    /// The source span this clip plays, in seconds.
    func sourceRangeSeconds(fps: Int) -> ClosedRange<Double> {
        let fps = Double(max(1, fps))
        let start = Double(trimStartFrame) / fps
        return start...(start + Double(max(1, sourceFramesConsumed)) / fps)
    }
}

extension Clip {
    /// Applies a keyframe-track transform to every animated mask shape.
    mutating func mapMaskShapeTracks(_ transform: (KeyframeTrack<MaskShape>, MaskShape) -> KeyframeTrack<MaskShape>?) {
        guard var masks, masks.contains(where: { $0.shapeTrack != nil }) else { return }
        for index in masks.indices {
            guard let track = masks[index].shapeTrack else { continue }
            masks[index].shapeTrack = transform(track, masks[index].shape)
        }
        self.masks = masks
    }
}

extension Timeline {
    /// Interchange formats can't carry mattes: drop subject cutouts so they don't cover the layers beneath.
    func withoutSubjectCutouts() -> Timeline {
        var copy = self
        for index in copy.tracks.indices {
            copy.tracks[index].clips.removeAll { $0.cutoutOfClipId != nil }
        }
        copy.tracks.removeAll { $0.clips.isEmpty && $0.name == "Subject" }
        return copy
    }
}

extension Clip {
    /// A cutout draws with its source clip's look and motion (transform, keyframes, crop, effects, fades)
    /// so later edits to the source carry over; only its own timing and masks are its own.
    func cutoutRendering(from source: Clip) -> Clip {
        var look = source
        look.id = id
        look.masks = masks
        look.cutoutOfClipId = cutoutOfClipId
        look.linkGroupId = linkGroupId
        look.startFrame = startFrame
        look.durationFrames = durationFrames
        look.trimStartFrame = trimStartFrame
        look.trimEndFrame = trimEndFrame
        look.speed = speed
        look.speedRamp = speedRamp
        return look
    }
}
