import SwiftUI

/// Records from the microphone onto the timeline; shows elapsed time and input level while recording.
struct AudioRecordButton: View {
    @Environment(EditorViewModel.self) private var editor
    @State private var level: Float = 0

    var body: some View {
        let session = editor.audioRecording
        HStack(spacing: AppTheme.Spacing.xs) {
            Button(action: editor.toggleAudioRecording) {
                Image(systemName: session == nil ? "mic" : "stop.circle.fill")
                    .font(.system(size: AppTheme.FontSize.md))
                    .foregroundStyle(session == nil ? AppTheme.Text.secondaryColor : Color(AppTheme.Status.error))
                    .frame(width: AppTheme.IconSize.mdLg, height: AppTheme.IconSize.mdLg)
                    .hoverHighlight(isActive: session != nil)
            }
            .buttonStyle(.plain)
            .disabled(editor.audioRecordingStarting)
            .hoverTooltip(session == nil ? L10n.string("Record Audio at Playhead") : L10n.string("Stop Recording"))
            .accessibilityLabel(session == nil ? L10n.string("Record Audio at Playhead") : L10n.string("Stop Recording"))

            if let session {
                SwiftUI.TimelineView(.periodic(from: session.startedAt, by: 0.5)) { context in
                    let seconds = max(0, Int(context.date.timeIntervalSince(session.startedAt)))
                    Text(verbatim: String(format: "%d:%02d", seconds / 60, seconds % 60))
                        .font(.system(size: AppTheme.FontSize.xs).monospacedDigit())
                        .foregroundStyle(Color(AppTheme.Status.error))
                }
                Capsule()
                    .fill(AppTheme.Interaction.fill(AppTheme.Opacity.soft))
                    .frame(width: AppTheme.IconSize.xl, height: AppTheme.Spacing.xs)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(Color(AppTheme.Status.error))
                            .frame(width: AppTheme.IconSize.xl * CGFloat(level), height: AppTheme.Spacing.xs)
                    }
            }
        }
        .task(id: session) {
            guard session != nil else { level = 0; return }
            while !Task.isCancelled {
                level = await editor.audioRecordingLevel()
                try? await Task.sleep(for: .milliseconds(80))
            }
        }
    }
}
