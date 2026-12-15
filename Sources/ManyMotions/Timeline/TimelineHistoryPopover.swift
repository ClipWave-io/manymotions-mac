import SwiftUI

/// Timeline History: every committed edit of the active timeline plus named snapshots, newest first.
struct TimelineHistoryPopover: View {
    @Environment(EditorViewModel.self) private var editor
    @State private var snapshotName = ""
    @State private var errorMessage: String?

    var body: some View {
        let entries = Array(editor.snapshots(forTimeline: editor.activeTimelineId).reversed())
        VStack(alignment: .leading, spacing: AppTheme.Spacing.smMd) {
            Text(L10n.string("Timeline History"))
                .font(.system(size: AppTheme.FontSize.md, weight: AppTheme.FontWeight.semibold))
                .foregroundStyle(AppTheme.Text.primaryColor)

            HStack(spacing: AppTheme.Spacing.sm) {
                TextField(L10n.string("Snapshot name"), text: $snapshotName)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                    .onSubmit(saveSnapshot)
                Button(L10n.string("Save Snapshot"), action: saveSnapshot)
                    .controlSize(.small)
                    .disabled(TimelineHistorySnapshot.normalizedName(snapshotName) == nil)
            }
            if let errorMessage {
                Text(verbatim: errorMessage)
                    .font(.system(size: AppTheme.FontSize.xs))
                    .foregroundStyle(Color(AppTheme.Status.error))
            }

            Divider()

            if entries.isEmpty {
                Text(L10n.string("Edits to this timeline appear here."))
                    .font(.system(size: AppTheme.FontSize.sm))
                    .foregroundStyle(AppTheme.Text.tertiaryColor)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: AppTheme.Spacing.xxs) {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, snapshot in
                            row(snapshot, isCurrent: index == 0 && snapshot.timeline == editor.timeline)
                        }
                    }
                }
                .frame(maxHeight: AppTheme.ComponentSize.historyListMaxHeight)
            }
        }
        .padding(AppTheme.Spacing.md)
        .frame(width: AppTheme.ComponentSize.historyPopoverWidth)
    }

    private func row(_ snapshot: TimelineHistorySnapshot, isCurrent: Bool) -> some View {
        HStack(spacing: AppTheme.Spacing.sm) {
            Image(systemName: snapshot.isNamed ? "bookmark.fill" : "clock")
                .font(.system(size: AppTheme.FontSize.xs))
                .foregroundStyle(snapshot.isNamed ? AppTheme.Accent.primary : AppTheme.Text.tertiaryColor)
                .frame(width: AppTheme.IconSize.xs)
            VStack(alignment: .leading, spacing: AppTheme.Spacing.zero) {
                if let name = snapshot.name {
                    Text(verbatim: name)
                        .font(.system(size: AppTheme.FontSize.sm, weight: AppTheme.FontWeight.medium))
                        .foregroundStyle(AppTheme.Text.primaryColor)
                } else {
                    Text(L10n.string(key: snapshot.actionName))
                        .font(.system(size: AppTheme.FontSize.sm))
                        .foregroundStyle(AppTheme.Text.primaryColor)
                }
                Text(snapshot.createdAt, format: .relative(presentation: .named))
                    .font(.system(size: AppTheme.FontSize.xs))
                    .foregroundStyle(AppTheme.Text.tertiaryColor)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            if isCurrent {
                Text(L10n.string("Current"))
                    .font(.system(size: AppTheme.FontSize.xs))
                    .foregroundStyle(AppTheme.Text.tertiaryColor)
            } else {
                Button(L10n.string("Restore")) { restore(snapshot) }
                    .controlSize(.small)
            }
            if snapshot.isNamed {
                Button {
                    try? editor.deleteNamedSnapshot(id: snapshot.id)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: AppTheme.FontSize.xs))
                        .foregroundStyle(AppTheme.Text.tertiaryColor)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.string("Delete Snapshot"))
            }
        }
        .padding(.vertical, AppTheme.Spacing.xs)
        .padding(.horizontal, AppTheme.Spacing.xs)
        .hoverHighlight()
    }

    private func saveSnapshot() {
        do {
            try editor.createNamedSnapshot(snapshotName)
            snapshotName = ""
            errorMessage = nil
        } catch {
            errorMessage = error.description
        }
    }

    private func restore(_ snapshot: TimelineHistorySnapshot) {
        do {
            try editor.restoreSnapshot(id: snapshot.id)
            errorMessage = nil
        } catch {
            errorMessage = error.description
        }
    }
}
