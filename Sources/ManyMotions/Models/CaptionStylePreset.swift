import Foundation

/// Caption looks that pair typography with an animation, word count, and placement.
/// The camel-case looks share names with Palmier Pro's caption presets so their skills run here; the designs are ours.
enum CaptionStylePreset: String, CaseIterable, Sendable {
    case regular
    case beirutPop, beirutWordFade, beirutSingleWord
    case monoTypewriterBox
    case darkPillHighlight, darkPillKaraoke, purplePillKaraoke, serifPillKaraoke, lightPillKaraoke
    case serifPop, serifWordFade
    case magentaBlock, purpleBlock, yellowHighlight
    case wideYellowAnton, condensedYellowItalic, condensedRedImpact, tallYellowSerif
    case shrikhandSingleWord, markerBlueOutline
    case hormozi, minimal, karaoke, boxed

    typealias RGBA = TextStyle.RGBA
    typealias Composition = TextAnimation.Composition

    var displayName: String {
        switch self {
        case .regular: L10n.key("Regular")
        case .beirutPop: L10n.key("Grotesk Pop")
        case .beirutWordFade: L10n.key("Grotesk Fade")
        case .beirutSingleWord: L10n.key("Grotesk One Word")
        case .monoTypewriterBox: L10n.key("Mono Typewriter")
        case .darkPillHighlight: L10n.key("Dark Pill")
        case .darkPillKaraoke: L10n.key("Dark Pill Karaoke")
        case .purplePillKaraoke: L10n.key("Purple Pill Karaoke")
        case .serifPillKaraoke: L10n.key("Serif Pill Karaoke")
        case .lightPillKaraoke: L10n.key("Light Pill Karaoke")
        case .serifPop: L10n.key("Serif Pop")
        case .serifWordFade: L10n.key("Serif Fade")
        case .magentaBlock: L10n.key("Magenta Block")
        case .purpleBlock: L10n.key("Purple Block")
        case .yellowHighlight: L10n.key("Yellow Highlight")
        case .wideYellowAnton: L10n.key("Wide Yellow")
        case .condensedYellowItalic: L10n.key("Condensed Italic")
        case .condensedRedImpact: L10n.key("Red Impact")
        case .tallYellowSerif: L10n.key("Tall Serif")
        case .shrikhandSingleWord: L10n.key("Retro One Word")
        case .markerBlueOutline: L10n.key("Marker Outline")
        case .hormozi: L10n.key("Bold Punch")
        case .minimal: L10n.key("Minimal")
        case .karaoke: L10n.key("Karaoke")
        case .boxed: L10n.key("Boxed")
        }
    }

    /// Words per caption the look is designed around.
    var maxWords: Int? {
        switch self {
        case .beirutSingleWord, .shrikhandSingleWord: 1
        case .beirutPop, .wideYellowAnton, .condensedRedImpact, .condensedYellowItalic, .hormozi, .tallYellowSerif: 3
        case .magentaBlock, .purpleBlock, .yellowHighlight, .serifPop, .markerBlueOutline,
             .darkPillHighlight, .darkPillKaraoke, .purplePillKaraoke, .serifPillKaraoke, .lightPillKaraoke: 4
        case .beirutWordFade, .serifWordFade, .monoTypewriterBox: 6
        case .regular, .minimal, .karaoke, .boxed: nil
        }
    }

    var lines: Int {
        switch self {
        case .beirutWordFade, .serifWordFade, .monoTypewriterBox: 2
        default: 1
        }
    }

    /// Vertical center of the caption, 0 top to 1 bottom.
    var centerY: Double? {
        switch self {
        case .beirutSingleWord, .shrikhandSingleWord, .wideYellowAnton, .condensedRedImpact, .tallYellowSerif: 0.62
        case .beirutPop, .magentaBlock, .purpleBlock, .yellowHighlight, .serifPop, .markerBlueOutline,
             .condensedYellowItalic, .hormozi: 0.7
        case .darkPillHighlight, .darkPillKaraoke, .purplePillKaraoke, .serifPillKaraoke, .lightPillKaraoke,
             .beirutWordFade, .serifWordFade, .monoTypewriterBox: 0.76
        case .regular, .minimal, .karaoke, .boxed: nil
        }
    }

