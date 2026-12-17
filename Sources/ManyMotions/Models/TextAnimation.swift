import Foundation

struct WordTiming: Codable, Sendable, Equatable, Hashable {
    var text: String
    var startFrame: Int
    var endFrame: Int
}

struct TextAnimation: Codable, Sendable, Equatable {
    var preset: Preset = .none
    var perWordFrames: Int = 6
    var highlight: TextStyle.RGBA?
    /// Effect, delivery, and highlight authored separately; overrides `preset` when set.
    var composition: Composition?
    /// The Inspector's Animation switch: off keeps the settings but stops animating.
    var isEnabled: Bool = true
    /// Per-word looks by 0-based word index; only fields that differ from the clip are stored.
    var wordOverrides: [WordOverride] = []

    /// How each unit arrives.
    enum Effect: String, Codable, CaseIterable, Sendable {
        case none, fade, rise, pop, punchIn, blurIn, fromLeft, fromRight, typewriter

        /// The whole-clip preset with the same motion, which the line and word paths reuse.
        var entrancePreset: Preset {
            switch self {
            case .none: .none
            case .fade: .fadeIn
            case .rise: .slideUp
            case .pop: .popIn
            case .punchIn: .punchIn
            case .blurIn: .blurIn
            case .fromLeft, .fromRight: .slideIn
            case .typewriter: .typewriter
            }
        }
    }

    /// Which unit arrives as one piece.
    enum Delivery: String, Codable, CaseIterable, Sendable { case clip, line, word }

    /// How the word being spoken stands out.
    enum Highlight: String, Codable, CaseIterable, Sendable { case none, color, block, karaoke }

    struct Composition: Codable, Sendable, Equatable, Hashable {
        var effect: Effect
        var delivery: Delivery
        var highlight: Highlight

        /// The decomposed form of a preset, or nil for presets with their own motion (bounce, glitch, …).
        init?(preset: Preset) {
            switch preset {
            case .none: self.init(effect: .none, delivery: .clip, highlight: .none)
            case .fadeIn: self.init(effect: .fade, delivery: .clip, highlight: .none)
            case .popIn: self.init(effect: .pop, delivery: .clip, highlight: .none)
            case .slideUp: self.init(effect: .rise, delivery: .clip, highlight: .none)
            case .punchIn: self.init(effect: .punchIn, delivery: .clip, highlight: .none)
            case .blurIn: self.init(effect: .blurIn, delivery: .clip, highlight: .none)
            case .slideIn: self.init(effect: .fromLeft, delivery: .clip, highlight: .none)
            case .typewriter: self.init(effect: .typewriter, delivery: .clip, highlight: .none)
            case .lineFade: self.init(effect: .fade, delivery: .line, highlight: .none)
            case .lineRise: self.init(effect: .rise, delivery: .line, highlight: .none)
            case .lineBlur: self.init(effect: .blurIn, delivery: .line, highlight: .none)
            case .wordReveal: self.init(effect: .fade, delivery: .word, highlight: .none)
            case .wordSlide: self.init(effect: .rise, delivery: .word, highlight: .none)
            case .wordPop: self.init(effect: .pop, delivery: .word, highlight: .none)
            case .wordPunch: self.init(effect: .punchIn, delivery: .word, highlight: .color)
            case .highlightPop: self.init(effect: .none, delivery: .clip, highlight: .color)
            case .highlightBlock: self.init(effect: .none, delivery: .clip, highlight: .block)
            case .karaoke: self.init(effect: .none, delivery: .clip, highlight: .karaoke)
            default: return nil
            }
        }

        init(effect: Effect, delivery: Delivery, highlight: Highlight) {
            self.effect = effect
            self.delivery = delivery
            self.highlight = highlight
        }
    }

    struct WordOverride: Codable, Sendable, Equatable, Hashable {
        var index: Int
        var effect: Effect?
        var opacity: Double?
        var color: TextStyle.RGBA?
        /// Size relative to the clip's font size.
        var scale: Double?
        var background: TextStyle.RGBA?

        var isEmpty: Bool { effect == nil && opacity == nil && color == nil && scale == nil && background == nil }
    }

    /// The composition in effect: authored, or derived from the preset.
    var effectiveComposition: Composition? { composition ?? Composition(preset: preset) }

    func wordOverride(at index: Int) -> WordOverride? {
        wordOverrides.first { $0.index == index }
    }

    /// Which renderer path draws this animation.
    var renderMode: Preset.RenderMode {
        guard isEnabled else { return wordOverrides.isEmpty ? .entrance : .perWord }
        if let composition {
            if composition.effect == .typewriter { return .typewriter }
            if composition.delivery == .word || composition.highlight != .none || !wordOverrides.isEmpty { return .perWord }
            return composition.delivery == .line ? .perLine : .entrance
        }
        let mode = preset.renderMode
        return mode == .entrance && !wordOverrides.isEmpty ? .perWord : mode
    }

    enum Preset: String, Codable, CaseIterable, Sendable {
        case none
        // Whole-clip / per-line.
        case fadeIn, popIn, punchIn, slideUp, slideIn, typewriter
        case bounce, elastic, blurIn, glitch, flip, maskWipe, countUp, strokeDraw
        // Per line.
        case lineFade, lineRise, lineBlur
        // Per letter.
        case splitLetters, wave
        // Per word.
        case wordReveal, wordSlide, wordPop, highlightPop, highlightBlock, wordPunch, karaoke

