import CoreGraphics
import Foundation

/// Pure per-frame evaluator for text animation
enum TextAnimator {
    struct ClipState: Equatable {
        var opacity: Float = 1
        var scale: CGFloat = 1
        /// Vertical offset as a fraction of render height (positive = down).
        var dy: CGFloat = 0
        /// Horizontal offset as a fraction of render height (positive = right).
        var dx: CGFloat = 0
        /// Gaussian blur as a fraction of render height.
        var blur: CGFloat = 0
        /// Rotation about the box's horizontal axis, degrees.
        var flip: CGFloat = 0
        /// Left-to-right reveal 0…1; 1 shows everything.
        var reveal: CGFloat = 1
        /// Channel split and slice displacement 0…1, with a per-frame seed.
        var glitch: CGFloat = 0
        var glitchSeed: Int = 0
        static let identity = ClipState()
    }

    struct WordState: Equatable, Hashable {
        var opacity: Float = 1
        var scale: CGFloat = 1
        var dy: CGFloat = 0
        var rotation: CGFloat = 0
        /// Horizontal offset as a fraction of the font size (positive = right).
        var dx: CGFloat = 0
        var color: TextStyle.RGBA
        var bgColor: TextStyle.RGBA?
        /// Karaoke sweep: the leading fraction of the word drawn in `fillColor`.
        var fill: CGFloat = 0
        var fillColor: TextStyle.RGBA?
        /// Gaussian blur as a fraction of the font size.
        var blur: CGFloat = 0
    }

    private static func entrancePreset(_ anim: TextAnimation) -> TextAnimation.Preset {
        anim.composition.map { $0.effect.entrancePreset } ?? anim.preset
    }

    static func entranceFrames(_ anim: TextAnimation) -> Int {
        max(1, Int((Double(max(1, anim.perWordFrames)) * entrancePreset(anim).entranceScale).rounded()))
    }

    /// Whole-clip entrance. Non-entrance presets, and compositions delivered by line or word, return identity.
    static func clipEntry(_ anim: TextAnimation, rel: Int) -> ClipState {
        guard anim.isEnabled else { return .identity }
        guard let composition = anim.composition else { return clipEntry(anim.preset, anim, rel: rel) }
        guard composition.delivery == .clip else { return .identity }
        var state = clipEntry(composition.effect.entrancePreset, anim, rel: rel)
        if composition.effect == .fromRight { state.dx = -state.dx }
        return state
    }

    // Curves and timings follow docs/parity/animation/RESEARCH.md: entrances decelerate (expo / quint out)
    // over 0.4–0.8 s, opacity fades cubic-out and never jumps more than ~25 % in a frame, scale starts at
    // 80–90 % (never from nothing), overshoot only from a damped spring and at most a few percent.
    private static func clipEntry(_ preset: TextAnimation.Preset, _ anim: TextAnimation, rel: Int) -> ClipState {
        let dur = entranceFrames(anim)
        let raw = linear(rel, start: 0, dur: dur)
        guard raw < 1 else { return .identity }
        let e = expoOut(raw)
        switch preset {
        case .fadeIn:
            return ClipState(opacity: Float(cubicOut(raw)))
        case .popIn:
            return ClipState(opacity: Float(cubicOut(min(1, raw * 2))), scale: 0.82 + 0.18 * CGFloat(springOut(raw, damping: 0.62)))
        case .punchIn:
            return ClipState(opacity: Float(cubicOut(min(1, raw * 1.6))), scale: 1 + 0.22 * CGFloat(1 - e))
        case .slideIn:
            return ClipState(opacity: Float(cubicOut(min(1, raw * 2.2))), dx: -0.06 * CGFloat(1 - e))
        case .slideUp:
            return ClipState(opacity: Float(cubicOut(min(1, raw * 2))), dy: 0.045 * CGFloat(1 - e))
        case .bounce:
            // Drops in and lands with one small, damped bounce.
            return ClipState(opacity: Float(cubicOut(min(1, raw * 3))), dy: -0.06 * CGFloat(1 - springOut(raw, damping: 0.45)))
        case .elastic:
            return ClipState(opacity: Float(cubicOut(min(1, raw * 3))), scale: 0.8 + 0.2 * CGFloat(springOut(raw, damping: 0.4)))
        case .blurIn:
            return ClipState(opacity: Float(cubicOut(min(1, raw * 1.6))), scale: 1 + 0.08 * CGFloat(1 - e), blur: 0.02 * CGFloat(1 - quintOut(raw)))
        case .flip:
            return ClipState(opacity: Float(cubicOut(min(1, raw * 2.5))), flip: 70 * CGFloat(1 - springOut(raw, damping: 0.6)))
        case .maskWipe:
            let w = inOutCubic(raw)
            return ClipState(dx: -0.015 * CGFloat(1 - quintOut(raw)), reveal: CGFloat(w))
        case .glitch:
            // A burst on arrival that decays; it does not come back (repeated flashes fail WCAG 2.3.1).
            let amount = (1 - raw) * (1 - raw)
            guard amount > 0.001 else { return .identity }
            return ClipState(opacity: Float(min(1, raw * 3 + 0.4)), glitch: CGFloat(amount), glitchSeed: rel)
        default:
            return .identity
        }
    }

