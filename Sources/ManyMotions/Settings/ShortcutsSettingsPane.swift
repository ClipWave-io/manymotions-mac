import AppKit
import SwiftUI

/// Settings › Shortcuts: pick a layout preset, then rebind any editor command.
struct ShortcutsSettingsPane: View {
    @Bindable private var store = ShortcutStore.shared
    @State private var recordingCommand: EditorCommand?
    @State private var notice: String?

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.xxl) {
            SettingsSection(title: L10n.string("Keyboard Layout")) {
                HStack(spacing: AppTheme.Spacing.lg) {
                    VStack(alignment: .leading, spacing: AppTheme.Spacing.xs) {
                        Text(L10n.string("Preset"))
                            .font(.system(size: AppTheme.FontSize.md))
                            .foregroundStyle(AppTheme.Text.primaryColor)
                        Text(L10n.string("Start from the shortcuts of the editor you know."))
                            .font(.system(size: AppTheme.FontSize.sm))
                            .foregroundStyle(AppTheme.Text.tertiaryColor)
                    }
                    Spacer(minLength: AppTheme.Spacing.lg)
                    Picker(String(), selection: Binding(
                        get: { store.preset },
                        set: { store.selectPreset($0); notice = nil }
                    )) {
                        ForEach(ShortcutPreset.allCases, id: \.self) { preset in
                            Text(L10n.string(key: preset.title)).tag(preset)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                    .accessibilityLabel(L10n.string("Preset"))
                }
                if store.isCustomized {
                    HStack {
                        Text(L10n.string("You changed some shortcuts from this preset."))
                            .font(.system(size: AppTheme.FontSize.sm))
                            .foregroundStyle(AppTheme.Text.secondaryColor)
                        Spacer()
                        Button(L10n.string("Restore Preset")) { store.resetToPreset() }
                            .buttonStyle(.capsule(.secondary))
                            .fixedSize()
                    }
                }
                if let notice {
                    Text(verbatim: notice)
                        .font(.system(size: AppTheme.FontSize.sm))
                        .foregroundStyle(AppTheme.Text.secondaryColor)
                }
            }

            ForEach(EditorCommand.Group.allCases, id: \.self) { group in
                SettingsSection(title: L10n.string(key: group.title)) {
                    ForEach(EditorCommand.allCases.filter { $0.group == group }, id: \.self) { command in
                        row(command)
                    }
                }
            }
        }
    }

    private func row(_ command: EditorCommand) -> some View {
        HStack(spacing: AppTheme.Spacing.sm) {
            Text(L10n.string(key: command.title))
                .font(.system(size: AppTheme.FontSize.md))
                .foregroundStyle(AppTheme.Text.primaryColor)
            Spacer(minLength: AppTheme.Spacing.lg)
            ForEach(store.bindings(for: command), id: \.self) { binding in
                HStack(spacing: AppTheme.Spacing.xxs) {
                    Text(verbatim: binding.displayString)
                        .font(.system(size: AppTheme.FontSize.sm, design: .monospaced))
                    Button {
                        store.removeBinding(binding, from: command)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: AppTheme.FontSize.micro, weight: AppTheme.FontWeight.semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(AppTheme.Text.tertiaryColor)
                    .accessibilityLabel(L10n.string("Remove Shortcut"))
                }
                .padding(.horizontal, AppTheme.Spacing.sm)
                .padding(.vertical, AppTheme.Spacing.xxs)
                .background(Capsule().fill(AppTheme.Interaction.fill(AppTheme.Opacity.soft)))
            }
            if recordingCommand == command {
                ShortcutRecorder { binding in
                    recordingCommand = nil
                    guard let binding else { return }
                    if let previous = store.addBinding(binding, to: command) {
                        notice = L10n.string("\(binding.displayString) moved from \(L10n.string(key: previous.title)) to \(L10n.string(key: command.title)).")
                    } else {
                        notice = nil
                    }
                }
                .frame(width: AppTheme.Settings.shortcutRecorderWidth, height: AppTheme.EditorPanel.fieldMinHeight)
            } else {
                Button {
                    recordingCommand = command
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: AppTheme.FontSize.xs, weight: AppTheme.FontWeight.semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(AppTheme.Text.secondaryColor)
                .accessibilityLabel(L10n.string("Add Shortcut"))
            }
        }
    }
}

/// Captures the next key press as a binding; Escape cancels.
private struct ShortcutRecorder: NSViewRepresentable {
    let onFinish: (KeyBinding?) -> Void

    func makeNSView(context: Context) -> RecorderView {
        let view = RecorderView()
        view.onFinish = onFinish
        DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
        return view
    }

    func updateNSView(_ view: RecorderView, context: Context) {
        view.onFinish = onFinish
    }

    final class RecorderView: NSView {
        var onFinish: ((KeyBinding?) -> Void)?
        private var finished = false

        override var acceptsFirstResponder: Bool { true }

        override func draw(_ dirtyRect: NSRect) {
            NSColor.controlAccentColor.withAlphaComponent(AppTheme.Opacity.muted).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: AppTheme.Radius.sm, yRadius: AppTheme.Radius.sm).fill()
            let text = L10n.string("Type a shortcut") as NSString
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: AppTheme.FontSize.sm),
                .foregroundColor: NSColor.secondaryLabelColor,
            ]
            let size = text.size(withAttributes: attributes)
            text.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2), withAttributes: attributes)
        }

        override func keyDown(with event: NSEvent) {
            if event.keyCode == 53 { finish(nil); return }
            guard let binding = KeyBinding(event: event) else { NSSound.beep(); return }
            finish(binding)
        }

        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            guard window?.firstResponder === self, event.type == .keyDown else { return false }
            keyDown(with: event)
            return true
        }

        override func resignFirstResponder() -> Bool {
            finish(nil)
            return true
        }

        private func finish(_ binding: KeyBinding?) {
            guard !finished else { return }
            finished = true
            onFinish?(binding)
        }
    }
}
