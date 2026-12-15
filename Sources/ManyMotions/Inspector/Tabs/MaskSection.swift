import SwiftUI

extension InspectorView {

    /// Masks for one video or image clip: subject masks, shapes, cutouts.
    @ViewBuilder
    func maskSection(clips: [Clip]) -> some View {
        if clips.count == 1, let clip = clips.first, clip.supportsMasks {
            EditorPanelGroup(L10n.string("Masks"), contentSpacing: AppTheme.Spacing.smMd) {
                MaskSectionContent(clip: clip)
            }
        }
    }
}

private struct MaskSectionContent: View {
    let clip: Clip
    @Environment(EditorViewModel.self) private var editor

    private var picking: Bool {
        if case .pick(let id, _) = editor.maskInteraction { return id == clip.id }
        return false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.sm) {
            HStack(spacing: AppTheme.Spacing.sm) {
                Button {
                    editor.maskInteraction = picking ? nil : .pick(clipId: clip.id, purpose: .mask)
                } label: {
                    Label(picking ? L10n.string("Click a Subject…") : L10n.string("Magic Mask"), systemImage: "wand.and.rays")
                        .font(.system(size: AppTheme.FontSize.sm))
                }
                .controlSize(.small)
                .help(L10n.string("Click a person or object in the viewer to mask it and track it through the clip."))
                Menu {
                    Button(L10n.string("Ellipse")) { addShape(.ellipse) }
                    Button(L10n.string("Rectangle")) { addShape(.rectangle) }
                    Button(L10n.string("Linear")) { addShape(.linear) }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: AppTheme.FontSize.sm))
                }
                .menuStyle(.button)
                .controlSize(.small)
                .help(L10n.string("Add a shape mask"))
                Spacer(minLength: 0)
            }
            if clip.cutoutOfClipId == nil {
                HStack(spacing: AppTheme.Spacing.sm) {
                    Button(L10n.string("Subject to Front…")) {
                        editor.maskInteraction = .pick(clipId: clip.id, purpose: .subjectFront)
                    }
                    .help(L10n.string("Click a subject in the viewer: it is cut out onto a new top track so titles in between sit behind it."))
                    Button(L10n.string("Remove Background")) {
                        perform { try editor.addSubjectMask(clipId: clip.id, target: .person, points: [], atFrame: playheadFrame,
                                                            actionName: "Remove Background") }
                    }
                }
                .controlSize(.small)
                .font(.system(size: AppTheme.FontSize.sm))
            }
            ForEach(clip.masks ?? []) { mask in
                MaskRow(clip: clip, mask: mask)
            }
        }
    }

    private var playheadFrame: Int? {
        clip.contains(timelineFrame: editor.currentFrame) ? editor.currentFrame : nil
    }

    private func addShape(_ kind: ClipMask.Kind) {
        perform { try editor.addShapeMask(clipId: clip.id, kind: kind) }
    }

    private func perform<T>(_ work: () throws -> T) {
        do { _ = try work() } catch { editor.refuseWithToast(error.localizedDescription) }
    }
}

