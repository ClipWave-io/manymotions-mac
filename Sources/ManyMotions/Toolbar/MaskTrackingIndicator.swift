import SwiftUI

/// Background mask tracking at a glance; observes only the mask store.
struct MaskTrackingIndicator: View {
    let store: MagicMaskStore

    var body: some View {
        let running = store.runningProgress
        if !running.isEmpty {
            HStack(spacing: AppTheme.Spacing.xs) {
                ProgressView(value: running.reduce(0, +) / Double(running.count))
                    .progressViewStyle(.circular)
                    .controlSize(.mini)
                Text(running.count == 1
                     ? L10n.string("Tracking mask")
                     : L10n.string("Tracking \(running.count) masks"))
                    .font(.system(size: AppTheme.FontSize.xs))
                    .foregroundStyle(AppTheme.Text.tertiaryColor)
            }
            .help(L10n.string("Magic Masks track on this Mac in the background."))
        }
    }
}
