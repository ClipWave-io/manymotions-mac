import AppKit
import SwiftUI

/// A template's poster: its preview image when it has one, otherwise a gradient card with its symbol and aspect.
struct TemplatePoster: View {
    let entry: TemplateEntry
    var compact = false

    private var colors: [Color] {
        let parsed = entry.tints.compactMap { TextStyle.RGBA(hex: $0)?.swiftUIColor }
        return parsed.count >= 2 ? parsed : [AppTheme.Accent.primary, AppTheme.Accent.primary.opacity(0.6)]
    }

    var body: some View {
        ZStack {
            if let url = entry.posterURL, let image = NSImage(contentsOf: url) {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: entry.symbol)
                    .font(.system(size: compact ? 18 : 30, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92))
                    .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
            }
            if !compact, let aspect = entry.aspect, aspect != "any" {
                VStack {
                    HStack {
                        Spacer()
                        Text(verbatim: aspect)
                            .font(.system(size: AppTheme.FontSize.xs, weight: .semibold))
                            .padding(.horizontal, AppTheme.Spacing.xs)
                            .padding(.vertical, AppTheme.Spacing.xxs)
                            .background(.black.opacity(0.35), in: Capsule())
                            .foregroundStyle(.white)
                    }
                    Spacer()
                }
                .padding(AppTheme.Spacing.sm)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: compact ? AppTheme.Radius.sm : AppTheme.Radius.md, style: .continuous))
    }
}

struct TemplateCard: View {
    let entry: TemplateEntry
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.sm) {
                TemplatePoster(entry: entry)
                    .frame(height: 104)
                    .overlay {
                        RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                            .strokeBorder(hovering ? AppTheme.Accent.primary : .clear, lineWidth: AppTheme.BorderWidth.medium)
                    }
                Text(verbatim: entry.title)
                    .font(.system(size: AppTheme.FontSize.sm, weight: AppTheme.FontWeight.medium))
                    .foregroundStyle(AppTheme.Text.primaryColor)
                    .lineLimit(1)
                Text(verbatim: entry.description)
                    .font(.system(size: AppTheme.FontSize.xs))
                    .foregroundStyle(AppTheme.Text.tertiaryColor)
                    .lineLimit(2, reservesSpace: true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(entry.description)
    }
}

/// Searchable, category-filtered grid of every template (bundled + the user's own).
struct TemplateGallery: View {
    var limit: Int? = nil
    let onPick: (TemplateEntry) -> Void
    @Bindable private var store = SkillStore.shared
    @State private var query = ""
    @State private var category: String?

    init(limit: Int? = nil, initialCategory: String? = nil, onPick: @escaping (TemplateEntry) -> Void) {
        self.limit = limit
        self.onPick = onPick
        _category = State(initialValue: initialCategory)
    }

    private var entries: [TemplateEntry] { TemplateLibrary.all(store: store) }

    private var categories: [String] {
        var seen: [String] = []
        for entry in entries where !seen.contains(entry.category) { seen.append(entry.category) }
        return seen
    }

    private var filtered: [TemplateEntry] {
        let matches = entries.filter { (category == nil || $0.category == category) && $0.matches(query) }
        return limit.map { Array(matches.prefix($0)) } ?? matches
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.md) {
            HStack(spacing: AppTheme.Spacing.smMd) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: AppTheme.Spacing.xs) {
                        chip(nil, title: L10n.string("All"))
                        ForEach(categories, id: \.self) { chip($0, title: $0) }
                    }
                }
                TextField(L10n.string("Search templates"), text: $query)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 180)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 200), spacing: AppTheme.Spacing.md)],
                      alignment: .leading, spacing: AppTheme.Spacing.lg) {
                ForEach(filtered) { entry in
                    TemplateCard(entry: entry) { onPick(entry) }
                }
            }
            if filtered.isEmpty {
                Text(L10n.string("No templates match."))
                    .font(.system(size: AppTheme.FontSize.sm))
                    .foregroundStyle(AppTheme.Text.tertiaryColor)
            }
        }
    }

    private func chip(_ value: String?, title: String) -> some View {
        Button { category = value } label: {
            Text(verbatim: title)
                .font(.system(size: AppTheme.FontSize.sm))
                .padding(.horizontal, AppTheme.Spacing.smMd)
                .padding(.vertical, AppTheme.Spacing.xs)
                .background(
                    Capsule().fill(category == value ? AppTheme.Accent.primary.opacity(0.18) : AppTheme.Background.raisedColor)
                )
                .foregroundStyle(category == value ? AppTheme.Accent.primary : AppTheme.Text.secondaryColor)
        }
        .buttonStyle(.plain)
    }
}

