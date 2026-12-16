import AppKit
import SwiftUI

/// Recently applied motion templates, newest first.
enum MotionRecents {
    private static let key = "motionTemplatesRecent"

    static var ids: [String] { UserDefaults.standard.stringArray(forKey: key) ?? [] }

    static func record(_ id: String) {
        UserDefaults.standard.set(Array(([id] + ids.filter { $0 != id }).prefix(20)), forKey: key)
    }
}

/// Places a motion template through the same tools the agent uses, so UI and agent share one path.
@MainActor
enum MotionTemplateApplier {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static func apply(_ template: MotionTemplate, props: [String: Any], aspect: String, project existing: VideoProject?) async throws {
        var clipURL: URL?
        if template.needsClip {
            clipURL = try pickClip()
        }
        let project: VideoProject
        if let existing {
            project = existing
        } else {
            project = try await AppState.shared.createProject(named: uniqueName(template.title))
        }
        let editor = project.editorViewModel
        let executor = ToolExecutor(editor: editor)
        func run(_ name: String, _ args: [String: Any]) async throws -> [String: Any] {
            let result = await executor.execute(name: name, args: args, source: "ui")
            let payload = ToolExecutor.jsonObject(result) ?? [:]
            if result.isError {
                let text = result.content.compactMap { block -> String? in
                    if case .text(let text) = block { return text }
                    return nil
                }.joined()
                throw Failure(message: text)
            }
            return payload
        }
        if existing == nil, aspect != "16:9" {
            _ = try await run("set_project_settings", ["aspectRatio": aspect])
        }
        var args: [String: Any] = ["id": template.id, "props": props]
        if existing != nil {
            args["startFrame"] = editor.currentFrame
        }
        if let clipURL {
            let imported = try await run("import_media", ["source": ["path": clipURL.path]])
            guard let mediaRef = imported["mediaRef"] as? String else { throw Failure(message: "The clip couldn't be imported.") }
            let start = existing == nil ? 0 : editor.currentFrame
            _ = try await run("add_clips", ["entries": [["mediaRef": mediaRef, "startFrame": start]]])
            guard let clipId = newestClip(in: editor, mediaRef: mediaRef) else {
                throw Failure(message: "The clip couldn't be placed.")
            }
            args["clipId"] = clipId
            args.removeValue(forKey: "startFrame")
        }
        if existing == nil { args["aspect"] = aspect }
        _ = try await run("apply_motion_template", args)
        MotionRecents.record(template.id)
        project.showWindows()
    }

    private static func newestClip(in editor: EditorViewModel, mediaRef: String) -> String? {
        editor.timeline.tracks.flatMap(\.clips).last { $0.mediaRef == mediaRef }?.id
    }

    private static func pickClip() throws -> URL {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie, .image]
        panel.allowsMultipleSelection = false
        panel.message = L10n.string("Choose the clip this template is built around")
        guard panel.runModal() == .OK, let url = panel.url else { throw CancellationError() }
        return url
    }

    private static func uniqueName(_ base: String) -> String {
        let taken = Set(AppState.shared.openProjects.compactMap(\.displayName))
        var name = base
        var n = 2
        while taken.contains(name) { name = "\(base) \(n)"; n += 1 }
        return name
    }
}

/// Edit a motion template's text, colours and aspect, then place it in the open project or a new one.
struct MotionTemplateSheet: View {
    let template: MotionTemplate
    @Environment(\.dismiss) private var dismiss
    @State private var values: [String: String] = [:]
    @State private var accent = Color(red: 1, green: 0.231, blue: 0.188)
    @State private var font = "Inter"
    @State private var aspect = "16:9"
    @State private var dark = false
    @State private var working = false
    @State private var needsRuntime = false
    @State private var status: String?

    private var catalog: MotionCatalog { .shared }
    private var target: VideoProject? { AppState.shared.activeProject }

