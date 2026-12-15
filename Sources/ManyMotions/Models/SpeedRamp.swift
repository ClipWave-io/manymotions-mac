import Foundation

/// Speed curve across a clip: points at normalized clip positions; each segment eases from one point's
/// outgoing speed to the next point's incoming speed. The curve stretches with the clip; `Clip.speed`
/// always equals its average speed.
struct SpeedRamp: Codable, Sendable, Equatable, Hashable {
    enum Curve: String, Codable, Sendable, CaseIterable {
        case linear, smooth
        case easeIn = "ease_in"
        case easeOut = "ease_out"

        /// Shape of a segment's speed change, 0…1 over 0…1.
        func value(_ u: Double) -> Double {
            switch self {
            case .linear: u
            case .smooth: u * u * (3 - 2 * u)
            case .easeIn: u * u
            case .easeOut: u * (2 - u)
            }
        }

        /// ∫₀ᵘ value.
        func area(_ u: Double) -> Double {
            switch self {
            case .linear: u * u / 2
            case .smooth: u * u * u - u * u * u * u / 2
            case .easeIn: u * u * u / 3
            case .easeOut: u * u - u * u * u / 3
            }
        }
    }

    struct Point: Codable, Sendable, Equatable, Hashable {
        var position: Double
        /// Speed leaving this point; also its incoming speed unless `speedBefore` splits it.
        var speed: Double
        /// Incoming speed for an abrupt change at this point.
        var speedBefore: Double?
        /// Interpolation to the next point; nil is linear.
        var curve: Curve?

        init(position: Double, speed: Double, speedBefore: Double? = nil, curve: Curve? = nil) {
            self.position = position
            self.speed = speed
            self.speedBefore = speedBefore
            self.curve = curve
        }

        var incomingSpeed: Double { speedBefore ?? speed }
    }

    static let speedRange = 0.1...10.0
    static let maximumPoints = 64

    private(set) var points: [Point]

    enum ValidationError: Error, Equatable, CustomStringConvertible {
        case tooFewPoints
        case tooManyPoints
        case positionOutOfRange(Double)
        case speedOutOfRange(Double)
        case duplicatePosition(Double)

        var description: String {
            switch self {
            case .tooFewPoints: "A speed ramp needs at least 2 points"
            case .tooManyPoints: "A speed ramp allows at most \(SpeedRamp.maximumPoints) points"
            case .positionOutOfRange(let p): "Point position \(p) must be between 0 and 1"
            case .speedOutOfRange(let s):
                "Point speed \(s) must be between \(SpeedRamp.speedRange.lowerBound) and \(SpeedRamp.speedRange.upperBound)"
            case .duplicatePosition(let p): "Two points share position \(p)"
            }
        }
    }

    /// Sorts points and pins the curve's ends to positions 0 and 1 by extending the end speeds.
    init(validating input: [Point]) throws(ValidationError) {
        guard input.count >= 2 else { throw .tooFewPoints }
        guard input.count <= Self.maximumPoints else { throw .tooManyPoints }
        for point in input {
            guard point.position.isFinite, (0...1).contains(point.position) else {
                throw .positionOutOfRange(point.position)
            }
            for speed in [point.speed, point.speedBefore].compactMap(\.self) {
                guard speed.isFinite, Self.speedRange.contains(speed) else {
                    throw .speedOutOfRange(speed)
                }
            }
        }
        var sorted = input.sorted { $0.position < $1.position }
        for (a, b) in zip(sorted, sorted.dropFirst()) where a.position == b.position {
            throw .duplicatePosition(a.position)
        }
        if let first = sorted.first, first.position > 0 {
            sorted.insert(Point(position: 0, speed: first.incomingSpeed), at: 0)
        }
        if let last = sorted.last, last.position < 1 {
            sorted.append(Point(position: 1, speed: last.speed))
        }
        sorted[0].speedBefore = nil
        sorted[sorted.count - 1].curve = nil
        if sorted[sorted.count - 1].speedBefore != nil {
            sorted[sorted.count - 1].speed = sorted[sorted.count - 1].incomingSpeed
            sorted[sorted.count - 1].speedBefore = nil
        }
        for index in sorted.indices where sorted[index].speedBefore == sorted[index].speed {
            sorted[index].speedBefore = nil
        }
        guard sorted.count <= Self.maximumPoints else { throw .tooManyPoints }
        points = sorted
    }

