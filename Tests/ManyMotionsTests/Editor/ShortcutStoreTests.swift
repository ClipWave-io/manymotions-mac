import AppKit
import Foundation
import Testing
@testable import ManyMotions

@Suite("Custom keyboard shortcuts")
@MainActor
struct ShortcutStoreTests {
    private func makeDefaults() -> UserDefaults {
        let suite = "shortcut-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    @Test(arguments: ShortcutPreset.allCases)
    func presetsNeverBindOneKeyToTwoCommands(_ preset: ShortcutPreset) {
        let all = preset.bindings.values.flatMap { $0 }
        #expect(Set(all).count == all.count)
        #expect(preset.bindings[.playPause] == [KeyBinding("space")])
    }

    @Test func presetsFollowTheirEditors() {
        #expect(ShortcutPreset.davinciResolve.bindings[.razorTool] == [KeyBinding("b")])
        #expect(ShortcutPreset.premierePro.bindings[.rippleTrimStart] == [KeyBinding("q")])
        #expect(ShortcutPreset.finalCutPro.bindings[.rippleDelete] == [KeyBinding("delete")])
        #expect(ShortcutPreset.capCut.bindings[.splitAtPlayhead] == [KeyBinding("b", .command)])
    }

    @Test func rebindingMovesTheKeyAndPersists() {
        let defaults = makeDefaults()
        let store = ShortcutStore(defaults: defaults)
        #expect(store.command(for: KeyBinding("q")) == .rippleTrimStart)
        let previous = store.addBinding(KeyBinding("q"), to: .splitAtPlayhead)
        #expect(previous == .rippleTrimStart)
        #expect(store.command(for: KeyBinding("q")) == .splitAtPlayhead)
        #expect(store.bindings(for: .rippleTrimStart).isEmpty)
        #expect(store.isCustomized)

        let reloaded = ShortcutStore(defaults: defaults)
        #expect(reloaded.command(for: KeyBinding("q")) == .splitAtPlayhead)
        #expect(reloaded.bindings(for: .splitAtPlayhead) == [KeyBinding("k", .command), KeyBinding("q")])

        reloaded.resetToPreset()
        #expect(!reloaded.isCustomized)
        #expect(reloaded.command(for: KeyBinding("q")) == .rippleTrimStart)
    }

    @Test func selectingAPresetReplacesOverrides() {
        let defaults = makeDefaults()
        let store = ShortcutStore(defaults: defaults)
        store.removeBinding(KeyBinding("space"), from: .playPause)
        #expect(store.command(for: KeyBinding("space")) == nil)
        store.selectPreset(.davinciResolve)
        #expect(!store.isCustomized)
        #expect(store.command(for: KeyBinding("space")) == .playPause)
        #expect(store.command(for: KeyBinding("a")) == .selectionTool)
        #expect(ShortcutStore(defaults: defaults).preset == .davinciResolve)
    }

    @Test func bindingsReadFromKeyEvents() throws {
        func event(_ characters: String, keyCode: UInt16, flags: NSEvent.ModifierFlags = []) throws -> NSEvent {
            try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
                context: nil, characters: characters, charactersIgnoringModifiers: characters,
                isARepeat: false, keyCode: keyCode
            ))
        }
        #expect(KeyBinding(event: try event(" ", keyCode: 49)) == KeyBinding("space"))
        #expect(KeyBinding(event: try event("\u{7F}", keyCode: 51, flags: .shift)) == KeyBinding("delete", .shift))
        #expect(KeyBinding(event: try event("\u{1B}", keyCode: 53)) == nil)
        #expect(KeyBinding("q", .option).displayString == "⌥Q")
        #expect(KeyBinding("delete", .shift).menuKeyEquivalent?.key == "\u{8}")
        #expect(KeyBinding("space").menuKeyEquivalent == nil)
    }
}