    var body: some View {
        HStack(alignment: .top, spacing: AppTheme.Spacing.xxl) {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.md) {
                ZStack {
                    Rectangle().fill(AppTheme.Background.raisedColor)
                    if let url = MotionCatalog.previewURL(template.id) { MotionPreviewPlayer(url: url) }
                }
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous))
                Text(verbatim: template.title).font(.system(size: AppTheme.FontSize.xl, weight: .semibold))
                Text(verbatim: template.description)
                    .font(.system(size: AppTheme.FontSize.sm))
                    .foregroundStyle(AppTheme.Text.secondaryColor)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 380)

            VStack(alignment: .leading, spacing: AppTheme.Spacing.md) {
                Form {
                    ForEach(template.fields, id: \.self) { key in field(key) }
                    ColorPicker(L10n.string("Accent"), selection: $accent, supportsOpacity: false)
                    Picker(L10n.string("Font"), selection: $font) {
                        ForEach(["Inter", "Geist", "Space Grotesk", "Playfair", "Anton", "Geist Mono"], id: \.self) { Text(verbatim: $0) }
                    }
                    if template.kind != .overlay {
                        Toggle(L10n.string("Dark background"), isOn: $dark)
                    }
                    if target == nil {
                        Picker(L10n.string("Aspect"), selection: $aspect) {
                            ForEach(MotionCatalog.aspects, id: \.self) { Text(verbatim: $0) }
                        }
                        .pickerStyle(.segmented)
                    }
                }
                .formStyle(.grouped)
                if let status {
                    Text(verbatim: status)
                        .font(.system(size: AppTheme.FontSize.sm))
                        .foregroundStyle(AppTheme.Text.secondaryColor)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    Button(L10n.string("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                    Spacer()
                    if working { ProgressView().controlSize(.small) }
                    if needsRuntime {
                        Button(L10n.string("Install Motion Renderer")) { install() }.disabled(working)
                    }
                    if let target {
                        Button(L10n.string("Add to \(target.displayName ?? "")")) { apply(to: target) }
                            .keyboardShortcut(.defaultAction)
                            .disabled(working)
                    }
                    Button(L10n.string("New Project")) { apply(to: nil) }
                        .disabled(working)
                }
            }
            .frame(width: 420)
        }
        .padding(AppTheme.Spacing.xxl)
        .onAppear(perform: loadDefaults)
        .task { needsRuntime = !(await MotionRenderer.shared.isAvailable()) }
    }

    @ViewBuilder
    private func field(_ key: String) -> some View {
        let binding = Binding(get: { values[key] ?? "" }, set: { values[key] = $0 })
        let label = L10n.string(key: key.prefix(1).uppercased() + key.dropFirst())
        if key == "items" {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.xs) {
                Text(verbatim: label)
                TextEditor(text: binding)
                    .font(.system(size: AppTheme.FontSize.md))
                    .frame(height: 90)
                Text(L10n.string("One per line"))
                    .font(.system(size: AppTheme.FontSize.xs))
                    .foregroundStyle(AppTheme.Text.tertiaryColor)
            }
        } else {
            TextField(label, text: binding)
        }
    }

    private func loadDefaults() {
        for key in template.fields {
            switch template.props[key] ?? catalog.defaults[key] {
            case .string(let text)?: values[key] = text
            case .number(let number)?: values[key] = number.rounded() == number ? String(Int(number)) : String(number)
            case .list(let list)?: values[key] = list.joined(separator: "\n")
            case .bool(let flag)?: values[key] = flag ? "true" : "false"
            case nil: values[key] = ""
            }
        }
        if case .string(let bg)? = template.props["background"] { dark = bg.lowercased() != "#f4f2ee" }
        if let target {
            let timeline = target.editorViewModel.timeline
            aspect = ToolExecutor.motionAspect(width: timeline.width, height: timeline.height)
        }
    }

    private var props: [String: Any] {
        var out: [String: Any] = [:]
        for key in template.fields {
            let text = values[key] ?? ""
            switch template.props[key] ?? catalog.defaults[key] {
            case .number?: out[key] = Double(text) ?? 0
            case .list?: out[key] = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            default: out[key] = text
            }
        }
        out["accent"] = accent.hexString
        out["font"] = font
        if template.kind != .overlay {
            out["background"] = dark ? "#0E0E0E" : "#F4F2EE"
            out["ink"] = dark ? "#F4F2EE" : "#111111"
        }
        return out
    }

    private func apply(to project: VideoProject?) {
        working = true
        status = L10n.string("Rendering…")
        Task {
            do {
                try await MotionTemplateApplier.apply(template, props: props, aspect: aspect, project: project)
                working = false
                dismiss()
            } catch is CancellationError {
                working = false
                status = nil
            } catch {
                working = false
                status = error.localizedDescription
                needsRuntime = !(await MotionRenderer.shared.isAvailable())
            }
        }
    }

    private func install() {
        working = true
        status = L10n.string("Downloading the motion renderer (about \(MotionRuntimeInstaller.approximateSizeMB) MB)…")
        Task {
            do {
                try await MotionRuntimeInstaller.install()
                needsRuntime = false
                status = L10n.string("Motion renderer installed.")
            } catch {
                status = error.localizedDescription
            }
            working = false
        }
    }
}

private extension Color {
    var hexString: String {
        let color = NSColor(self).usingColorSpace(.sRGB) ?? .systemRed
        return String(format: "#%02X%02X%02X", Int(color.redComponent * 255), Int(color.greenComponent * 255), Int(color.blueComponent * 255))
    }
}
