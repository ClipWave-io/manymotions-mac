import Foundation

/// update_text's effect, delivery, highlight, animationEnabled, and per-word looks.
struct TextAnimationPatch {
    var effect: String?
    var delivery: TextAnimation.Delivery?
    var highlight: TextAnimation.Highlight?
    var enabled: Bool?
    var words: [Int]?
    var opacity: Double?
    var color: TextStyle.RGBA?
    var fontSize: Double?
    var background: TextStyle.RGBA?

    var touchesWholeClip: Bool { words == nil && (effect != nil || delivery != nil || highlight != nil || enabled != nil) }
    var touchesWords: Bool { words != nil }

    static let keys: Set<String> = ["effect", "delivery", "highlight", "animationEnabled", "words", "opacity"]

    static func parse(_ args: [String: Any], path: String) throws -> TextAnimationPatch {
        var patch = TextAnimationPatch()
        if let raw = args["effect"] {
            guard let value = raw as? String, value == "default" || TextAnimation.Effect(rawValue: value) != nil else {
                throw ToolError("\(path).effect: must be one of default, \(TextAnimation.Effect.allCases.map(\.rawValue).joined(separator: ", ")).")
            }
            patch.effect = value
        }
        if let raw = args["delivery"] {
            guard let value = raw as? String, let delivery = TextAnimation.Delivery(rawValue: value) else {
                throw ToolError("\(path).delivery: must be clip, line, or word.")
            }
            patch.delivery = delivery
        }
        if let raw = args["highlight"] {
            guard let value = raw as? String, let highlight = TextAnimation.Highlight(rawValue: value) else {
                throw ToolError("\(path).highlight: must be none, color, block, or karaoke.")
            }
            patch.highlight = highlight
        }
        if let raw = args["animationEnabled"] {
            guard isJSONBoolean(raw), let value = raw as? Bool else { throw ToolError("\(path).animationEnabled: expected a boolean.") }
            patch.enabled = value
        }
        if let raw = args["words"] {
            guard let values = raw as? [Any], !values.isEmpty else { throw ToolError("\(path).words: a non-empty array of word indices.") }
            patch.words = try values.map {
                guard let index = exactJSONInt($0), index >= 0 else { throw ToolError("\(path).words: indices are integers >= 0.") }
                return index
            }
        }
        if let raw = args["opacity"] {
            guard let value = (raw as? NSNumber)?.doubleValue, !isJSONBoolean(raw), value.isFinite, (0...1).contains(value) else {
                throw ToolError("\(path).opacity: a number from 0 to 1.")
            }
            patch.opacity = value
        }
        if patch.words == nil {
            guard patch.opacity == nil else { throw ToolError("\(path).opacity requires words; set a whole clip's opacity with set_clip_properties.") }
            guard patch.effect != "default" else { throw ToolError("\(path).effect 'default' requires words.") }
        } else {
            guard patch.delivery == nil, patch.highlight == nil, patch.enabled == nil else {
                throw ToolError("\(path): delivery, highlight, and animationEnabled belong to the whole clip; omit words.")
            }
            guard patch.effect != "none", patch.effect != "typewriter" else {
                throw ToolError("\(path).effect: none and typewriter apply to the whole clip, not to single words.")
            }
        }
        return patch
    }

    /// Reads the parts of a style patch a single word can carry; anything else is refused.
    mutating func takeWordStyle(_ style: [String: Any]?, path: String) throws {
        guard let style else { return }
        let allowed: Set<String> = ["color", "fontSize", "background"]
        let refused = Set(style.keys).subtracting(allowed)
        guard refused.isEmpty else {
            throw ToolError("\(path).style: with words, only color, fontSize, and background.color apply per word (got \(refused.sorted().joined(separator: ", "))).")
        }
        color = try parseColorHex(style["color"] as? String, path: "\(path).style.color")
        if let raw = style["fontSize"] {
            guard let value = (raw as? NSNumber)?.doubleValue, value.isFinite, value > 0 else {
                throw ToolError("\(path).style.fontSize: expected a positive number.")
            }
            fontSize = value
        }
        if let background = style["background"] as? [String: Any] {
            try validateUnknownKeys(background, allowed: ["color", "opacity"], path: "\(path).style.background")
            var color = try parseColorHex(background["color"] as? String, path: "\(path).style.background.color")
                ?? TextStyle.RGBA(r: 0, g: 0, b: 0, a: 0.8)
            if let opacity = (background["opacity"] as? NSNumber)?.doubleValue { color.a = min(1, max(0, opacity)) }
            self.background = color
        }
    }

    /// Applies the patch to one clip's animation; throws when a word index is missing or a size leaves 0.25×–4×.
    func apply(to animation: TextAnimation?, content: String, clipFontSize: Double, clipId: String) throws -> TextAnimation? {
        var result = animation ?? TextAnimation()
        if touchesWholeClip {
            if let enabled {
                result.isEnabled = enabled
                if enabled, !(animation?.isActive ?? false), effect == nil, delivery == nil, highlight == nil {
                    result.composition = .init(effect: .fade, delivery: .clip, highlight: .none)
                }
            }
            if effect != nil || delivery != nil || highlight != nil {
                var composition = result.effectiveComposition ?? .init(effect: .fade, delivery: .clip, highlight: .none)
                if let effect, let parsed = TextAnimation.Effect(rawValue: effect) {
                    composition.effect = parsed
                    result.wordOverrides = result.wordOverrides.map { var o = $0; o.effect = nil; return o }.filter { !$0.isEmpty }
                }
                if let delivery { composition.delivery = delivery }
                if let highlight { composition.highlight = highlight }
                result.composition = composition
                result.preset = .none
                result.isEnabled = true
            }
        }
        if let words {
            let count = content.split(whereSeparator: \.isWhitespace).count
            if let missing = words.first(where: { $0 >= count }) {
                throw ToolError("Clip \(clipId) has \(count) words; index \(missing) doesn't exist. Use clipIds to target individual captions.")
            }
            var scale: Double?
            if let fontSize {
                let ratio = fontSize / max(clipFontSize, 1)
                guard (0.25...4).contains(ratio) else {
                    throw ToolError("style.fontSize must stay within 0.25×–4× of the clip's size (\(clipFontSize)) for clip \(clipId).")
                }
                scale = ratio
            }
            for index in Set(words) {
                var override = result.wordOverride(at: index) ?? TextAnimation.WordOverride(index: index)
                if let effect { override.effect = effect == "default" ? nil : TextAnimation.Effect(rawValue: effect) }
                if let opacity { override.opacity = opacity == 1 ? nil : opacity }
                if let color { override.color = color }
                if let scale { override.scale = abs(scale - 1) < 1e-9 ? nil : scale }
                if let background { override.background = background }
                result.wordOverrides.removeAll { $0.index == index }
                if !override.isEmpty { result.wordOverrides.append(override) }
            }
            result.wordOverrides.sort { $0.index < $1.index }
        }
        return result == TextAnimation() ? nil : result
    }
}
