import Foundation

/// Keyframed clip motion: every preset writes ordinary keyframes so it stays editable afterwards.
enum ClipMotionPreset: String, CaseIterable, Sendable {
    case kenBurns = "ken_burns"
    case punchZoom = "punch_zoom"
    case shake
    case parallaxFloat = "parallax_float"
    case glideIn = "glide_in"
    case glideOut = "glide_out"

    var displayName: String {
        switch self {
        case .kenBurns: L10n.key("Ken Burns")
        case .punchZoom: L10n.key("Punch Zoom")
        case .shake: L10n.key("Shake")
        case .parallaxFloat: L10n.key("Parallax Float")
        case .glideIn: L10n.key("Glide In")
        case .glideOut: L10n.key("Glide Out")
        }
    }

    /// Preset length in frames when the caller doesn't choose one; nil spans the whole clip.
    func defaultDurationFrames(fps: Int) -> Int? {
        let fps = Double(max(1, fps))
        switch self {
        case .kenBurns, .parallaxFloat: return nil
        case .punchZoom: return Int((fps * 0.2).rounded())
        case .shake: return Int((fps * 0.6).rounded())
        case .glideIn, .glideOut: return Int((fps * 0.5).rounded())
        }
    }
}

enum ClipTransitionPreset: String, CaseIterable, Sendable {
    case whipPan = "whip_pan"
    case zoom
    case blur
    case spin

    var displayName: String {
        switch self {
        case .whipPan: L10n.key("Whip Pan")
        case .zoom: L10n.key("Zoom")
        case .blur: L10n.key("Blur")
        case .spin: L10n.key("Spin")
        }
    }

    static func defaultDurationFrames(fps: Int) -> Int { max(4, Int((Double(max(1, fps)) * 0.4).rounded())) }
}

enum MotionDirection: String, CaseIterable, Sendable {
    case left, right, up, down

    /// Unit vector in canvas space (y down).
    var vector: (x: Double, y: Double) {
        switch self {
        case .left: (-1, 0)
        case .right: (1, 0)
        case .up: (0, -1)
        case .down: (0, 1)
        }
    }

    /// CIMotionBlur angle in degrees for streaks along this direction.
    var blurAngle: Double { self == .left || self == .right ? 0 : 90 }
}

/// One motion keyframe relative to the clip's existing animation at that frame.
struct MotionKey: Equatable, Sendable {
    var frame: Int
    var dx: Double = 0
    var dy: Double = 0
    var scale: Double = 1
    var rotation: Double = 0
    var interpolation: Interpolation = .smooth
}

struct MotionPlan: Equatable, Sendable {
    var keys: [MotionKey] = []
    /// Directional blur radius keys (frame, radius in 1080p pixels) and streak angle.
    var motionBlur: (keys: [(frame: Int, radius: Double, interpolation: Interpolation)], angle: Double)?
    var gaussianBlur: [(frame: Int, radius: Double, interpolation: Interpolation)] = []
    var fadeIn: Int?
    var fadeOut: Int?

    static func == (lhs: MotionPlan, rhs: MotionPlan) -> Bool {
        lhs.keys == rhs.keys && lhs.fadeIn == rhs.fadeIn && lhs.fadeOut == rhs.fadeOut
            && lhs.motionBlur?.angle == rhs.motionBlur?.angle
            && lhs.motionBlur?.keys.map(\.frame) == rhs.motionBlur?.keys.map(\.frame)
            && lhs.motionBlur?.keys.map(\.radius) == rhs.motionBlur?.keys.map(\.radius)
            && lhs.gaussianBlur.map(\.frame) == rhs.gaussianBlur.map(\.frame)
            && lhs.gaussianBlur.map(\.radius) == rhs.gaussianBlur.map(\.radius)
    }
}

enum MotionPresetPlanner {
    static let intensityRange = 0.25...2.0