    private init(trusted points: [Point]) {
        self.points = points
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(validating: c.decode([Point].self, forKey: .points))
    }

    private enum CodingKeys: String, CodingKey { case points }

    static func uniform(_ speed: Double) throws(ValidationError) -> SpeedRamp {
        try SpeedRamp(validating: [Point(position: 0, speed: speed), Point(position: 1, speed: speed)])
    }

    var isUniform: Bool {
        guard let first = points.first?.speed else { return true }
        return points.allSatisfy { abs($0.speed - first) < 1e-9 && abs($0.incomingSpeed - first) < 1e-9 }
    }

    private var allSpeeds: [Double] { points.flatMap { [$0.speed, $0.incomingSpeed] } }
    var minimumSpeed: Double { allSpeeds.min() ?? 1 }
    var maximumSpeed: Double { allSpeeds.max() ?? 1 }

    /// Mean speed over the clip; the clip's source span is `duration × averageSpeed`.
    var averageSpeed: Double { integral(to: 1) }

    func speed(at position: Double) -> Double {
        let x = min(1, max(0, position))
        guard let index = points.firstIndex(where: { $0.position >= x }) else { return points.last?.speed ?? 1 }
        guard index > 0 else { return points[0].speed }
        let a = points[index - 1], b = points[index]
        let span = b.position - a.position
        guard span > 0 else { return b.incomingSpeed }
        let shape = (a.curve ?? .linear).value((x - a.position) / span)
        return a.speed + (b.incomingSpeed - a.speed) * shape
    }

    /// ∫₀ˣ speed — source progress, in clip durations, at normalized timeline position `x`.
    func integral(to position: Double) -> Double {
        let x = min(1, max(0, position))
        var total = 0.0
        for (a, b) in zip(points, points.dropFirst()) {
            guard x > a.position else { break }
            let end = min(x, b.position)
            let span = b.position - a.position
            guard span > 0 else { continue }
            let u = (end - a.position) / span
            total += span * (a.speed * u + (b.incomingSpeed - a.speed) * (a.curve ?? .linear).area(u))
        }
        return total
    }

    /// Inverse of `integral(to:)`; the curve is strictly increasing because every speed is positive.
    func position(forIntegral target: Double) -> Double {
        guard target > 0 else { return 0 }
        let total = averageSpeed
        guard target < total else { return 1 }
        var low = 0.0
        var high = 1.0
        for _ in 0..<52 {
            let mid = (low + high) / 2
            if integral(to: mid) < target { low = mid } else { high = mid }
        }
        return (low + high) / 2
    }

    func scaled(by factor: Double) -> SpeedRamp {
        guard factor.isFinite, factor > 0 else { return self }
        func clamp(_ speed: Double) -> Double {
            min(Self.speedRange.upperBound, max(Self.speedRange.lowerBound, speed * factor))
        }
        return SpeedRamp(trusted: points.map {
            Point(position: $0.position, speed: clamp($0.speed), speedBefore: $0.speedBefore.map(clamp), curve: $0.curve)
        })
    }

