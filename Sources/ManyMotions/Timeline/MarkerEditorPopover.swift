import SwiftUI
struct MarkerEditorPopover: View {
    @Environment(EditorViewModel.self) private var editor
    let marker: TimelineMarker
    let fps: Int
    let onPreview: (TimelineMarker) -> Void
    let onDismiss: () -> Void
    @State private var draft: TimelineMarker
    @State private var replyText = ""
    @FocusState private var commentsFocused: Bool
    init(
        marker: TimelineMarker,
        fps: Int,
        onPreview: @escaping (TimelineMarker) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.marker = marker
        self.fps = fps
        self.onPreview = onPreview
        self.onDismiss = onDismiss
        _draft = State(initialValue: marker)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.md) {
            Grid(alignment: .topLeading, horizontalSpacing: AppTheme.Spacing.sm, verticalSpacing: AppTheme.Spacing.md) {
                GridRow {
                    fieldLabel(L10n.string("Time"))
                    timeField(\.startFrame)
                    fieldLabel(L10n.string("Duration"))
                    timeField(\.durationFrames)
                }
                GridRow {
                    fieldLabel(L10n.string("Name"))
                    TextField(L10n.string("Marker name"), text: $draft.name)
                        .textFieldStyle(.plain)
                        .padding(.horizontal, AppTheme.Spacing.sm)
                        .editorValueField(fill: AppTheme.Background.raisedColor)
                        .gridCellColumns(3)
                }
                GridRow {
                    fieldLabel(L10n.string("Comments"))
                    TextField(L10n.string("Add a comment"), text: $draft.comment, axis: .vertical)
                        .textFieldStyle(.plain)
                        .focused($commentsFocused)
                        .font(.system(size: AppTheme.FontSize.sm))
                        .lineLimit(3, reservesSpace: true)
                        .frame(height: AppTheme.TimelineMarker.commentsHeight)
                        .padding(.horizontal, AppTheme.Spacing.sm)
                        .editorValueField(
                            minHeight: AppTheme.TimelineMarker.commentsHeight,
                            fill: AppTheme.Background.raisedColor
                        )
                        .gridCellColumns(3)
                }
                if !draft.replies.isEmpty {
                    GridRow {
                        fieldLabel(L10n.string("Thread"))
                        commentThread
                            .gridCellColumns(3)
                    }
                }
                GridRow {
                    fieldLabel(L10n.string("Reply"))
                    HStack(spacing: AppTheme.Spacing.sm) {
                        TextField(L10n.string("Reply to this comment"), text: $replyText)
                            .textFieldStyle(.plain)
                            .font(.system(size: AppTheme.FontSize.sm))
                            .padding(.horizontal, AppTheme.Spacing.sm)
                            .editorValueField(fill: AppTheme.Background.raisedColor)
                            .onSubmit(reply)
                        Button(L10n.string("Reply"), action: reply)
                            .buttonStyle(.capsule(.secondary, size: .small))
                            .disabled(replyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .gridCellColumns(3)
                }
                GridRow {
                    fieldLabel(L10n.string("Status"))
                    Toggle(L10n.string("Resolved"), isOn: Binding(
                        get: { draft.status == .resolved },
                        set: { draft.status = $0 ? .resolved : .open }
                    ))
                    .toggleStyle(.checkbox)
                    .font(.system(size: AppTheme.FontSize.sm))
                    .gridCellColumns(3)
                }
                GridRow {
                    fieldLabel(L10n.string("Color"))
                    MarkerColorPicker(selection: draft.color) { draft.color = $0; onPreview(draft) }
                    .gridCellColumns(3)
                }
            }
            HStack(spacing: AppTheme.Spacing.sm) {
                Button(L10n.string("Remove Marker"), role: .destructive) {
                    editor.deleteSelectedTimelineMarker()
                    onDismiss()
                }
                .buttonStyle(.capsule(.secondary, size: .small))
                Spacer()
                Button(L10n.string("Send to Agent")) { sendToAgent() }
                    .buttonStyle(.capsule(.secondary, size: .small))
                    .disabled(draft.comment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button(L10n.string("Done")) { apply() }
                    .buttonStyle(.capsule(.prominent, size: .small))
                    .keyboardShortcut(.return, modifiers: .command)
            }
        }
        .padding(AppTheme.Spacing.md)
        .frame(width: AppTheme.TimelineMarker.editorWidth)
        .task { commentsFocused = true }
    }
    private var commentThread: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.xs) {
            ForEach(draft.replies) { reply in
                VStack(alignment: .leading, spacing: AppTheme.Spacing.xxs) {
                    Text(verbatim: EditAuthor.displayName(reply.author))
                        .font(.system(size: AppTheme.FontSize.xs, weight: AppTheme.FontWeight.semibold))
                        .foregroundStyle(AppTheme.Text.secondaryColor)
                    Text(verbatim: reply.text)
                        .font(.system(size: AppTheme.FontSize.sm))
                        .foregroundStyle(AppTheme.Text.primaryColor)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func reply() {
        do {
            let updated = try editor.replyToTimelineComment(id: marker.id, text: replyText, author: EditAuthor.user)
            draft.replies = updated.replies
            replyText = ""
        } catch {
            editor.refuseWithToast(L10n.string("Write a reply first."))
        }
    }

    private func sendToAgent() {
        guard commit() else { return }
        editor.agentService.sendComment(draft, timelineName: editor.timeline.name, fps: fps)
        editor.selectedTimelineMarkerIds = []
        onDismiss()
    }

    private func fieldLabel(_ label: String) -> some View {
        Text(label)
            .font(.system(size: AppTheme.FontSize.xs))
            .foregroundStyle(AppTheme.Text.tertiaryColor)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .frame(height: AppTheme.EditorPanel.fieldMinHeight)
    }
    private func timeField(_ keyPath: WritableKeyPath<TimelineMarker, Int>) -> some View {
        let update: (Double) -> Void = {
            draft[keyPath: keyPath] = Int($0)
            onPreview(draft)
        }
        return ScrubbableNumberField(
            value: Double(draft[keyPath: keyPath]),
            range: 0...Double(Int32.max),
            dragSensitivity: 1,
            fieldWidth: AppTheme.TimelineMarker.timeFieldWidth,
            fieldFill: AppTheme.Background.raisedColor,
            dragValueAdjustment: { $0.rounded() },
            displayTextOverride: { formatTimecode(frame: Int($0), fps: fps) },
            parseTextOverride: { parseTimecode($0, fps: fps).map(Double.init) },
            onChanged: update,
            onCommit: update
        )
    }
    private func apply() {
        guard commit() else { return }
        editor.selectedTimelineMarkerIds = []
        onDismiss()
    }

    private func commit() -> Bool {
        if draft.author == nil, !draft.comment.isEmpty { draft.author = EditAuthor.user }
        do {
            _ = try editor.changeTimelineMarkers(
                updates: [draft],
                actionName: "Edit Marker"
            )
            return true
        } catch {
            editor.refuseWithToast(L10n.string("Check the marker name, position, and duration."))
            return false
        }
    }
}
