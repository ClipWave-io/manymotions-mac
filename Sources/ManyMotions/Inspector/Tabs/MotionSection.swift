import SwiftUI

extension InspectorView {

    @ViewBuilder
    func motionSection(clips: [Clip]) -> some View {
        let eligible = clips.filter(\.supportsMotionPresets)
        if !eligible.isEmpty {
            let ids = eligible.map(\.id)
            let cut = eligible.count == 1 ? editor.transitionCut(after: eligible[0].id) : nil
            EditorPanelGroup(L10n.string("Motion"), contentSpacing: AppTheme.Spacing.smMd) {
                propertyRow(label: L10n.string("Preset")) {
                    Menu {
                        ForEach(ClipMotionPreset.allCases, id: \.self) { preset in
                            Button(L10n.string(key: preset.displayName)) {
                                editor.applyMotionPreset(preset, clipIds: ids)
                            }
                        }
                    } label: {
                        Text(L10n.string("Apply…"))
                            .font(.system(size: AppTheme.FontSize.sm))
                    }
                    .menuStyle(.button)
                    .controlSize(.small)
                    .help(L10n.string("Writes keyframes you can edit afterwards."))
                }
                if let cut {
                    propertyRow(label: L10n.string("Transition Out")) {
                        Menu {
                            ForEach(ClipTransitionPreset.allCases, id: \.self) { preset in
                                Button(L10n.string(key: preset.displayName)) {
                                    editor.addTransitions([.init(outgoingClipId: cut.outgoingClipId, preset: preset)])
                                }
                            }
                        } label: {
                            Text(L10n.string("Add…"))
                                .font(.system(size: AppTheme.FontSize.sm))
                        }
                        .menuStyle(.button)
                        .controlSize(.small)
                        .help(L10n.string("Keys this clip and the next one around the cut."))
                    }
                }
            }
        }
    }
}
