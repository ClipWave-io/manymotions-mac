import Foundation

/// Entrance animation into a multi-clip layout, keyed on the clips' ordinary keyframe tracks.
enum LayoutMotion: String, CaseIterable, Sendable {
    /// Only incoming slots travel in from the edge.
    case slide
    /// Incoming travels in while the kept slots compress from filling the frame.
    case push
    /// Incoming slots fade in where they land.
    case overlay

    enum Edge: String, CaseIterable, Sendable { case left, right, top, bottom }

    /// Slot ids that enter; the rest stay. PIP insets always enter; a non-unique edge keeps left/top.
    static func incomingSlots(_ layout: VideoLayout, edge: Edge) -> Set<String> {
        let slots = layout.slots
        guard slots.count > 1 else { return Set(slots.map(\.id)) }
        if layout.rawValue.hasPrefix("pip_") {
            let top = slots.max { $0.z < $1.z }
            return Set(top.map { [$0.id] } ?? [])
        }
        let tolerance = 0.001
        func touches(_ r: LayoutRect) -> Bool {
            switch edge {
            case .left: r.x <= tolerance
            case .right: r.x + r.w >= 1 - tolerance
            case .top: r.y <= tolerance
            case .bottom: r.y + r.h >= 1 - tolerance
            }
        }
        var incoming = Set(slots.filter { touches($0.rect) }.map(\.id))
        if incoming.count == slots.count {
            // Every slot touches that edge: the left- or top-most slot stays.
            let stay = slots.min { ($0.rect.x + $0.rect.y) < ($1.rect.x + $1.rect.y) }
            if let stay { incoming.remove(stay.id) }
        }
        return incoming
    }

    static func defaultEdge(for layout: VideoLayout) -> Edge {
        let slots = layout.slots
        let stacked = slots.count > 1 && Set(slots.map { $0.rect.x }).count == 1
        return stacked ? .bottom : .right
    }

    /// Start transform for an incoming clip parked just past `edge`.
    static func offCanvas(_ t: Transform, edge: Edge) -> Transform {
        var t = t
        switch edge {
        case .right: t.centerX += 1 - (t.centerX - t.width / 2)
        case .left: t.centerX -= (t.centerX + t.width / 2)
        case .bottom: t.centerY += 1 - (t.centerY - t.height / 2)
        case .top: t.centerY -= (t.centerY + t.height / 2)
        }
        return t
    }
}

extension Clip {
    /// Keys transform and crop from `from` to the clip's current static values over [offset, offset + duration].
    mutating func keyLayoutEntrance(from: (transform: Transform, crop: Crop), offset: Int, duration: Int, fade: Bool) {
        let end = min(durationFrames - 1, offset + duration)
        guard offset >= 0, end > offset else { return }
        if fade {
            opacityTrack = KeyframeTrack(keyframes: [
                Keyframe(frame: offset, value: 0, interpolationOut: .smooth),
                Keyframe(frame: end, value: opacity),
            ])
            return
        }
        let start = from.transform, final = transform
        positionTrack = KeyframeTrack(keyframes: [
            Keyframe(frame: offset, value: AnimPair(a: start.topLeft.x, b: start.topLeft.y), interpolationOut: .easeOut),
            Keyframe(frame: end, value: AnimPair(a: final.topLeft.x, b: final.topLeft.y)),
        ])
        scaleTrack = KeyframeTrack(keyframes: [
            Keyframe(frame: offset, value: AnimPair(a: start.width, b: start.height), interpolationOut: .easeOut),
            Keyframe(frame: end, value: AnimPair(a: final.width, b: final.height)),
        ])
        if from.crop != crop {
            cropTrack = KeyframeTrack(keyframes: [
                Keyframe(frame: offset, value: from.crop, interpolationOut: .easeOut),
                Keyframe(frame: end, value: crop),
            ])
        }
    }
}