    /// Line `index` enters a beat (200 ms at the default speed) after the line above it.
    static func lineTiming(index: Int, anim: TextAnimation) -> WordTiming {
        let hand = max(1, anim.perWordFrames)
        return WordTiming(text: "", startFrame: index * hand, endFrame: index * hand + hand * 3)
    }

    static func lineState(_ anim: TextAnimation, line: WordTiming, rel: Int, base: TextStyle.RGBA) -> WordState {
        let raw = linear(rel, start: line.startFrame, dur: max(1, line.endFrame - line.startFrame))
        let e = expoOut(raw)
        switch anim.preset {
        case .lineFade: return WordState(opacity: Float(cubicOut(raw)), color: base)
        case .lineRise: return WordState(opacity: Float(cubicOut(min(1, raw * 2))), dy: 0.5 * CGFloat(1 - e), color: base)
        case .lineBlur: return WordState(opacity: Float(cubicOut(min(1, raw * 1.5))), color: base, blur: 0.3 * CGFloat(1 - quintOut(raw)))
        default: return WordState(color: base)
        }
    }

    /// Per-letter timings: a 33 ms stagger (one frame at 30 fps for the default speed), so a word builds in a beat.
    static func letterTimings(count: Int, anim: TextAnimation) -> [WordTiming] {
        let hand = max(1, anim.perWordFrames)
        let stagger = max(1, hand / 4)
        let length = anim.preset == .wave ? hand * 3 : hand * 2
        return (0..<count).map { WordTiming(text: "", startFrame: $0 * stagger, endFrame: $0 * stagger + length) }
    }

    /// Per-letter state; `index` alternates the split direction.
    static func letterState(_ anim: TextAnimation, letter: WordTiming, index: Int, rel: Int, base: TextStyle.RGBA) -> WordState {
        guard rel >= letter.startFrame else { return WordState(opacity: 0, color: base) }
        let raw = linear(rel, start: letter.startFrame, dur: max(1, letter.endFrame - letter.startFrame))
        guard raw < 1 else { return WordState(color: base) }
        let e = expoOut(raw)
        switch anim.preset {
        case .splitLetters:
            return WordState(opacity: Float(cubicOut(min(1, raw * 1.5))), scale: 0.8 + 0.2 * CGFloat(e), dy: 0.6 * CGFloat(1 - e),
                             rotation: CGFloat((index % 2 == 0 ? -1 : 1) * 10 * (1 - e)), color: base)
        case .wave:
            // Each letter springs up past its line and settles: the stagger turns that into a ripple.
            return WordState(opacity: Float(cubicOut(min(1, raw * 3))), dy: 0.45 * CGFloat(1 - springOut(raw, damping: 0.45)), color: base)
        default:
            return WordState(color: base)
        }
    }

    /// Frames between word starts when a title (no transcript) builds word by word: 100 ms at the default speed.
    static func wordStagger(_ anim: TextAnimation) -> Int {
        max(2, Int((Double(max(1, anim.perWordFrames)) * 0.5).rounded()))
    }

    /// Word-by-word entrances that should build as one gesture on a title instead of following speech.
    static func buildsWordsAsTitle(_ anim: TextAnimation) -> Bool {
        if let composition = anim.composition { return composition.delivery == .word && composition.highlight == .none }
        return [.wordReveal, .wordSlide, .wordPop].contains(anim.preset)
    }