        enum RenderMode { case entrance, perLine, perWord, perLetter, typewriter, counting, strokeDraw }

        var renderMode: RenderMode {
            switch self {
            case .none, .fadeIn, .popIn, .punchIn, .slideUp, .slideIn, .bounce, .elastic, .blurIn, .glitch, .flip, .maskWipe: .entrance
            case .lineFade, .lineRise, .lineBlur: .perLine
            case .typewriter: .typewriter
            case .countUp: .counting
            case .strokeDraw: .strokeDraw
            case .splitLetters, .wave: .perLetter
            case .wordReveal, .wordSlide, .wordPop, .highlightPop, .highlightBlock, .wordPunch, .karaoke: .perWord
            }
        }

        var isPerWord: Bool { renderMode == .perWord }
        var usesHighlight: Bool { isPerWord }

        /// Entrance length as a multiple of `perWordFrames`.
        var entranceScale: Double {
            // × perWordFrames (6 = 200 ms at 30 fps): 0.4–0.9 s entrances.
            switch self {
            case .elastic: 4.5
            case .bounce: 4
            case .flip: 3.5
            case .maskWipe, .slideIn, .slideUp, .blurIn: 3
            case .popIn, .punchIn: 2.5
            case .glitch, .fadeIn: 2
            default: 1
            }
        }

        var displayName: String {
            switch self {
            case .none: L10n.key("Off")
            case .fadeIn: L10n.key("Fade In")
            case .popIn: L10n.key("Pop In")
            case .punchIn: L10n.key("Punch In")
            case .slideIn: L10n.key("Slide In")
            case .lineFade: L10n.key("Line Fade")
            case .lineRise: L10n.key("Line Rise")
            case .lineBlur: L10n.key("Line Blur")
            case .wordPop: L10n.key("Word Pop")
            case .slideUp: L10n.key("Slide Up")
            case .typewriter: L10n.key("Typewriter")
            case .bounce: L10n.key("Bounce")
            case .elastic: L10n.key("Elastic")
            case .blurIn: L10n.key("Blur In")
            case .glitch: L10n.key("Glitch")
            case .flip: L10n.key("3D Flip")
            case .maskWipe: L10n.key("Wipe Reveal")
            case .countUp: L10n.key("Count Up")
            case .strokeDraw: L10n.key("Stroke Draw")
            case .splitLetters: L10n.key("Split Letters")
            case .wave: L10n.key("Wave")
            case .wordReveal: L10n.key("Word Reveal")
            case .wordSlide: L10n.key("Word Slide")
            case .highlightPop: L10n.key("Highlight")
            case .highlightBlock: L10n.key("Highlight Block")
            case .wordPunch: L10n.key("Word Punch")
            case .karaoke: L10n.key("Karaoke")
            }
        }

        static let agentValues: [String] = ["off"] + allCases.filter { $0 != .none }.map(\.rawValue)

        static let perLine: [Preset] = [
            .fadeIn, .popIn, .punchIn, .slideUp, .slideIn, .typewriter, .lineFade, .lineRise, .lineBlur, .bounce, .elastic, .blurIn, .glitch, .flip, .maskWipe, .countUp, .strokeDraw,
        ]
        static let perLetter: [Preset] = [.splitLetters, .wave]
        static let perWord: [Preset] = [.wordReveal, .wordSlide, .wordPop, .highlightPop, .highlightBlock, .wordPunch, .karaoke]
    }

    var isActive: Bool {
        (isEnabled && (preset != .none || composition.map { $0 != Composition(preset: .none) } == true)) || !wordOverrides.isEmpty
    }

    static let defaultHighlight = TextStyle.RGBA(r: 1, g: 0.85, b: 0, a: 1)

    private enum CodingKeys: String, CodingKey { case preset, perWordFrames, highlight, composition, isEnabled, wordOverrides }

    init(
        preset: Preset = .none,
        perWordFrames: Int = 6,
        highlight: TextStyle.RGBA? = nil,
        composition: Composition? = nil,
        isEnabled: Bool = true,
        wordOverrides: [WordOverride] = []
    ) {
        self.preset = preset
        self.perWordFrames = perWordFrames
        self.highlight = highlight
        self.composition = composition
        self.isEnabled = isEnabled
        self.wordOverrides = wordOverrides
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            preset: (try? c.decode(Preset.self, forKey: .preset)) ?? .none,
            perWordFrames: (try? c.decode(Int.self, forKey: .perWordFrames)) ?? 6,
            highlight: try? c.decode(TextStyle.RGBA.self, forKey: .highlight),
            composition: try c.decodeIfPresent(Composition.self, forKey: .composition),
            isEnabled: try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true,
            wordOverrides: try c.decodeIfPresent([WordOverride].self, forKey: .wordOverrides) ?? []
        )
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(preset, forKey: .preset)
        try c.encode(perWordFrames, forKey: .perWordFrames)
        try c.encodeIfPresent(highlight, forKey: .highlight)
        try c.encodeIfPresent(composition, forKey: .composition)
        if !isEnabled { try c.encode(isEnabled, forKey: .isEnabled) }
        if !wordOverrides.isEmpty { try c.encode(wordOverrides, forKey: .wordOverrides) }
    }
}
