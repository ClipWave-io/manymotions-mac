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
            switch self {
            case .bounce, .flip, .maskWipe: 3
            case .elastic: 4
            case .blurIn: 2.5
            case .glitch, .fadeIn: 2
            case .punchIn, .slideIn: 1.5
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

    var isActive: Bool { preset != .none }

    static let defaultHighlight = TextStyle.RGBA(r: 1, g: 0.85, b: 0, a: 1)

    private enum CodingKeys: String, CodingKey { case preset, perWordFrames, highlight }

    init(preset: Preset = .none, perWordFrames: Int = 6, highlight: TextStyle.RGBA? = nil) {
        self.preset = preset
        self.perWordFrames = perWordFrames
        self.highlight = highlight
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            preset: (try? c.decode(Preset.self, forKey: .preset)) ?? .none,
            perWordFrames: (try? c.decode(Int.self, forKey: .perWordFrames)) ?? 6,
            highlight: try? c.decode(TextStyle.RGBA.self, forKey: .highlight)
        )
    }
}