    /// Content with every number counted from zero toward its value at `rel`.
    static func countedText(_ content: String, rel: Int, duration: Int) -> String {
        let span = max(1, Int(Double(max(1, duration)) * 0.75))
        let p = Interpolation.easeOut.curve(Double(min(max(0, rel), span)) / Double(span))
        guard p < 1, let regex = try? NSRegularExpression(pattern: #"\d[\d,]*(?:\.\d+)?"#) else { return content }
        let ns = content as NSString
        var out = ""
        var cursor = 0
        for match in regex.matches(in: content, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            let token = ns.substring(with: match.range)
            let grouped = token.contains(",")
            let decimals = token.split(separator: ".", omittingEmptySubsequences: false).dropFirst().first?.count ?? 0
            let value = (Double(token.replacingOccurrences(of: ",", with: "")) ?? 0) * p
            let formatter = NumberFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.numberStyle = .decimal
            formatter.usesGroupingSeparator = grouped
            formatter.groupingSeparator = ","
            formatter.minimumFractionDigits = decimals
            formatter.maximumFractionDigits = decimals
            out += formatter.string(from: NSNumber(value: value)) ?? token
            cursor = match.range.location + match.range.length
        }
        out += ns.substring(from: cursor)
        return out
    }

    /// Stroke-draw progress: outline traces over 60% of the window, fill fades in over the rest.
    static func strokeProgress(rel: Int, duration: Int, anim: TextAnimation) -> (stroke: Double, fill: Double) {
        let span = max(2, min(max(1, duration) * 7 / 10, max(1, anim.perWordFrames) * 8))
        let raw = Double(min(max(0, rel), span)) / Double(span)
        return (min(1, raw / 0.7), smoothstep(max(0, (raw - 0.55) / 0.45)))
    }

    /// Per-word state. `base` is the clip's static text color.
    static func wordState(
        _ anim: TextAnimation,
        word: WordTiming,
        nextWord: WordTiming?,
        rel: Int,
        base: TextStyle.RGBA
    ) -> WordState {
        let highlight = anim.highlight ?? TextAnimation.defaultHighlight
        let hand = max(1, anim.perWordFrames)
        switch anim.preset {
        case .wordReveal:
            let raw = linear(rel, start: word.startFrame, dur: max(2, hand * 3 / 2))
            return WordState(opacity: Float(cubicOut(raw)), color: activeTint(anim, word, rel, base))
        case .wordPop:
            guard rel >= word.startFrame else { return WordState(opacity: 0, color: base) }
            let raw = linear(rel, start: word.startFrame, dur: max(4, hand * 2))
            return WordState(opacity: Float(cubicOut(min(1, raw * 1.5))), scale: CGFloat(0.8 + 0.2 * springOut(raw, damping: 0.55)),
                             color: activeTint(anim, word, rel, base))
        case .wordSlide:
            let raw = linear(rel, start: word.startFrame, dur: max(2, hand * 2))
            return WordState(opacity: Float(cubicOut(min(1, raw * 2))), dy: 0.5 * CGFloat(1 - expoOut(raw)), color: activeTint(anim, word, rel, base))
        case .highlightPop:
            let ramp = min(hand, 4)
            let on = heldHighlightAmount(rel, word: word, nextWord: nextWord, ramp: ramp)
            return WordState(color: lerp(base, highlight, CGFloat(on)))
        case .highlightBlock:
            let ramp = min(hand, 4)
            let on = heldHighlightAmount(rel, word: word, nextWord: nextWord, ramp: ramp)
            var bg = highlight; bg.a *= Double(on)
            return WordState(color: base, bgColor: bg)
        case .wordPunch:
            let ramp = min(hand, 3)
            let on = heldHighlightAmount(rel, word: word, nextWord: nextWord, ramp: ramp)
            guard rel >= word.startFrame else { return WordState(opacity: 0, color: base) }
            let raw = linear(rel, start: word.startFrame, dur: max(4, hand * 2))
            return WordState(opacity: Float(cubicOut(min(1, raw * 1.5))), scale: CGFloat(0.88 + 0.12 * springOut(raw, damping: 0.6) + 0.05 * on),
                             color: lerp(base, highlight, CGFloat(on)))
        case .karaoke:
            let span = max(1, word.endFrame - word.startFrame)
            let fill = rel >= word.endFrame ? 1 : linear(rel, start: word.startFrame, dur: span)
            return WordState(color: base, fill: CGFloat(fill), fillColor: highlight)
        default:
            return WordState(color: base)
        }
    }

    // MARK: - Compositions (effect × delivery × highlight)

    /// One unit (a line or a word) arriving with `effect`, `raw` 0→1 across its entrance.
    static func unitState(_ effect: TextAnimation.Effect, raw: Double, base: TextStyle.RGBA) -> WordState {
        guard raw < 1 else { return WordState(color: base) }
        let e = expoOut(raw)
        switch effect {
        case .none, .typewriter:
            return WordState(color: base)
        case .fade:
            return WordState(opacity: Float(cubicOut(raw)), color: base)
        case .rise:
            return WordState(opacity: Float(cubicOut(min(1, raw * 2))), dy: 0.5 * CGFloat(1 - e), color: base)
        case .pop:
            return WordState(opacity: Float(cubicOut(min(1, raw * 1.5))), scale: CGFloat(0.8 + 0.2 * springOut(raw, damping: 0.55)), color: base)
        case .punchIn:
            return WordState(opacity: Float(cubicOut(min(1, raw * 1.6))), scale: 1 + 0.22 * CGFloat(1 - e), color: base)
        case .blurIn:
            return WordState(opacity: Float(cubicOut(min(1, raw * 1.5))), color: base, blur: 0.3 * CGFloat(1 - quintOut(raw)))
        case .fromLeft, .fromRight:
            let side: CGFloat = effect == .fromLeft ? -1 : 1
            return WordState(opacity: Float(cubicOut(min(1, raw * 2))), dx: side * 1.0 * CGFloat(1 - e), color: base)
        }
    }

    /// Token state for an authored or derived composition, before per-word overrides scale or fade it.
    static func composedState(
        _ anim: TextAnimation,
        composition: TextAnimation.Composition,
        effect: TextAnimation.Effect,
        word: WordTiming,
        nextWord: WordTiming?,
        line: WordTiming?,
        rel: Int,
        base: TextStyle.RGBA
    ) -> WordState {
        let hand = max(1, anim.perWordFrames)
        var state: WordState
        switch composition.delivery {
        case .word:
            let duration = effect == .pop || effect == .punchIn ? max(4, hand * 2) : max(2, hand * 3 / 2)
            state = rel >= word.startFrame
                ? unitState(effect, raw: linear(rel, start: word.startFrame, dur: duration), base: base)
                : WordState(opacity: 0, color: base)
        case .line:
            let line = line ?? word
            state = unitState(effect, raw: linear(rel, start: line.startFrame, dur: max(1, line.endFrame - line.startFrame)), base: base)
        case .clip:
            state = WordState(color: base)
        }
        let highlight = anim.highlight ?? TextAnimation.defaultHighlight
        switch composition.highlight {
        case .none:
            break
        case .color:
            let on = heldHighlightAmount(rel, word: word, nextWord: nextWord, ramp: min(hand, 4))
            state.color = lerp(state.color, highlight, CGFloat(on))
        case .block:
            let on = heldHighlightAmount(rel, word: word, nextWord: nextWord, ramp: min(hand, 4))
            var block = highlight
            block.a *= on
            state.bgColor = block
        case .karaoke:
            let span = max(1, word.endFrame - word.startFrame)
            state.fill = CGFloat(rel >= word.endFrame ? 1 : linear(rel, start: word.startFrame, dur: span))
            state.fillColor = highlight
        }
        return state
    }

    /// Applies one word's stored look on top of its animated state.
    static func applying(_ override: TextAnimation.WordOverride?, to state: WordState) -> WordState {
        guard let override else { return state }
        var state = state
        if let opacity = override.opacity { state.opacity *= Float(opacity) }
        if let scale = override.scale { state.scale *= CGFloat(scale) }
        if let background = override.background, state.bgColor == nil { state.bgColor = background }
        return state
    }

    /// Tints the active word if a highlight is set.
    private static func activeTint(_ anim: TextAnimation, _ word: WordTiming, _ rel: Int, _ base: TextStyle.RGBA) -> TextStyle.RGBA {
        guard let hl = anim.highlight else { return base }
        let on = activeRamp(rel, word: word, ramp: max(1, anim.perWordFrames))
        return lerp(base, hl, CGFloat(on))
    }

    private static func heldHighlightAmount(
        _ rel: Int,
        word: WordTiming,
        nextWord: WordTiming?,
        ramp: Int
    ) -> Double {
        guard rel >= word.startFrame else { return 0 }
        let rampIn: Double
        if let duration = rampDuration(for: word, maximum: ramp) {
            let elapsed = rel.subtractingReportingOverflow(word.startFrame)
            guard !elapsed.overflow else { return 1 }
            rampIn = smoothstep(min(1, Double(elapsed.partialValue) / Double(duration)))
        } else {
            rampIn = 1
        }

        guard let nextWord, rel >= nextWord.startFrame else { return rampIn }
        guard let duration = rampDuration(for: nextWord, maximum: ramp) else { return 0 }
        let elapsed = rel.subtractingReportingOverflow(nextWord.startFrame)
        guard !elapsed.overflow else { return 0 }
        let rampOut = smoothstep(1 - min(1, Double(elapsed.partialValue) / Double(duration)))
        return min(rampIn, rampOut)
    }

    // MARK: - Curves

    /// easeOutExpo, normalised to reach exactly 1.
    static func expoOut(_ x: Double) -> Double {
        x >= 1 ? 1 : x <= 0 ? 0 : (1 - pow(2, -10 * x)) / (1 - pow(2, -10))
    }

    static func quintOut(_ x: Double) -> Double { let u = 1 - min(1, max(0, x)); return 1 - u * u * u * u * u }

    static func cubicOut(_ x: Double) -> Double { let u = 1 - min(1, max(0, x)); return 1 - u * u * u }

    static func inOutCubic(_ x: Double) -> Double {
        let x = min(1, max(0, x))
        return x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2
    }

    /// A damped spring from 0 to 1 that has settled (within 1 %) at x = 1. Damping ratio 0.4–0.7:
    /// overshoot exp(-πζ/√(1-ζ²)) is 25 % at 0.4, 16 % at 0.5, 9 % at 0.6, 5 % at 0.7.
    static func springOut(_ x: Double, damping zeta: Double) -> Double {
        guard x > 0 else { return 0 }
        guard x < 1 else { return 1 }
        let omega = 4.6 / zeta  // natural frequency so the envelope is down to 1 % at x = 1
        let wd = omega * (1 - zeta * zeta).squareRoot()
        return 1 - exp(-zeta * omega * x) * (cos(wd * x) + zeta * omega / wd * sin(wd * x))
    }

    /// Eased 0→1 ramp across `dur` frames starting at `start`.
    private static func progress(_ rel: Int, start: Int, dur: Int) -> Double {
        smoothstep(linear(rel, start: start, dur: dur))
    }

    /// Raw (un-eased) 0→1 ramp across `dur` frames starting at `start`.
    private static func linear(_ rel: Int, start: Int, dur: Int) -> Double {
        guard rel > start else { return 0 }
        guard rel < start + dur else { return 1 }
        return Double(rel - start) / Double(dur)
    }

    /// 0 outside the active span, with the ramp shortened so fast words reach 1.
    private static func activeRamp(_ rel: Int, word: WordTiming, ramp: Int) -> Double {
        guard rel >= word.startFrame, rel < word.endFrame else { return 0 }
        guard let r = rampDuration(for: word, maximum: ramp) else { return 1 }
        let rampIn = smoothstep(min(1, Double(rel - word.startFrame) / Double(r)))
        let rampOut = smoothstep(min(1, Double(word.endFrame - rel) / Double(r)))
        return min(rampIn, rampOut)
    }

    private static func rampDuration(for word: WordTiming, maximum: Int) -> Int? {
        let span = word.endFrame.subtractingReportingOverflow(word.startFrame)
        guard !span.overflow, span.partialValue > 1 else { return nil }
        return min(max(1, maximum), max(1, span.partialValue / 2))
    }

    private static func lerp(_ a: TextStyle.RGBA, _ b: TextStyle.RGBA, _ t: CGFloat) -> TextStyle.RGBA {
        let t = Double(min(1, max(0, t)))
        return TextStyle.RGBA(
            r: a.r + (b.r - a.r) * t,
            g: a.g + (b.g - a.g) * t,
            b: a.b + (b.b - a.b) * t,
            a: a.a + (b.a - a.a) * t
        )
    }
}