    /// The part of the curve between two normalized positions, renormalized to 0…1.
    func segment(from start: Double, to end: Double) -> SpeedRamp {
        let lower = min(1, max(0, start))
        let upper = min(1, max(lower, end))
        let span = upper - lower
        guard span > 0 else {
            let s = speed(at: lower)
            return SpeedRamp(trusted: [Point(position: 0, speed: s), Point(position: 1, speed: s)])
        }
        // A cut through an eased segment can't keep its curve shape, so that part is sampled linearly.
        let samplesPerPartialCurve = 6
        var result: [Point] = []
        var incoming = speed(at: lower)
        for (a, b) in zip(points, points.dropFirst()) {
            let from = max(a.position, lower)
            let to = min(b.position, upper)
            guard to > from else { continue }
            let length = b.position - a.position
            func value(_ x: Double) -> Double {
                a.speed + (b.incomingSpeed - a.speed) * (a.curve ?? .linear).value((x - a.position) / length)
            }
            let whole = from == a.position && to == b.position
            let curve = a.curve ?? .linear
            let cuts = whole || curve == .linear ? [from] : (0..<samplesPerPartialCurve).map {
                from + (to - from) * Double($0) / Double(samplesPerPartialCurve)
            }
            for x in cuts {
                let outgoing = x == a.position ? a.speed : value(x)
                let arriving = x == a.position ? incoming : outgoing
                result.append(Point(
                    position: (x - lower) / span,
                    speed: outgoing,
                    speedBefore: abs(arriving - outgoing) > 1e-9 ? arriving : nil,
                    curve: whole ? a.curve : nil
                ))
            }
            incoming = to == b.position ? b.incomingSpeed : value(to)
        }
        result[0].speedBefore = nil
        result.append(Point(position: 1, speed: incoming))
        return SpeedRamp(trusted: result)
    }
}

enum SpeedRampPreset: String, CaseIterable, Sendable {
    case rampIn = "ramp_in"
    case rampOut = "ramp_out"
    case bulletTime = "bullet_time"
    case montage
    case hero
    case speedUp = "speed_up"
    case slowDown = "slow_down"

    var label: String {
        switch self {
        case .rampIn: L10n.key("Ramp In")
        case .rampOut: L10n.key("Ramp Out")
        case .bulletTime: L10n.key("Bullet Time")
        case .montage: L10n.key("Montage")
        case .hero: L10n.key("Hero")
        case .speedUp: L10n.key("Speed Up")
        case .slowDown: L10n.key("Slow Down")
        }
    }

    var ramp: SpeedRamp {
        let pairs: [(Double, Double)] = switch self {
        case .rampIn: [(0, 3), (0.4, 1), (1, 1)]
        case .rampOut: [(0, 1), (0.6, 1), (1, 3)]
        case .bulletTime: [(0, 2), (0.3, 0.2), (0.7, 0.2), (1, 2)]
        case .montage: [(0, 1), (0.2, 3), (0.4, 0.5), (0.6, 0.5), (0.8, 3), (1, 1)]
        case .hero: [(0, 1.5), (0.4, 1.5), (0.5, 0.25), (0.6, 1.5), (1, 1.5)]
        case .speedUp: [(0, 0.5), (1, 2)]
        case .slowDown: [(0, 2), (1, 0.5)]
        }
        // Preset tables are static and valid by construction.
        return try! SpeedRamp(validating: pairs.map { SpeedRamp.Point(position: $0.0, speed: $0.1) })
    }
}

// MARK: - Clip retiming through the speed curve

extension Clip {
    /// Speed at a clip-relative timeline offset, from the ramp when present.
    func speed(atTimelineOffset offset: Double) -> Double {
        guard let speedRamp, durationFrames > 0 else { return speed }
        return speedRamp.speed(at: offset / Double(durationFrames))
    }

    /// Source frames consumed from the clip's head to a clip-relative timeline offset.
    func sourceOffset(atTimelineOffset offset: Double) -> Double {
        guard let speedRamp, durationFrames > 0 else { return offset * speed }
        let duration = Double(durationFrames)
        return duration * speedRamp.integral(to: offset / duration)
    }

    /// Clip-relative timeline offset that shows the given source offset (past the trim head).
    func timelineOffset(atSourceOffset sourceOffset: Double) -> Double {
        guard let speedRamp, durationFrames > 0 else { return sourceOffset / max(speed, 0.0001) }
        let duration = Double(durationFrames)
        return duration * speedRamp.position(forIntegral: sourceOffset / duration)
    }