/// Starts a template: a new project named after it, the agent panel open, and the agent running the template.
@MainActor
enum TemplateLauncher {
    static func start(_ entry: TemplateEntry) {
        Task {
            var name = entry.title.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: " -")
            var project: VideoProject?
            for n in 1...50 {
                do {
                    project = try await AppState.shared.createProject(named: n == 1 ? name : "\(name) \(n)")
                    break
                } catch ProjectError.nameTaken {
                    continue
                } catch {
                    name = Project.defaultProjectName
                }
            }
            guard let project else { return }
            apply(entry, in: project.editorViewModel)
        }
    }

    /// Runs the agent on an open editor with the template attached.
    static func apply(_ entry: TemplateEntry, in editor: EditorViewModel, request: String? = nil) {
        editor.agentPanelVisible = true
        editor.agentService.applyTemplate(entry, request: request)
    }
}

struct TemplateGallerySheet: View {
    let onPick: (TemplateEntry) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.lg) {
            HStack {
                Text(L10n.string("Templates"))
                    .font(.system(size: AppTheme.FontSize.xl, weight: .semibold))
                Spacer()
                Button(L10n.string("Done")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            ScrollView {
                TemplateGallery { entry in
                    dismiss()
                    onPick(entry)
                }
                .padding(.bottom, AppTheme.Spacing.lg)
            }
        }
        .padding(AppTheme.Spacing.xxl)
        .frame(minWidth: 760, minHeight: 560)
    }
}

/// Home page section: a few templates and the full gallery one click away.
struct HomeTemplatesSection: View {
    @State private var showingAll = false
    @AppStorage("templatesSectionExpanded") private var isExpanded = true

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.sm) {
            HStack(spacing: AppTheme.Spacing.xs) {
                Button {
                    withAnimation(.easeInOut(duration: AppTheme.Anim.transition)) { isExpanded.toggle() }
                } label: {
                    HStack(spacing: AppTheme.Spacing.xs) {
                        Text(L10n.string("Start from a Template"))
                            .font(.system(size: AppTheme.FontSize.md, weight: AppTheme.FontWeight.regular))
                            .foregroundStyle(AppTheme.Text.primaryColor)
                        Image(systemName: "chevron.right")
                            .font(.system(size: AppTheme.FontSize.xs))
                            .foregroundStyle(AppTheme.Text.tertiaryColor)
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Spacer()
                Button(L10n.string("See All \(TemplateLibrary.all().count)")) { showingAll = true }
                    .buttonStyle(.link)
            }
            if isExpanded {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: AppTheme.Spacing.md) {
                        ForEach(featured) { entry in
                            TemplateCard(entry: entry) { TemplateLauncher.start(entry) }
                                .frame(width: 168)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, AppTheme.Spacing.xlXxl)
        .padding(.bottom, AppTheme.Spacing.xxl)
        .sheet(isPresented: $showingAll) {
            TemplateGallerySheet { TemplateLauncher.start($0) }
        }
    }

    private var featured: [TemplateEntry] {
        let picks = ["ugc-ad-problem-solution", "text-behind-subject-intro", "travel-montage-beat", "podcast-clip",
                     "kinetic-typography", "movie-trailer", "recipe-overhead", "before-after-split", "youtube-intro", "birthday-celebration"]
        let all = TemplateLibrary.all()
        return TemplateLibrary.all().filter { $0.source == .local }.prefix(3)
            + picks.compactMap { id in all.first { $0.name == id && $0.source == .manymotions } }
    }
}
