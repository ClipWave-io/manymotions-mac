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

    private static func clipEntry(_ preset: TextAnimation.Preset, _ anim: TextAnimation, rel: Int) -> ClipState {
        let dur = entranceFrames(anim)
        let t = progress(rel, start: 0, dur: dur)
        let raw = linear(rel, start: 0, dur: dur)
        switch preset {
        case .fadeIn:
            return ClipState(opacity: Float(t))
        case .popIn:
            return ClipState(opacity: Float(t), scale: 0.6 + 0.4 * CGFloat(t))
        case .punchIn:
            let e = Interpolation.easeOut.curve(raw)
            return ClipState(opacity: Float(min(1, raw * 3)), scale: 1 + 0.35 * CGFloat(1 - e))
        case .slideIn:
            let e = Interpolation.easeOut.curve(raw)
            return ClipState(opacity: Float(min(1, raw * 2)), dx: -0.06 * CGFloat(1 - e))
        case .slideUp:
            return ClipState(opacity: Float(t), dy: 0.05 * (1 - CGFloat(t)))
        case .bounce:
            let drop = 1 - bounceOut(raw)
            return ClipState(opacity: Float(min(1, raw * 4)), scale: 0.92 + 0.08 * CGFloat(Interpolation.overshoot.curve(raw)),
                             dy: -0.09 * CGFloat(drop))
        case .elastic:
            return ClipState(opacity: Float(min(1, raw * 5)), scale: CGFloat(max(0.01, elasticOut(raw))))
        case .blurIn:
            let e = Interpolation.easeOut.curve(raw)
            return ClipState(opacity: Float(min(1, raw * 1.6)), scale: 1 + 0.12 * CGFloat(1 - e), blur: 0.025 * CGFloat(1 - e))
        case .flip:
            let e = Interpolation.overshoot.curve(raw)
            return ClipState(opacity: Float(min(1, raw * 2.5)), flip: 88 * CGFloat(1 - e))
        case .maskWipe:
            let e = Interpolation.smooth.curve(raw)
            return ClipState(dx: -0.015 * CGFloat(1 - e), reveal: CGFloat(e))
        case .glitch:
            // Strong on entry, then short recurring bursts while the title holds.
            let entry = 1 - raw
            let cycle = rel % 48
            let burst: Double = (cycle >= 36 && cycle < 40) ? 0.55 : 0
            let amount = max(entry * entry, burst)
            guard amount > 0.001 else { return .identity }
            return ClipState(opacity: Float(min(1, raw * 3 + 0.4)), glitch: CGFloat(amount), glitchSeed: rel)
        default:
            return .identity
        }
    }

    /// Line `index` enters a beat after the line above it.
    static func lineTiming(index: Int, anim: TextAnimation) -> WordTiming {
        let hand = max(1, anim.perWordFrames)
        return WordTiming(text: "", startFrame: index * hand * 2, endFrame: index * hand * 2 + hand * 3)
    }

    static func lineState(_ anim: TextAnimation, line: WordTiming, rel: Int, base: TextStyle.RGBA) -> WordState {
        let raw = linear(rel, start: line.startFrame, dur: max(1, line.endFrame - line.startFrame))
        let e = Interpolation.easeOut.curve(raw)
        switch anim.preset {
        case .lineFade: return WordState(opacity: Float(smoothstep(raw)), color: base)
        case .lineRise: return WordState(opacity: Float(min(1, raw * 2)), dy: 0.6 * CGFloat(1 - e), color: base)
        case .lineBlur: return WordState(opacity: Float(min(1, raw * 1.5)), color: base, blur: 0.35 * CGFloat(1 - e))
        default: return WordState(color: base)
        }
    }

    /// Staggered per-letter timings: each letter starts a few frames after the previous one.
    static func letterTimings(count: Int, anim: TextAnimation) -> [WordTiming] {
        let hand = max(1, anim.perWordFrames)
        let stagger = max(1, hand / 3)
        return (0..<count).map { WordTiming(text: "", startFrame: $0 * stagger, endFrame: $0 * stagger + hand * 2) }
    }

    /// Per-letter state; `index` orders letters for the wave phase.
    static func letterState(_ anim: TextAnimation, letter: WordTiming, index: Int, rel: Int, base: TextStyle.RGBA) -> WordState {
        let raw = linear(rel, start: letter.startFrame, dur: max(1, letter.endFrame - letter.startFrame))
        switch anim.preset {
        case .splitLetters:
            let e = Interpolation.overshoot.curve(raw)
            return WordState(opacity: Float(min(1, raw * 3)), scale: 0.3 + 0.7 * CGFloat(e), dy: -0.9 * CGFloat(1 - e),
                             rotation: CGFloat((index % 2 == 0 ? -1 : 1) * 14 * (1 - e)), color: base)
        case .wave:
            let phase = Double(rel) * 0.22 - Double(index) * 0.55
            return WordState(opacity: Float(min(1, raw * 2)), dy: CGFloat(sin(phase) * 0.16), color: base)
        default:
            return WordState(color: base)
        }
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
            let t = progress(rel, start: word.startFrame, dur: hand)
            return WordState(opacity: Float(t), color: activeTint(anim, word, rel, base))
        case .wordPop:
            let pop = rel >= word.startFrame ? Interpolation.overshoot.curve(linear(rel, start: word.startFrame, dur: max(2, hand))) : 0
            return WordState(opacity: Float(min(1, max(0, pop * 1.6))), scale: CGFloat(0.5 + 0.5 * pop),
                             color: activeTint(anim, word, rel, base))
        case .wordSlide:
            let t = progress(rel, start: word.startFrame, dur: hand)
            return WordState(opacity: Float(t), dy: 0.5 * (1 - CGFloat(t)), color: activeTint(anim, word, rel, base))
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
            let pop = rel >= word.startFrame
                ? Interpolation.overshoot.curve(linear(rel, start: word.startFrame, dur: max(2, hand))) : 0
            return WordState(opacity: Float(min(1, max(0, pop * 1.5))), scale: CGFloat(0.88 + 0.12 * pop + 0.06 * on),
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
        let e = Interpolation.easeOut.curve(raw)
        switch effect {
        case .none, .typewriter:
            return WordState(color: base)
        case .fade:
            return WordState(opacity: Float(smoothstep(raw)), color: base)
        case .rise:
            return WordState(opacity: Float(min(1, raw * 2)), dy: 0.6 * CGFloat(1 - e), color: base)
        case .pop:
            let pop = Interpolation.overshoot.curve(raw)
            return WordState(opacity: Float(min(1, max(0, pop * 1.6))), scale: CGFloat(0.5 + 0.5 * pop), color: base)
        case .punchIn:
            return WordState(opacity: Float(min(1, raw * 3)), scale: 1 + 0.45 * CGFloat(1 - e), color: base)
        case .blurIn:
            return WordState(opacity: Float(min(1, raw * 1.5)), color: base, blur: 0.35 * CGFloat(1 - e))
        case .fromLeft, .fromRight:
            let side: CGFloat = effect == .fromLeft ? -1 : 1
            return WordState(opacity: Float(min(1, raw * 2)), dx: side * 1.2 * CGFloat(1 - e), color: base)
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
            let duration = effect == .pop || effect == .punchIn ? max(2, hand) : hand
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

    // MARK: - Helpers

    private static func bounceOut(_ t: Double) -> Double {
        let n = 7.5625, d = 2.75
        if t < 1 / d { return n * t * t }
        if t < 2 / d { let u = t - 1.5 / d; return n * u * u + 0.75 }
        if t < 2.5 / d { let u = t - 2.25 / d; return n * u * u + 0.9375 }
        let u = t - 2.625 / d
        return n * u * u + 0.984375
    }

    private static func elasticOut(_ t: Double) -> Double {
        guard t > 0 else { return 0 }
        guard t < 1 else { return 1 }
        return pow(2, -10 * t) * sin((t * 10 - 0.75) * (2 * .pi / 3)) + 1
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
