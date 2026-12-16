import AppKit
import AVFoundation
import SwiftUI

/// Poster images for motion templates, decoded off the main actor and kept in a small cache.
@MainActor
final class MotionPosterCache {
    static let shared = MotionPosterCache()
    private let cache = NSCache<NSString, NSImage>()

    init() { cache.countLimit = 120 }

    func cached(_ id: String) -> NSImage? { cache.object(forKey: id as NSString) }

    func load(_ id: String) async -> NSImage? {
        if let image = cached(id) { return image }
        guard let url = MotionCatalog.posterURL(id) else { return nil }
        let data = await Task.detached(priority: .utility) { try? Data(contentsOf: url) }.value
        guard let data, let image = NSImage(data: data) else { return nil }
        cache.setObject(image, forKey: id as NSString)
        return image
    }
}

/// Loops a template's preview clip; created only while the card is hovered.
struct MotionPreviewPlayer: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> PlayerView { PlayerView(url: url) }
    func updateNSView(_ view: PlayerView, context: Context) {}
    static func dismantleNSView(_ view: PlayerView, coordinator: ()) { view.stop() }

    final class PlayerView: NSView {
        private let player = AVQueuePlayer()
        private var looper: AVPlayerLooper?

        init(url: URL) {
            super.init(frame: .zero)
            let layer = AVPlayerLayer(player: player)
            layer.videoGravity = .resizeAspectFill
            self.layer = layer
            wantsLayer = true
            player.isMuted = true
            looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
            player.play()
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        func stop() {
            player.pause()
            looper = nil
            player.removeAllItems()
        }
    }
}

struct MotionTemplateCard: View {
    let template: MotionTemplate
    let action: () -> Void
    @State private var hovering = false
    @State private var poster: NSImage?

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.sm) {
                ZStack {
                    Rectangle().fill(AppTheme.Background.raisedColor)
                    if let poster {
                        Image(nsImage: poster).resizable().scaledToFill()
                    }
                    if hovering, let url = MotionCatalog.previewURL(template.id) {
                        MotionPreviewPlayer(url: url)
                    }
                }
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                        .strokeBorder(hovering ? AppTheme.Accent.primary : AppTheme.Text.primaryColor.opacity(0.08),
                                      lineWidth: hovering ? AppTheme.BorderWidth.medium : 1)
                }
                Text(verbatim: template.title)
                    .font(.system(size: AppTheme.FontSize.md, weight: AppTheme.FontWeight.medium))
                    .foregroundStyle(AppTheme.Text.primaryColor)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(template.description)
        .task(id: template.id) { poster = await MotionPosterCache.shared.load(template.id) }
    }
}

/// Templates › <category>: use-case chips, search and a five-column grid of hover-playing previews.
struct MotionTemplatesPage: View {
    let category: String?
    var onlyIds: [String]? = nil
    var title: String? = nil
    @State private var useCase: String?
    @State private var query = ""
    @State private var picked: MotionTemplate?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: AppTheme.Spacing.lgXl, alignment: .top), count: 5)

    private var templates: [MotionTemplate] {
        let all = MotionCatalog.shared.templates
        let base = onlyIds.map { ids in ids.compactMap { id in all.first { $0.id == id } } }
            ?? all.filter { category == nil || $0.category == category }
        return base.filter { (useCase == nil || $0.tags.contains(useCase!)) && $0.matches(query) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.lg) {
            HStack(spacing: AppTheme.Spacing.sm) {
                Text(L10n.string("Templates"))
                    .foregroundStyle(category == nil && title == nil ? AppTheme.Text.primaryColor : AppTheme.Text.tertiaryColor)
                if let crumb = title ?? category {
                    Image(systemName: "chevron.right")
                        .font(.system(size: AppTheme.FontSize.xs))
                        .foregroundStyle(AppTheme.Text.tertiaryColor)
                    Text(verbatim: crumb).foregroundStyle(AppTheme.Text.primaryColor)
                }
                Spacer()
                TextField(L10n.string("Search"), text: $query)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 200)
            }
            .font(.system(size: AppTheme.FontSize.xl, weight: .regular))

            HStack(spacing: AppTheme.Spacing.xs) {
                chip(nil, L10n.string("All"))
                ForEach(MotionCatalog.shared.useCases, id: \.self) { chip($0, $0) }
            }

            ScrollView {
                LazyVGrid(columns: columns, alignment: .leading, spacing: AppTheme.Spacing.xl) {
                    ForEach(templates) { template in
                        MotionTemplateCard(template: template) { picked = template }
                    }
                }
                .padding(.bottom, AppTheme.Spacing.xxl)
                if templates.isEmpty {
                    Text(L10n.string("No templates match."))
                        .font(.system(size: AppTheme.FontSize.sm))
                        .foregroundStyle(AppTheme.Text.tertiaryColor)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(.horizontal, AppTheme.Spacing.xlXxl)
        .padding(.top, AppTheme.Spacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .sheet(item: $picked) { MotionTemplateSheet(template: $0) }
    }

    private func chip(_ value: String?, _ label: String) -> some View {
        Button { useCase = value } label: {
            Text(verbatim: label)
                .font(.system(size: AppTheme.FontSize.sm))
                .padding(.horizontal, AppTheme.Spacing.mdLg)
                .padding(.vertical, AppTheme.Spacing.xs)
                .background(Capsule().fill(useCase == value ? AppTheme.Text.primaryColor : AppTheme.Background.raisedColor))
                .foregroundStyle(useCase == value ? AppTheme.Background.baseColor : AppTheme.Text.secondaryColor)
        }
        .buttonStyle(.plain)
    }
}