    func apply(to style: inout TextStyle, animation: inout TextAnimation?) {
        let white = RGBA(r: 1, g: 1, b: 1, a: 1)
        let black = RGBA(r: 0, g: 0, b: 0, a: 1)
        let yellow = RGBA(r: 1, g: 0.86, b: 0.12, a: 1)
        style.background.enabled = false
        style.curve = 0
        style.isItalic = false
        style.isUnderlined = false
        style.widthScale = 1
        style.heightScale = 1
        style.tracking = 0
        style.lineSpacing = 0
        style.border.enabled = false
        style.shadow.enabled = false
        style.color = white

        func font(_ name: String, size: Double, bold: Bool = false, uppercase: Bool = false) {
            style.fontName = name
            style.fontSize = size
            // The style's bold trait must match a weighted face, or resolving it drops to the regular weight.
            style.isBold = bold || name.hasSuffix("-Bold") || name.hasSuffix("-Black")
            style.fontCase = uppercase ? .uppercase : .mixed
        }
        func outline(_ width: Double, _ color: RGBA = black) {
            style.border = .init(enabled: true, color: color, width: width)
        }
        func shadow(opacity: Double, y: Double, blur: Double) {
            style.shadow = .init(enabled: true, color: RGBA(r: 0, g: 0, b: 0, a: opacity), offsetX: 0, offsetY: y, blur: blur)
        }
        func pill(_ color: RGBA, padX: Double = 30, padY: Double = 16, radius: Double = 34) {
            style.background = .init(enabled: true, color: color, paddingX: padX, paddingY: padY, cornerRadius: radius)
        }
        func animate(_ effect: TextAnimation.Effect, _ delivery: TextAnimation.Delivery, _ highlight: TextAnimation.Highlight,
                     color: RGBA? = nil, frames: Int = 5) {
            animation = TextAnimation(
                perWordFrames: frames,
                highlight: color,
                composition: Composition(effect: effect, delivery: delivery, highlight: highlight)
            )
        }

        switch self {
        case .regular:
            style = TextStyle.caption
            animation = nil
        case .beirutPop:
            font("BasementGrotesque-Black", size: 74, uppercase: true)
            outline(9)
            shadow(opacity: 0.5, y: 5, blur: 9)
            animate(.pop, .word, .color, color: yellow)
        case .beirutWordFade:
            font("BasementGrotesque-Black", size: 54)
            style.lineSpacing = -6
            shadow(opacity: 0.6, y: 3, blur: 12)
            animate(.fade, .word, .none, frames: 6)
        case .beirutSingleWord:
            font("BasementGrotesque-Black", size: 118, uppercase: true)
            style.tracking = -2
            outline(10)
            shadow(opacity: 0.45, y: 7, blur: 12)
            animate(.punchIn, .clip, .none, frames: 4)
        case .monoTypewriterBox:
            font("GeistMono-Bold", size: 42)
            pill(RGBA(r: 0.04, g: 0.04, b: 0.05, a: 0.92), padX: 22, padY: 12, radius: 6)
            style.color = RGBA(r: 0.92, g: 1, b: 0.88, a: 1)
            animate(.typewriter, .clip, .none, frames: 4)
        case .darkPillHighlight:
            font("Poppins-Bold", size: 60, bold: true)
            pill(RGBA(r: 0.06, g: 0.06, b: 0.08, a: 0.82))
            animate(.none, .clip, .color, color: RGBA(r: 0.32, g: 0.94, b: 0.55, a: 1))
        case .darkPillKaraoke:
            font("Poppins-Bold", size: 60, bold: true)
            pill(RGBA(r: 0.06, g: 0.06, b: 0.08, a: 0.82))
            style.color = RGBA(r: 1, g: 1, b: 1, a: 0.55)
            animate(.fade, .clip, .karaoke, color: white)
        case .purplePillKaraoke:
            font("Poppins-Bold", size: 60, bold: true)
            pill(RGBA(r: 0.42, g: 0.24, b: 0.93, a: 0.95))
            style.color = RGBA(r: 0.83, g: 0.78, b: 1, a: 1)
            animate(.fade, .clip, .karaoke, color: white)
        case .serifPillKaraoke:
            font("PlayfairDisplayRoman-Bold", size: 62)
            pill(RGBA(r: 0.98, g: 0.95, b: 0.88, a: 0.96), radius: 34)
            style.color = RGBA(r: 0.45, g: 0.38, b: 0.33, a: 1)
            animate(.fade, .clip, .karaoke, color: RGBA(r: 0.62, g: 0.08, b: 0.12, a: 1))
        case .lightPillKaraoke:
            font("Poppins-Bold", size: 60, bold: true)
            pill(RGBA(r: 1, g: 1, b: 1, a: 0.95))
            style.color = RGBA(r: 0.62, g: 0.64, b: 0.68, a: 1)
            animate(.fade, .clip, .karaoke, color: RGBA(r: 0.1, g: 0.36, b: 1, a: 1))
        case .serifPop:
            font("PlayfairDisplayRoman-Black", size: 76)
            outline(4, RGBA(r: 0.05, g: 0.04, b: 0.03, a: 0.9))
            shadow(opacity: 0.75, y: 5, blur: 14)
            animate(.pop, .word, .none)
        case .serifWordFade:
            font("PlayfairDisplayRoman-Bold", size: 60)
            outline(3, RGBA(r: 0.05, g: 0.04, b: 0.03, a: 0.85))
            shadow(opacity: 0.7, y: 3, blur: 12)
            animate(.fade, .word, .none, frames: 7)
        case .magentaBlock:
            font("Poppins-Bold", size: 62, bold: true, uppercase: true)
            shadow(opacity: 0.45, y: 4, blur: 8)
            animate(.none, .clip, .block, color: RGBA(r: 0.93, g: 0.11, b: 0.55, a: 1), frames: 3)
        case .purpleBlock:
            font("Poppins-Bold", size: 62, bold: true)
            shadow(opacity: 0.45, y: 4, blur: 8)
            animate(.none, .clip, .block, color: RGBA(r: 0.5, g: 0.27, b: 0.98, a: 1), frames: 3)
        case .yellowHighlight:
            font("Poppins-Bold", size: 64, bold: true, uppercase: true)
            outline(8)
            animate(.pop, .clip, .color, color: yellow, frames: 4)
        case .wideYellowAnton:
            font("Anton-Regular", size: 92, uppercase: true)
            style.widthScale = 1.28
            style.color = yellow
            outline(9)
            shadow(opacity: 0.5, y: 6, blur: 10)
            animate(.pop, .word, .none, frames: 4)
        case .condensedYellowItalic:
            font("BebasNeue-Regular", size: 96, uppercase: true)
            style.isItalic = true
            style.widthScale = 0.96
            style.color = yellow
            style.tracking = 1
            shadow(opacity: 0.65, y: 5, blur: 6)
            animate(.fromLeft, .word, .none, frames: 4)
        case .condensedRedImpact:
            font("Impact", size: 86, uppercase: true)
            outline(8)
            animate(.punchIn, .word, .color, color: RGBA(r: 1, g: 0.16, b: 0.16, a: 1), frames: 4)
        case .tallYellowSerif:
            font("PlayfairDisplayRoman-Black", size: 78)
            style.heightScale = 1.32
            style.widthScale = 0.92
            style.color = yellow
            outline(5)
            shadow(opacity: 0.55, y: 4, blur: 10)
            animate(.rise, .line, .none, frames: 5)
        case .shrikhandSingleWord:
            font("Shrikhand-Regular", size: 104)
            style.color = RGBA(r: 1, g: 0.42, b: 0.62, a: 1)
            outline(9, RGBA(r: 0.2, g: 0.04, b: 0.14, a: 1))
            shadow(opacity: 0.4, y: 8, blur: 0)
            animate(.pop, .clip, .none, frames: 4)
        case .markerBlueOutline:
            font("PermanentMarker-Regular", size: 70)
            outline(9, RGBA(r: 0.12, g: 0.42, b: 1, a: 1))
            shadow(opacity: 0.35, y: 4, blur: 6)
            animate(.rise, .word, .none, frames: 5)
        case .hormozi:
            font("Poppins-Bold", size: style.fontSize, bold: true, uppercase: true)
            outline(10)
            shadow(opacity: 0.55, y: 6, blur: 10)
            animation = TextAnimation(preset: .wordPunch, perWordFrames: 5, highlight: yellow)
        case .minimal:
            font("HelveticaNeue-Medium", size: style.fontSize)
            shadow(opacity: 0.45, y: 2, blur: 8)
            animation = TextAnimation(preset: .wordReveal, perWordFrames: 6, highlight: nil)
        case .karaoke:
            font("Poppins-Bold", size: style.fontSize, bold: true)
            style.color = RGBA(r: 1, g: 1, b: 1, a: 0.92)
            outline(7)
            animation = TextAnimation(preset: .karaoke, perWordFrames: 6, highlight: RGBA(r: 0.2, g: 0.9, b: 1, a: 1))
        case .boxed:
            font("Poppins-Bold", size: style.fontSize, bold: true)
            shadow(opacity: 0.4, y: 3, blur: 8)
            animation = TextAnimation(preset: .highlightBlock, perWordFrames: 4, highlight: RGBA(r: 0.98, g: 0.23, b: 0.36, a: 1))
        }
    }
}