private struct MaskRow: View {
    let clip: Clip
    let mask: ClipMask
    @Environment(EditorViewModel.self) private var editor

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.xs) {
            header
            if mask.kind == .subject { MaskTrackingStatus(clip: clip, mask: mask) }
            row(L10n.string("Feather")) {
                number(mask.feather, range: ClipMask.featherRange, multiplier: 100, format: "%.1f", suffix: "%") { v in
                    edit("Feather Mask") { $0.feather = v }
                }
            }
            row(L10n.string("Opacity")) {
                number(mask.opacity, range: 0...1, multiplier: 100, format: "%.0f", suffix: "%") { v in
                    edit("Mask Opacity") { $0.opacity = v }
                }
            }
            if mask.kind != .subject { shapeRows }
            if mask.mode == .effects { effectRows }
        }
        .padding(.vertical, AppTheme.Spacing.xs)
    }

    private var header: some View {
        HStack(spacing: AppTheme.Spacing.sm) {
            Image(systemName: icon)
                .font(.system(size: AppTheme.FontSize.sm))
                .foregroundStyle(AppTheme.Text.secondaryColor)
            Text(title)
                .font(.system(size: AppTheme.FontSize.sm, weight: AppTheme.FontWeight.medium))
            Spacer(minLength: 0)
            Picker(String(), selection: Binding(get: { mask.mode }, set: { mode in edit("Mask Mode") { $0.mode = mode } })) {
                Text(L10n.string("Cut Out")).tag(ClipMask.Mode.cutout)
                Text(L10n.string("Effects")).tag(ClipMask.Mode.effects)
            }
            .labelsHidden()
            .controlSize(.mini)
            .fixedSize()
            Toggle(L10n.string("Invert"), isOn: Binding(get: { mask.inverted }, set: { value in edit("Invert Mask") { $0.inverted = value } }))
                .toggleStyle(.button)
                .controlSize(.mini)
            if mask.kind == .subject {
                brushButton(erase: false)
                brushButton(erase: true)
            }
            Button {
                do { try editor.removeMask(clipId: clip.id, maskId: mask.id) } catch { editor.refuseWithToast(error.localizedDescription) }
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .controlSize(.mini)
            .help(L10n.string("Remove Mask"))
        }
    }

    private func brushButton(erase: Bool) -> some View {
        let active: Bool = {
            if case .brush(let id, let maskId, let e, _) = editor.maskInteraction { return id == clip.id && maskId == mask.id && e == erase }
            return false
        }()
        return Button {
            editor.maskInteraction = active ? nil : .brush(clipId: clip.id, maskId: mask.id, erase: erase, radius: 0.03)
        } label: {
            Image(systemName: erase ? "eraser" : "paintbrush.pointed")
                .foregroundStyle(active ? AppTheme.Accent.timecodeColor : AppTheme.Text.secondaryColor)
        }
        .buttonStyle(.borderless)
        .controlSize(.mini)
        .help(erase ? L10n.string("Erase from the mask in the viewer") : L10n.string("Paint into the mask in the viewer"))
    }

    @ViewBuilder
    private var shapeRows: some View {
        let offset = max(0, editor.currentFrame - clip.startFrame)
        let shape = mask.shapeAt(offset: offset)
        let keyed = mask.shapeTrack?.isActive == true
        HStack(spacing: AppTheme.Spacing.xs) {
            number(shape.centerX, range: -1...2, multiplier: 100, format: "%.0f", suffix: "%") { v in setShape { $0.centerX = v } }
            number(shape.centerY, range: -1...2, multiplier: 100, format: "%.0f", suffix: "%") { v in setShape { $0.centerY = v } }
            if mask.kind != .linear {
                number(shape.width, range: 0.01...4, multiplier: 100, format: "%.0f", suffix: "%") { v in setShape { $0.width = v } }
                number(shape.height, range: 0.01...4, multiplier: 100, format: "%.0f", suffix: "%") { v in setShape { $0.height = v } }
            }
            number(shape.rotation, range: -360...360, multiplier: 1, format: "%.0f", suffix: "°") { v in setShape { $0.rotation = v } }
            Button {
                do {
                    try editor.keyMaskShape(clipId: clip.id, maskId: mask.id, atFrame: editor.currentFrame, shape: shape)
                } catch { editor.refuseWithToast(error.localizedDescription) }
            } label: {
                Image(systemName: keyed ? "diamond.fill" : "diamond")
            }
            .buttonStyle(.borderless)
            .controlSize(.mini)
            .disabled(!clip.contains(timelineFrame: editor.currentFrame))
            .help(L10n.string("Add a shape keyframe at the playhead"))
        }
    }

    @ViewBuilder
    private var effectRows: some View {
        effectRow(L10n.string("Blur"), type: "blur.gaussian", key: "radius", range: 0...100, multiplier: 1, format: "%.0f")
        effectRow(L10n.string("Exposure"), type: "color.exposure", key: "ev", range: -3...3, multiplier: 1, format: "%.2f")
        effectRow(L10n.string("Saturation"), type: "color.saturation", key: "amount", range: 0...2, multiplier: 100, format: "%.0f")
    }

    private func effectRow(_ label: String, type: String, key: String, range: ClosedRange<Double>, multiplier: Double, format: String) -> some View {
        let fallback = EffectRegistry.descriptor(id: type)?.params.first { $0.key == key }?.defaultValue ?? 0
        let value = mask.effects.first { $0.type == type }?.params[key]?.value ?? fallback
        return row(label) {
            number(value, range: range, multiplier: multiplier, format: format, suffix: "") { v in
                edit("Mask Effect") { mask in
                    mask.effects.removeAll { $0.type == type }
                    if v != fallback { mask.effects.append(Effect.make(type, [key: v])) }
                }
            }
        }
    }

    private func row<Content: View>(_ label: String, @ViewBuilder _ content: () -> Content) -> some View {
        HStack {
            Text(label)
                .font(.system(size: AppTheme.FontSize.xs))
                .foregroundStyle(AppTheme.Text.tertiaryColor)
            Spacer(minLength: 0)
            content()
        }
    }

    private func number(_ value: Double, range: ClosedRange<Double>, multiplier: Double, format: String, suffix: String,
                        commit: @escaping (Double) -> Void) -> some View {
        ScrubbableNumberField(
            value: value,
            range: range,
            displayMultiplier: multiplier,
            format: format,
            valueSuffix: suffix,
            dragSensitivity: (range.upperBound - range.lowerBound) / 400,
            onCommit: commit
        )
    }

    private func setShape(_ modify: @escaping (inout MaskShape) -> Void) {
        let offset = max(0, editor.currentFrame - clip.startFrame)
        if mask.shapeTrack?.isActive == true {
            var shape = mask.shapeAt(offset: offset)
            modify(&shape)
            do {
                try editor.keyMaskShape(clipId: clip.id, maskId: mask.id, atFrame: editor.currentFrame, shape: shape)
            } catch { editor.refuseWithToast(error.localizedDescription) }
        } else {
            edit("Edit Mask Shape") { modify(&$0.shape) }
        }
    }

    private func edit(_ actionName: String, _ modify: @escaping (inout ClipMask) -> Void) {
        do {
            try editor.updateMask(clipId: clip.id, maskId: mask.id, actionName: actionName, modify)
        } catch { editor.refuseWithToast(error.localizedDescription) }
    }

    private var icon: String {
        switch mask.kind {
        case .subject: mask.subject?.target == .person ? "person.crop.rectangle" : "circle.dashed.rectangle"
        case .ellipse: "circle"
        case .rectangle: "rectangle"
        case .linear: "square.split.diagonal"
        }
    }

    private var title: String {
        switch mask.kind {
        case .subject: mask.subject?.target == .person ? L10n.string("Person") : L10n.string("Subject")
        case .ellipse: L10n.string("Ellipse")
        case .rectangle: L10n.string("Rectangle")
        case .linear: L10n.string("Linear")
        }
    }
}

