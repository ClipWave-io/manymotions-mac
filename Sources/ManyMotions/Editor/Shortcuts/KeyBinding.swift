import AppKit

/// A key plus modifiers. Letters and symbols are stored unshifted and lowercased; other keys by name.
struct KeyBinding: Codable, Hashable, Sendable {
    struct Modifiers: OptionSet, Codable, Hashable, Sendable {
        let rawValue: UInt8
        static let control = Modifiers(rawValue: 1 << 0)
        static let option = Modifiers(rawValue: 1 << 1)
        static let shift = Modifiers(rawValue: 1 << 2)
        static let command = Modifiers(rawValue: 1 << 3)

        init(rawValue: UInt8) { self.rawValue = rawValue }

        init(_ flags: NSEvent.ModifierFlags) {
            var value: Modifiers = []
            if flags.contains(.control) { value.insert(.control) }
            if flags.contains(.option) { value.insert(.option) }
            if flags.contains(.shift) { value.insert(.shift) }
            if flags.contains(.command) { value.insert(.command) }
            self = value
        }

        var eventFlags: NSEvent.ModifierFlags {
            var flags: NSEvent.ModifierFlags = []
            if contains(.control) { flags.insert(.control) }
            if contains(.option) { flags.insert(.option) }
            if contains(.shift) { flags.insert(.shift) }
            if contains(.command) { flags.insert(.command) }
            return flags
        }
    }

    let key: String
    let modifiers: Modifiers

    init(_ key: String, _ modifiers: Modifiers = []) {
        self.key = key.count == 1 ? key.lowercased() : key
        self.modifiers = modifiers
    }

    /// Named keys, by virtual key code. Everything else maps through the keyboard layout.
    private static let namedKeys: [UInt16: String] = [
        49: "space", 123: "left", 124: "right", 125: "down", 126: "up",
        51: "delete", 117: "forwardDelete", 115: "home", 119: "end",
        116: "pageUp", 121: "pageDown",
    ]

    /// Keys the editor owns for focus, dismissal, and panel navigation.
    private static let reservedKeyCodes: Set<UInt16> = [36, 48, 53, 50, 76]

    init?(event: NSEvent) {
        guard event.type == .keyDown, !Self.reservedKeyCodes.contains(event.keyCode) else { return nil }
        let modifiers = Modifiers(event.modifierFlags.intersection(.deviceIndependentFlagsMask))
        if let named = Self.namedKeys[event.keyCode] {
            self.init(named, modifiers)
            return
        }
        guard let characters = event.characters(byApplyingModifiers: []), characters.count == 1,
              let scalar = characters.unicodeScalars.first,
              !CharacterSet.controlCharacters.contains(scalar),
              !CharacterSet.whitespacesAndNewlines.contains(scalar) else { return nil }
        self.init(characters, modifiers)
    }

    var displayString: String {
        var text = ""
        if modifiers.contains(.control) { text += "⌃" }
        if modifiers.contains(.option) { text += "⌥" }
        if modifiers.contains(.shift) { text += "⇧" }
        if modifiers.contains(.command) { text += "⌘" }
        return text + keyGlyph
    }

    private var keyGlyph: String {
        switch key {
        case "space": "Space"
        case "left": "←"
        case "right": "→"
        case "up": "↑"
        case "down": "↓"
        case "delete": "⌫"
        case "forwardDelete": "⌦"
        case "home": "↖"
        case "end": "↘"
        case "pageUp": "⇞"
        case "pageDown": "⇟"
        default: key.uppercased()
        }
    }

    /// Menu key equivalent; menus can't show Space, so it returns nil there.
    var menuKeyEquivalent: (key: String, modifiers: NSEvent.ModifierFlags)? {
        let functionKey: Int?
        switch key {
        case "space": return nil
        case "left": functionKey = NSLeftArrowFunctionKey
        case "right": functionKey = NSRightArrowFunctionKey
        case "up": functionKey = NSUpArrowFunctionKey
        case "down": functionKey = NSDownArrowFunctionKey
        case "home": functionKey = NSHomeFunctionKey
        case "end": functionKey = NSEndFunctionKey
        case "pageUp": functionKey = NSPageUpFunctionKey
        case "pageDown": functionKey = NSPageDownFunctionKey
        case "forwardDelete": functionKey = NSDeleteFunctionKey
        case "delete": functionKey = 0x8
        default: functionKey = nil
        }
        guard let functionKey, let scalar = UnicodeScalar(functionKey) else { return (key, modifiers.eventFlags) }
        return (String(Character(scalar)), modifiers.eventFlags)
    }
}
