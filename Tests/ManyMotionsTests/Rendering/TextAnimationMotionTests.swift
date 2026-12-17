import Foundation
import Testing
@testable import ManyMotions

/// Motion analysis of every text animation preset, from the evaluated state track (30 fps, the default
/// speed): no one-frame pops, no starts from a tiny scale, overshoot at most 12 %, no speed jumps while
/// the text is visible, entrances that land within ~1 s, nothing that keeps flickering after it lands,
/// and title words that build in a beat instead of being spread over the whole clip.
@Suite("Text animation — motion analysis")
struct TextAnimationMotionTests {
    struct Sample { var opacity: Double; var scale: Double; var x: Double; var y: Double; var other: Double }

    static func clipTrack(_ preset: TextAnimation.Preset, frames: Int = 90) -> [Sample] {
        let anim = TextAnimation(preset: preset, perWordFrames: 6)
        return (0..<frames).map { f in
            let s = TextAnimator.clipEntry(anim, rel: f)
            return Sample(opacity: Double(s.opacity), scale: Double(s.scale), x: Double(s.dx), y: Double(s.dy),
                          other: Double(s.blur) * 40 + Double(s.flip) / 90 + Double(1 - s.reveal) + Double(s.glitch))
        }
    }

    static func unitTrack(_ preset: TextAnimation.Preset, frames: Int = 90) -> [[Sample]] {
        let anim = TextAnimation(preset: preset, perWordFrames: 6)
        let base = TextStyle.RGBA(r: 1, g: 1, b: 1, a: 1)
        switch preset.renderMode {
        case .perLetter:
            let timings = TextAnimator.letterTimings(count: 8, anim: anim)
            return timings.enumerated().map { i, t in
                (0..<frames).map { f in
                    let s = TextAnimator.letterState(anim, letter: t, index: i, rel: f, base: base)
                    return Sample(opacity: Double(s.opacity), scale: Double(s.scale), x: Double(s.dx), y: Double(s.dy), other: Double(s.rotation) / 45)
                }
            }
        case .perLine:
            return (0..<3).map { i in
                (0..<frames).map { f in
                    let s = TextAnimator.lineState(anim, line: TextAnimator.lineTiming(index: i, anim: anim), rel: f, base: base)
                    return Sample(opacity: Double(s.opacity), scale: Double(s.scale), x: Double(s.dx), y: Double(s.dy), other: Double(s.blur))
                }
            }
        default:
            // A title with no transcript: how the renderer times its words.
            let tokens = TextFrameRenderer.words(in: "MAKE EVERY SECOND COUNT")
            let timings = TextFrameRenderer.titleTokenTimings(tokens, anim: anim, duration: frames)
            return timings.enumerated().map { i, t in
                (0..<frames).map { f in
                    let s = TextAnimator.wordState(anim, word: t, nextWord: timings.indices.contains(i + 1) ? timings[i + 1] : nil, rel: f, base: base)
                    return Sample(opacity: Double(s.opacity), scale: Double(s.scale), x: Double(s.dx), y: Double(s.dy), other: Double(s.blur))
                }
            }
        }
    }

    /// Problems in one evaluated track.
    static func problems(_ track: [Sample], name: String, loops: Bool = false) -> [String] {
        var out: [String] = []
        for f in 1..<track.count {
            let d = abs(track[f].opacity - track[f - 1].opacity)
            if d > 0.45 { out.append("\(name): opacity jumps \(Int(d * 100))% at frame \(f)"); break }
        }
        // Overshoot = passing the target in the direction of travel (a punch-in that starts large and shrinks is not one).
        if let first = track.first(where: { $0.opacity > 0.01 })?.scale {
            let over = first <= 1 ? (track.map(\.scale).max() ?? 1) - 1 : 1 - (track.map(\.scale).min() ?? 1)
            if over > 0.12 { out.append("\(name): scale overshoots \(Int(over * 100))%") }
            if first > 1.3 { out.append("\(name): starts at \(Int(first * 100))% scale (punch-ins stay under 130%)") }
        }
        if track.contains(where: { $0.opacity > 0.5 && $0.scale < 0.75 }) { out.append("\(name): visible at under 75% scale (starts too small)") }
        // Speed jumps while visible, on position and scale.
        for key in [\Sample.x, \Sample.y, \Sample.scale] {
            let v = (1..<track.count).map { track[$0][keyPath: key] - track[$0 - 1][keyPath: key] }
            let vmax = v.map(abs).max() ?? 0
            guard vmax > 0.004 else { continue }
            for f in 1..<v.count where track[f].opacity > 0.6 {
                let jump = abs(v[f] - v[f - 1])
                if jump > vmax * 0.75, abs(v[f]) > 0.0005 || abs(v[f - 1]) > 0.0005 {
                    out.append("\(name): speed jumps at frame \(f) (\(String(format: "%.4f", v[f - 1])) → \(String(format: "%.4f", v[f])))")
                    break
                }
            }
        }
        // Lands within 1 s of its first visible frame and stays still afterwards.
        if !loops, let start = track.firstIndex(where: { $0.opacity > 0.01 }) {
            // Settled = fully visible and no longer changing (a held emphasis such as Word Punch's active scale is a rest state).
            let end = track[track.count - 1]
            let settled = { (s: Sample) in abs(s.opacity - 1) < 0.01 && abs(s.scale - end.scale) < 0.005 && abs(s.scale - 1) < 0.08
                && abs(s.x) < 0.001 && abs(s.y) < 0.002 && abs(s.other) < 0.01 }
            if let land = track.indices.first(where: { $0 >= start && track[$0...].allSatisfy(settled) }) {
                if land - start > 32 { out.append("\(name): takes \(String(format: "%.2f", Double(land - start) / 30)) s to land") }
                if land - start < 4 { out.append("\(name): lands in \(land - start) frames (a pop, not an animation)") }
            } else {
                out.append("\(name): never settles (keeps moving or flickering)")
            }
        }
        return out
    }

    static let entrancePresets = TextAnimation.Preset.allCases.filter {
        $0.renderMode == .entrance && $0 != .none
    }

    @Test(arguments: entrancePresets)
    func clipEntrances(_ preset: TextAnimation.Preset) {
        let p = Self.problems(Self.clipTrack(preset), name: preset.rawValue)
        #expect(p.isEmpty, "\(p.joined(separator: "\n"))")
    }

    @Test(arguments: [TextAnimation.Preset.lineFade, .lineRise, .lineBlur, .splitLetters, .wave, .wordReveal, .wordSlide, .wordPop, .wordPunch])
    func unitEntrances(_ preset: TextAnimation.Preset) {
        let tracks = Self.unitTrack(preset)
        var p: [String] = []
        for (i, t) in tracks.enumerated() { p += Self.problems(t, name: "\(preset.rawValue)[\(i)]") }
        // The whole build (first to last unit landing) reads as one gesture: under ~1.3 s.
        let starts = tracks.compactMap { $0.firstIndex { $0.opacity > 0.01 } }
        if let first = starts.min(), let last = starts.max(), last - first > 30 {
            p.append("\(preset.rawValue): units start over \(String(format: "%.1f", Double(last - first) / 30)) s; stagger 30–120 ms per unit")
        }
        #expect(p.isEmpty, "\(p.joined(separator: "\n"))")
    }

    @Test func glitchDoesNotKeepFlashing() {
        let track = Self.clipTrack(.glitch, frames: 150)
        let after = track.dropFirst(30)
        #expect(after.allSatisfy { $0.other < 0.01 && $0.opacity > 0.99 }, "glitch must land and stay still (WCAG 2.3.1: no repeated flashes)")
    }
}