    /// Keys for a clip motion preset on a clip of `duration` frames.
    static func plan(
        _ preset: ClipMotionPreset,
        duration: Int,
        length requested: Int?,
        intensity: Double,
        direction: MotionDirection?,
        canvasAspect: Double,
        fps: Int
    ) -> MotionPlan {
        let last = max(1, duration - 1)
        let length = min(last, max(2, requested ?? preset.defaultDurationFrames(fps: fps) ?? last))
        let k = min(intensityRange.upperBound, max(intensityRange.lowerBound, intensity))
        var plan = MotionPlan()
        switch preset {
        case .kenBurns:
            let zoom = 1 + 0.14 * k
            let drift = 0.035 * k
            let d = (direction ?? .right).vector
            plan.keys = [
                MotionKey(frame: 0, dx: -d.x * drift / 2, dy: -d.y * drift / 2, scale: 1.02, interpolation: .linear),
                MotionKey(frame: last, dx: d.x * drift / 2, dy: d.y * drift / 2, scale: zoom),
            ]
        case .punchZoom:
            let zoom = 1 + 0.2 * k
            plan.keys = [
                MotionKey(frame: 0, scale: 1, interpolation: .overshoot),
                MotionKey(frame: length, scale: zoom),
            ]
            plan.motionBlur = ([(0, 0, .linear), (max(1, length / 2), 14 * k, .linear), (length, 0, .linear)], 0)
        case .shake:
            // Damped, deterministic jitter: same input always yields the same keys.
            let steps = max(3, length / 2)
            var keys: [MotionKey] = [MotionKey(frame: 0, scale: 1 + 0.04 * k, interpolation: .linear)]
            for i in 1...steps {
                let frame = min(length, i * length / steps)
                let decay = pow(1 - Double(i) / Double(steps + 1), 1.6)
                let sx = jitter(i, 1), sy = jitter(i, 2), sr = jitter(i, 3)
                let amp = 0.022 * k * decay
                keys.append(MotionKey(
                    frame: frame,
                    dx: i == steps ? 0 : sx * amp,
                    dy: i == steps ? 0 : sy * amp * canvasAspect,
                    scale: i == steps ? 1 : 1 + 0.04 * k * decay,
                    rotation: i == steps ? 0 : sr * 2.2 * k * decay,
                    interpolation: .linear
                ))
            }
            plan.keys = keys
            plan.motionBlur = ([(0, 10 * k, .linear), (length, 0, .linear)], 0)
        case .parallaxFloat:
            let segments = max(2, last / 45)
            let amp = 0.018 * k
            plan.keys = (0...segments).map { i in
                let t = Double(i) / Double(segments)
                let phase = t * .pi * 2 * Double(segments) / 4
                return MotionKey(
                    frame: Int((Double(last) * t).rounded()),
                    dx: sin(phase) * amp,
                    dy: cos(phase * 0.7) * amp * 0.6,
                    scale: 1.06 + 0.02 * k * t,
                    rotation: sin(phase * 0.5) * 0.6 * k
                )
            }
        case .glideIn, .glideOut:
            let d = (direction ?? (preset == .glideIn ? .up : .down)).vector
            let travel = 0.18 * k
            let off = MotionKey(frame: 0, dx: -d.x * travel, dy: -d.y * travel, scale: 0.96)
            if preset == .glideIn {
                var start = off
                start.interpolation = .easeOut
                plan.keys = [start, MotionKey(frame: length)]
                plan.motionBlur = ([(0, 40 * k, .easeOut), (length, 0, .linear)], (direction ?? .up).blurAngle)
                plan.fadeIn = max(1, length * 2 / 3)
            } else {
                let begin = max(0, duration - 1 - length)
                var exit = MotionKey(frame: last, dx: d.x * travel, dy: d.y * travel, scale: 0.96)
                exit.interpolation = .linear
                plan.keys = [MotionKey(frame: begin, interpolation: .easeIn), exit]
                plan.motionBlur = ([(begin, 0, .easeIn), (last, 40 * k, .linear)], (direction ?? .down).blurAngle)
                plan.fadeOut = max(1, length * 2 / 3)
            }
        }
        return plan
    }