/// Observes only the mask store so tracking progress doesn't redraw the inspector.
private struct MaskTrackingStatus: View {
    let clip: Clip
    let mask: ClipMask
    @Environment(EditorViewModel.self) private var editor

    var body: some View {
        let status = editor.maskStatus(mask)
        HStack(spacing: AppTheme.Spacing.sm) {
            switch status {
            case .tracking(let progress):
                ProgressView(value: progress)
                    .controlSize(.mini)
                Text(verbatim: "\(Int(progress * 100))%")
                    .font(.system(size: AppTheme.FontSize.xs))
                    .monospacedDigit()
                    .foregroundStyle(AppTheme.Text.tertiaryColor)
                Button(L10n.string("Cancel")) {
                    if let version = mask.subject?.version { editor.cancelMagicMaskJob(version: version) }
                }
                .controlSize(.mini)
            case .failed(let message):
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(Color(AppTheme.Status.error))
                Text(verbatim: message)
                    .font(.system(size: AppTheme.FontSize.xs))
                    .foregroundStyle(Color(AppTheme.Status.error))
                    .lineLimit(2)
                Spacer(minLength: 0)
                Button(L10n.string("Retry")) {
                    if let version = mask.subject?.version { editor.retryMagicMaskJob(version: version) }
                }
                .controlSize(.mini)
            case .pending:
                Text(L10n.string("Waiting to track…"))
                    .font(.system(size: AppTheme.FontSize.xs))
                    .foregroundStyle(AppTheme.Text.tertiaryColor)
            case .ready:
                Text(L10n.string("Tracked"))
                    .font(.system(size: AppTheme.FontSize.xs))
                    .foregroundStyle(AppTheme.Text.tertiaryColor)
                Spacer(minLength: 0)
                Menu {
                    Button(L10n.string("Track Forward from Playhead")) { retrack(.forward) }
                    Button(L10n.string("Track Backward from Playhead")) { retrack(.backward) }
                    Button(L10n.string("Track Both Ways from Playhead")) { retrack(.both) }
                } label: {
                    Text(L10n.string("Track"))
                        .font(.system(size: AppTheme.FontSize.xs))
                }
                .menuStyle(.button)
                .controlSize(.mini)
                .fixedSize()
                .disabled(!clip.contains(timelineFrame: editor.currentFrame))
            }
        }
    }

    private func retrack(_ direction: SubjectMask.Direction) {
        do {
            try editor.retrackSubjectMask(clipId: clip.id, maskId: mask.id, atFrame: editor.currentFrame,
                                          direction: direction, points: nil)
        } catch { editor.refuseWithToast(error.localizedDescription) }
    }
}
