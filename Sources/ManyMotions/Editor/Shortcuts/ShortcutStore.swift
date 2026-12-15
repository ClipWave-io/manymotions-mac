import Foundation

extension Notification.Name {
    static let editorShortcutsChanged = Notification.Name("ManyMotionsEditorShortcutsChanged")
}

/// The active keymap: a preset plus per-command overrides, persisted in user defaults.
@MainActor
@Observable
final class ShortcutStore {
    static let shared = ShortcutStore(defaults: .standard)

    private(set) var preset: ShortcutPreset
    private(set) var overrides: [EditorCommand: [KeyBinding]]
    @ObservationIgnored private var commandsByBinding: [KeyBinding: EditorCommand] = [:]
    @ObservationIgnored private let defaults: UserDefaults

    private static let presetKey = "shortcuts.preset"
    private static let overridesKey = "shortcuts.overrides"

    init(defaults: UserDefaults) {
        self.defaults = defaults
        preset = defaults.string(forKey: Self.presetKey).flatMap(ShortcutPreset.init(rawValue:)) ?? .manyMotions
        let stored = defaults.data(forKey: Self.overridesKey)
            .flatMap { try? JSONDecoder().decode([String: [KeyBinding]].self, from: $0) } ?? [:]
        overrides = Dictionary(uniqueKeysWithValues: stored.compactMap { key, value in
            EditorCommand(rawValue: key).map { ($0, value) }
        })
        rebuildIndex()
    }

    var isCustomized: Bool { !overrides.isEmpty }

    func bindings(for command: EditorCommand) -> [KeyBinding] {
        overrides[command] ?? preset.bindings[command] ?? []
    }

    func command(for binding: KeyBinding) -> EditorCommand? {
        commandsByBinding[binding]
    }

    func selectPreset(_ preset: ShortcutPreset) {
        self.preset = preset
        overrides = [:]
        persist()
    }

    /// Adds a binding; a command that already used it loses it and is returned.
    @discardableResult
    func addBinding(_ binding: KeyBinding, to command: EditorCommand) -> EditorCommand? {
        let previous = commandsByBinding[binding]
        guard previous != command else { return nil }
        if let previous {
            overrides[previous] = bindings(for: previous).filter { $0 != binding }
        }
        overrides[command] = bindings(for: command) + [binding]
        persist()
        return previous
    }

    func removeBinding(_ binding: KeyBinding, from command: EditorCommand) {
        let current = bindings(for: command)
        guard current.contains(binding) else { return }
        overrides[command] = current.filter { $0 != binding }
        persist()
    }

    func resetToPreset() {
        overrides = [:]
        persist()
    }

    private func persist() {
        // Drop overrides that match the preset so switching presets later stays clean.
        let presetBindings = preset.bindings
        overrides = overrides.filter { $0.value != (presetBindings[$0.key] ?? []) }
        defaults.set(preset.rawValue, forKey: Self.presetKey)
        let encoded = Dictionary(uniqueKeysWithValues: overrides.map { ($0.key.rawValue, $0.value) })
        defaults.set(try? JSONEncoder().encode(encoded), forKey: Self.overridesKey)
        rebuildIndex()
        NotificationCenter.default.post(name: .editorShortcutsChanged, object: self)
    }

    private func rebuildIndex() {
        var index: [KeyBinding: EditorCommand] = [:]
        for command in EditorCommand.allCases {
            for binding in bindings(for: command) where index[binding] == nil {
                index[binding] = command
            }
        }
        commandsByBinding = index
    }
}