    /// Outgoing and incoming halves of a cut transition. `half` frames on each side of the cut.
    static func transitionPlans(
        _ preset: ClipTransitionPreset,
        outgoingDuration: Int,
        incomingDuration: Int,
        half requested: Int,
        intensity: Double,
        direction: MotionDirection
    ) -> (outgoing: MotionPlan, incoming: MotionPlan) {
        let k = min(intensityRange.upperBound, max(intensityRange.lowerBound, intensity))
        let outHalf = max(2, min(requested, outgoingDuration / 2))
        let inHalf = max(2, min(requested, incomingDuration / 2))
        let outEnd = max(1, outgoingDuration - 1)
        let outStart = max(0, outEnd - outHalf)
        var outgoing = MotionPlan(), incoming = MotionPlan()
        switch preset {
        case .whipPan:
            let d = direction.vector
            let travel = 0.08 * k
            let zoom = 1 + 0.2 * k
            outgoing.keys = [
                MotionKey(frame: outStart, interpolation: .easeIn),
                MotionKey(frame: outEnd, dx: d.x * travel, dy: d.y * travel, scale: zoom),
            ]
            incoming.keys = [
                MotionKey(frame: 0, dx: -d.x * travel, dy: -d.y * travel, scale: zoom, interpolation: .easeOut),
                MotionKey(frame: inHalf),
            ]
            outgoing.motionBlur = ([(outStart, 0, .easeIn), (outEnd, 90 * k, .linear)], direction.blurAngle)
            incoming.motionBlur = ([(0, 90 * k, .easeOut), (inHalf, 0, .linear)], direction.blurAngle)
        case .zoom:
            let zoom = 1 + 0.55 * k
            outgoing.keys = [MotionKey(frame: outStart, interpolation: .easeIn), MotionKey(frame: outEnd, scale: zoom)]
            incoming.keys = [MotionKey(frame: 0, scale: zoom, interpolation: .easeOut), MotionKey(frame: inHalf)]
            outgoing.gaussianBlur = [(outStart, 0, .easeIn), (outEnd, 18 * k, .linear)]
            incoming.gaussianBlur = [(0, 18 * k, .easeOut), (inHalf, 0, .linear)]
        case .blur:
            outgoing.keys = [MotionKey(frame: outStart, interpolation: .smooth), MotionKey(frame: outEnd, scale: 1.04)]
            incoming.keys = [MotionKey(frame: 0, scale: 1.04, interpolation: .smooth), MotionKey(frame: inHalf)]
            outgoing.gaussianBlur = [(outStart, 0, .smooth), (outEnd, 40 * k, .linear)]
            incoming.gaussianBlur = [(0, 40 * k, .smooth), (inHalf, 0, .linear)]
        case .spin:
            let sign: Double = direction == .left || direction == .up ? -1 : 1
            let degrees = 90 * k * sign
            outgoing.keys = [
                MotionKey(frame: outStart, interpolation: .easeIn),
                MotionKey(frame: outEnd, scale: 1.9, rotation: degrees),
            ]
            incoming.keys = [
                MotionKey(frame: 0, scale: 1.9, rotation: -degrees, interpolation: .easeOut),
                MotionKey(frame: inHalf),
            ]
            outgoing.gaussianBlur = [(outStart, 0, .easeIn), (outEnd, 14 * k, .linear)]
            incoming.gaussianBlur = [(0, 14 * k, .easeOut), (inHalf, 0, .linear)]
        }
        return (outgoing, incoming)
    }

    /// Deterministic pseudo-random value in -1…1.
    private static func jitter(_ i: Int, _ salt: Int) -> Double {
        let x = sin(Double(i * 12_9898 + salt * 78_233)) * 43_758.5453
        return (x - x.rounded(.down)) * 2 - 1
    }
}

extension Clip {
    var supportsMotionPresets: Bool {
        supportsKeyframes(for: .position) && supportsKeyframes(for: .scale)
    }

