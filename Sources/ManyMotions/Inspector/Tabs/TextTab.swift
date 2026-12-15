import SwiftUI

struct TextTab: View {
    let clips: [Clip]
    @Environment(EditorViewModel.self) private var editor

    private static let defaults = TextStyle()

    private var clip: Clip { clips[0] }
    private var clipIds: [String] { clips.map(\.id) }
    private var isBatch: Bool { clips.count > 1 }

    private var fillMode: TextFillMode? {
        sharedClipValue(clips) { $0.textFillMode ?? .color }
    }

    private var styleDefaults: TextStyle {
        var defaults = Self.defaults
        if fillMode == .footage {
            defaults.color = TextFillMode.defaultFootageMatteColor
        }
        return defaults
    }

    private var showsColorControl: Bool {
        guard let fillMode else { return false }
        return fillMode != .inverted
    }

    private var showsSolidFillControls: Bool {
        fillMode == .color
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.zero) {
            contentField
            TextStyleControls(
                selection: TextStyleSelection(
                    styles: clips.map { $0.textStyle ?? styleDefaults },
                    fallback: styleDefaults
                ),
                defaults: styleDefaults,
                showsColorControl: showsColorControl,
                showsSolidFillControls: showsSolidFillControls,
                keyframeClips: clips,
                actions: styleActions,
                afterAlignment: {
                    positionSection
                    tiltSection
                    rotationSection
                    fillModeRow
                },
                afterColor: { opacitySlider }
            )
        }
    }

    private var fillModeRow: some View {
        let current = sharedClipValue(clips) { $0.textFillMode ?? .color }
        return InspectorRow(
            label: L10n.string("Fill"),
            onReset: {
                editor.commitClipProperties(clipIds: clipIds) { $0.setTextFillMode(.color) }
            }
        ) {
            Menu {
                ForEach(TextFillMode.allCases, id: \.self) { mode in
                    Button(L10n.string(key: mode.displayName)) {
                        editor.commitClipProperties(clipIds: clipIds) {
                            $0.setTextFillMode(mode)
                        }
                    }
                }
            } label: {
                EditorMenuValue(text: current.map { L10n.string(key: $0.displayName) } ?? "—")
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().focusable(false)
        }
    }

    private var contentField: some View {
        EditorPanelGroup(L10n.string("Text")) {
            TextContentField(
                text: Binding(
                    get: { clip.textContent ?? "" },
                    set: { new in
                        guard !isBatch else { return }
                        editor.applyTextContent(clipId: clip.id, content: new)
                    }
                ),
                onCommit: { new in
                    guard !isBatch else { return }
                    editor.commitTextContent(clipId: clip.id, content: new)
                }
            )
            .disabled(isBatch)
            .opacity(isBatch ? AppTheme.Opacity.medium : AppTheme.Opacity.opaque)
            .frame(minHeight: AppTheme.EditorPanel.textEditorMinHeight)
            .padding(AppTheme.Spacing.smMd)
            .editorValueField()
        }
    }

    private var opacitySlider: some View {
        InspectorRow(
            label: L10n.string("Opacity"),
            onReset: {
                editor.commitClipProperties(clipIds: clipIds) {
                    $0.opacity = 1
                    $0.opacityTrack = nil
                }
            }
        ) {
            KeyframePropertyValueFields(
                clips: clips,
                property: .opacity,
                style: .inspector
            )
        }
    }

    @ViewBuilder
    private var positionSection: some View {
        InspectorRow(
            label: L10n.string("Position"),
            onReset: {
                editor.commitClipProperties(clipIds: clipIds) {
                    $0.transform.centerX = Transform().centerX
                    $0.transform.centerY = Transform().centerY
                    $0.positionTrack = nil
                }
            }
        ) {
            KeyframePropertyValueFields(
                clips: clips,
                property: .position,
                style: .inspector
            )
        }
    }

    private var tiltSection: some View {
        InspectorRow(
            label: L10n.string("Tilt"),
            onReset: {
                editor.commitClipProperties(clipIds: clipIds, actionName: "Reset Text Tilt") {
                    $0.transform.rotationX = 0
                    $0.transform.rotationY = 0
                    $0.tiltTrack = nil
                }
            }
        ) {
            KeyframePropertyValueFields(
                clips: clips,
                property: .tilt,
                style: .inspector
            )
        }
    }

    private var rotationSection: some View {
        InspectorRow(
            label: L10n.string("Rotation"),
            onReset: {
                editor.commitClipProperties(clipIds: clipIds, actionName: "Reset Rotation") {
                    $0.transform.rotation = Transform().rotation
                    $0.rotationTrack = nil
                }
            }
        ) {
            KeyframePropertyValueFields(
                clips: clips,
                property: .rotation,
                style: .inspector
            )
        }
    }

    private var styleActions: TextStyleEditingActions {
        TextStyleEditingActions(
            apply: { fitToContent, mutation in
                editor.applyTextStyles(
                    clipIds: clipIds,
                    fitToContent: fitToContent,
                    mutation
                )
            },
            commit: { fitToContent, mutation in
                editor.commitTextStyles(
                    clipIds: clipIds,
                    fitToContent: fitToContent,
                    mutation
                )
            },
            commitColor: { key, mutation in
                editor.debouncedCommitTextStyles(clipIds: clipIds, key: key, mutation)
            },
            cancelPending: { editor.cancelDebouncedCommit(key: $0) },
            cancelFontPreview: { _ in
                editor.revertClipProperties(clipIds: clipIds)
            }
        )
    }
}

