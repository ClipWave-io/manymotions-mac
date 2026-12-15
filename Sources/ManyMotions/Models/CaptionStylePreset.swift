import Foundation

/// Caption looks that pair typography with a per-word animation. Size and position stay untouched.
enum CaptionStylePreset: String, CaseIterable, Sendable {
    case hormozi, minimal, karaoke, boxed

    var displayName: String {
        switch self {
        case .hormozi: L10n.key("Bold Punch")
        case .minimal: L10n.key("Minimal")
        case .karaoke: L10n.key("Karaoke")
        case .boxed: L10n.key("Boxed")
        }
    }

    func apply(to style: inout TextStyle, animation: inout TextAnimation?) {
        typealias RGBA = TextStyle.RGBA
        let white = RGBA(r: 1, g: 1, b: 1, a: 1)
        style.background.enabled = false
        style.curve = 0
        style.isItalic = false
        style.isUnderlined = false
        switch self {
        case .hormozi:
            style.fontName = "Poppins-Bold"
            style.isBold = true
            style.fontCase = .uppercase
            style.color = white
            style.tracking = 0
            style.border = .init(enabled: true, color: RGBA(r: 0, g: 0, b: 0, a: 1), width: 10)
            style.shadow = .init(enabled: true, color: RGBA(r: 0, g: 0, b: 0, a: 0.55), offsetX: 0, offsetY: 6, blur: 10)
            animation = TextAnimation(preset: .wordPunch, perWordFrames: 5, highlight: RGBA(r: 1, g: 0.86, b: 0.1, a: 1))
        case .minimal:
            style.fontName = "HelveticaNeue-Medium"
            style.isBold = false
            style.fontCase = .mixed
            style.color = white
            style.tracking = 0
            style.border.enabled = false
            style.shadow = .init(enabled: true, color: RGBA(r: 0, g: 0, b: 0, a: 0.45), offsetX: 0, offsetY: 2, blur: 8)
            animation = TextAnimation(preset: .wordReveal, perWordFrames: 6, highlight: nil)
        case .karaoke:
            style.fontName = "Poppins-Bold"
            style.isBold = true
            style.fontCase = .mixed
            style.color = RGBA(r: 1, g: 1, b: 1, a: 0.92)
            style.tracking = 0
            style.border = .init(enabled: true, color: RGBA(r: 0, g: 0, b: 0, a: 1), width: 7)
            style.shadow.enabled = false
            animation = TextAnimation(preset: .karaoke, perWordFrames: 6, highlight: RGBA(r: 0.2, g: 0.9, b: 1, a: 1))
        case .boxed:
            style.fontName = "Poppins-Bold"
            style.isBold = true
            style.fontCase = .mixed
            style.color = white
            style.tracking = 0
            style.border.enabled = false
            style.shadow = .init(enabled: true, color: RGBA(r: 0, g: 0, b: 0, a: 0.4), offsetX: 0, offsetY: 3, blur: 8)
            animation = TextAnimation(preset: .highlightBlock, perWordFrames: 4, highlight: RGBA(r: 0.98, g: 0.23, b: 0.36, a: 1))
        }
    }
}