    /// Applies a plan on top of existing animation: keys inside the plan's window replace old keys there.
    mutating func applyMotionPlan(_ plan: MotionPlan) {
        if !plan.keys.isEmpty { applyTransformKeys(plan.keys) }
        if let blur = plan.motionBlur { applyMotionBlurKeys(blur.keys, angle: blur.angle) }
        if !plan.gaussianBlur.isEmpty {
            var track = blurKeyframeTrack ?? KeyframeTrack<Double>()
            overlay(&track, plan.gaussianBlur.map { ($0.frame, $0.radius, $0.interpolation) })
            setBlurKeyframeTrack(track)
        }
        if let fadeIn = plan.fadeIn {
            setFade(.left, frames: fadeIn)
            setFadeInterpolation(.left, .smooth)
        }
        if let fadeOut = plan.fadeOut {
            setFade(.right, frames: fadeOut)
            setFadeInterpolation(.right, .smooth)
        }
    }

    private mutating func applyTransformKeys(_ keys: [MotionKey]) {
        let keys = keys
            .map { k -> MotionKey in var k = k; k.frame = min(max(0, k.frame), max(0, durationFrames - 1)); return k }
            .sorted { $0.frame < $1.frame }
        guard let first = keys.first, let last = keys.last else { return }
        let base = self
        // Pin the centered-scale behavior before a position track starts owning the top-left.
        if positionTrack == nil, let scale = scaleTrack, scale.isActive {
            var pinned = KeyframeTrack<AnimPair>()
            for kf in scale.keyframes {
                let tl = base.topLeftAt(frame: startFrame + kf.frame)
                pinned.upsert(Keyframe(frame: kf.frame, value: AnimPair(a: tl.x, b: tl.y), interpolationOut: kf.interpolationOut))
            }
            positionTrack = pinned
        }
        var position = positionTrack ?? KeyframeTrack<AnimPair>()
        var size = scaleTrack ?? KeyframeTrack<AnimPair>()
        var rotation = rotationTrack ?? KeyframeTrack<Double>()
        let window = first.frame...last.frame
        position.keyframes.removeAll { window.contains($0.frame) }
        size.keyframes.removeAll { window.contains($0.frame) }
        rotation.keyframes.removeAll { window.contains($0.frame) }
        let touchesRotation = keys.contains { $0.rotation != 0 }
        for key in keys {
            let t = base.transformAt(frame: startFrame + key.frame)
            let w = t.width * key.scale, h = t.height * key.scale
            let cx = t.centerX + key.dx, cy = t.centerY + key.dy
            position.upsert(Keyframe(frame: key.frame, value: AnimPair(a: cx - w / 2, b: cy - h / 2), interpolationOut: key.interpolation))
            size.upsert(Keyframe(frame: key.frame, value: AnimPair(a: w, b: h), interpolationOut: key.interpolation))
            if touchesRotation {
                rotation.upsert(Keyframe(frame: key.frame, value: t.rotation + key.rotation, interpolationOut: key.interpolation))
            }
        }
        positionTrack = position
        scaleTrack = size
        if touchesRotation { rotationTrack = rotation }
    }

    private mutating func applyMotionBlurKeys(_ keys: [(frame: Int, radius: Double, interpolation: Interpolation)], angle: Double) {
        let type = "blur.motion"
        var stack = effects ?? []
        let index: Int
        if let existing = stack.firstIndex(where: { $0.type == type }) {
            index = existing
        } else {
            index = EffectRegistry.insertIndex(stack, for: type)
            stack.insert(Effect.make(type, ["radius": 0, "angle": angle]), at: index)
        }
        var radius = stack[index].params["radius"] ?? EffectParam(value: 0)
        var track = radius.track ?? KeyframeTrack<Double>()
        overlay(&track, keys.map { ($0.frame, $0.radius, $0.interpolation) })
        radius.track = track
        stack[index].params["radius"] = radius
        stack[index].params["angle"] = EffectParam(value: angle)
        effects = stack
    }

    private func overlay(_ track: inout KeyframeTrack<Double>, _ keys: [(Int, Double, Interpolation)]) {
        let clamped = keys.map { (min(max(0, $0.0), max(0, durationFrames - 1)), $0.1, $0.2) }
        guard let lo = clamped.map(\.0).min(), let hi = clamped.map(\.0).max() else { return }
        track.keyframes.removeAll { (lo...hi).contains($0.frame) }
        for (frame, value, interp) in clamped {
            track.upsert(Keyframe(frame: frame, value: value, interpolationOut: interp))
        }
    }
}