struct TextAnimateTab: View {
    let clips: [Clip]
    @Environment(EditorViewModel.self) private var editor

    private var clip: Clip { clips[0] }
    private var targetIds: [String] {
        editor.captionGroupTextClipIds(expanding: clips.map(\.id))
    }

    var body: some View {
        let anim = clip.textAnimation ?? TextAnimation()
        EditorPanelGroup(L10n.string("Animation")) {
            InspectorRow(label: L10n.string("Animate")) {
                Toggle(L10n.string("Animate"), isOn: Binding(
                    get: { anim.isEnabled },
                    set: { enabled in setAnim { $0.isEnabled = enabled } }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
            }
            CaptionLookGallery(selection: nil) { preset in
                editor.cancelDebouncedCommit(key: "textHighlight")
                editor.commitClipProperties(clipIds: targetIds) { clip in
                    var style = clip.textStyle ?? TextStyle()
                    var animation = clip.textAnimation
                    preset.apply(to: &style, animation: &animation)
                    clip.textStyle = style
                    clip.textAnimation = animation
                }
            }
            CaptionPresetGallery(
                selection: Binding(
                    get: { anim.preset },
                    set: { new in setAnim { $0.preset = new; $0.composition = nil; $0.isEnabled = true } }
                ),
                highlight: anim.highlight
            )
            if anim.preset.usesHighlight || (anim.composition?.highlight ?? .none) != .none { highlightRow(anim) }
        }
    }

    private func setAnim(_ modify: (inout TextAnimation) -> Void) {
        var a = clip.textAnimation ?? TextAnimation()
        modify(&a)
        let value: TextAnimation? = a == TextAnimation() || (a.preset == .none && a.composition == nil && a.wordOverrides.isEmpty) ? nil : a
        editor.cancelDebouncedCommit(key: "textHighlight")
        editor.commitClipProperties(clipIds: targetIds) { $0.textAnimation = value }
    }

    private func highlightRow(_ anim: TextAnimation) -> some View {
        InspectorRow(
            label: L10n.string("Highlight"),
            onReset: {
                editor.cancelDebouncedCommit(key: "textHighlight")
                editor.commitClipProperties(clipIds: targetIds) {
                    guard var animation = $0.textAnimation else { return }
                    animation.highlight = TextAnimation.defaultHighlight
                    $0.textAnimation = animation
                }
            }
        ) {
            ColorField(
                displayColor: (anim.highlight ?? TextAnimation.defaultHighlight).swiftUIColor,
                onUserChange: { new in
                    editor.debouncedCommitClipProperties(clipIds: targetIds, key: "textHighlight") {
                        guard var a = $0.textAnimation, a.preset.usesHighlight || (a.composition?.highlight ?? .none) != .none else { return }
                        a.highlight = TextStyle.RGBA(new)
                        $0.textAnimation = a
                    }
                }
            )
        }
    }
}