    /// Composition pieces: each maps a timeline span to a source span at roughly constant speed.
    func retimeSegments(maxFramesPerSegment: Int = 3) -> [RetimeSegment] {
        guard durationFrames > 0 else { return [] }
        guard let speedRamp else {
            return [RetimeSegment(timelineStart: 0, timelineEnd: durationFrames,
                                  sourceStart: 0, sourceEnd: Double(durationFrames) * speed)]
        }
        let duration = Double(durationFrames)
        var cuts = Set<Int>([0, durationFrames])
        let step = max(1, maxFramesPerSegment)
        for (a, b) in zip(speedRamp.points, speedRamp.points.dropFirst()) {
            let start = Int((a.position * duration).rounded())
            let end = Int((b.position * duration).rounded())
            cuts.insert(min(durationFrames, max(0, start)))
            guard abs(a.speed - b.incomingSpeed) > 1e-9 else { continue }
            var frame = start + step
            while frame < end {
                cuts.insert(frame)
                frame += step
            }
        }
        let ordered = cuts.sorted()
        return zip(ordered, ordered.dropFirst()).map { start, end in
            RetimeSegment(
                timelineStart: start,
                timelineEnd: end,
                sourceStart: sourceOffset(atTimelineOffset: Double(start)),
                sourceEnd: sourceOffset(atTimelineOffset: Double(end))
            )
        }
    }

    /// Applies or removes a ramp while keeping the same source span; the clip's length follows the new average speed.
    mutating func applySpeedRamp(_ ramp: SpeedRamp?) {
        guard supportsRetiming else { return }
        guard let ramp, !ramp.isUniform else {
            if let ramp { setDurationKeepingSourceSpan(forSpeed: ramp.points[0].speed) }
            speedRamp = nil
            return
        }
        let consumed = sourceOffset(atTimelineOffset: Double(durationFrames))
        let newSpeed = ramp.averageSpeed
        let oldDuration = durationFrames
        let newDuration = max(1, Int((consumed / newSpeed).rounded()))
        speed = newSpeed
        speedRamp = ramp
        durationFrames = newDuration
        rescaleWordTimings(from: oldDuration)
        if oldDuration > 0 { rescaleKeyframes(by: Double(newDuration) / Double(oldDuration)) }
        clampKeyframesToDuration()
        clampFadesToDuration()
    }

    /// Sets the average speed; an existing ramp is scaled so its shape is kept.
    mutating func setAverageSpeed(_ newSpeed: Double) {
        guard newSpeed.isFinite, newSpeed > 0 else { return }
        if let speedRamp, speed > 0 {
            let scaled = speedRamp.scaled(by: newSpeed / speed)
            self.speedRamp = scaled
            speed = scaled.averageSpeed
        } else {
            speed = newSpeed
        }
    }

    private mutating func setDurationKeepingSourceSpan(forSpeed newSpeed: Double) {
        let consumed = sourceOffset(atTimelineOffset: Double(durationFrames))
        let oldDuration = durationFrames
        let newDuration = max(1, Int((consumed / newSpeed).rounded()))
        speed = newSpeed
        durationFrames = newDuration
        rescaleWordTimings(from: oldDuration)
        if oldDuration > 0 { rescaleKeyframes(by: Double(newDuration) / Double(oldDuration)) }
        clampKeyframesToDuration()
        clampFadesToDuration()
    }

    /// Source trims for keeping only `[start, end)` clip-relative timeline offsets of a ramped clip.
    func rampSegmentTrims(keeping range: Range<Int>) -> (trimStart: Int, trimEnd: Int, ramp: SpeedRamp)? {
        guard let speedRamp, durationFrames > 0,
              range.lowerBound >= 0, range.upperBound <= durationFrames, !range.isEmpty else { return nil }
        let total = sourceDurationFrames
        let duration = Double(durationFrames)
        let headSource = Int(sourceOffset(atTimelineOffset: Double(range.lowerBound)).rounded())
        let ramp = speedRamp.segment(from: Double(range.lowerBound) / duration, to: Double(range.upperBound) / duration)
        let trimStart = trimStartFrame + headSource
        let consumed = Int((Double(range.count) * ramp.averageSpeed).rounded())
        return (trimStart, max(0, total - trimStart - consumed), ramp)
    }
}

struct RetimeSegment: Equatable, Sendable {
    let timelineStart: Int
    let timelineEnd: Int
    let sourceStart: Double
    let sourceEnd: Double
}
