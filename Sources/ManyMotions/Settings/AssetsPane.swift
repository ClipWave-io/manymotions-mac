import AppKit
import SwiftUI

/// Settings › Assets: the folders that make up the shared Assets library.
struct AssetsPane: View {
    @Bindable private var library = AssetLibrary.shared

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.xxl) {
            SettingsSection(title: L10n.string("Assets Library")) {
                VStack(alignment: .leading, spacing: AppTheme.Spacing.md) {
                    Text(L10n.string("Logos, music, references, and documents you reuse across projects. Each location is a folder on this Mac, including synced Drive, Dropbox, or network folders. The agent reads and organizes them with get_assets and manage_assets."))
                        .font(.system(size: AppTheme.FontSize.sm))
                        .foregroundStyle(AppTheme.Text.tertiaryColor)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(library.locations, id: \.path) { location in
                        row(location)
                    }
                    Button(L10n.string("Add Folder…"), systemImage: "plus") { addFolder() }
                }
            }
        }
        .onAppear { library.ensureMyAssets() }
    }

    private func row(_ location: AssetLibrary.Location) -> some View {
        HStack(spacing: AppTheme.Spacing.md) {
            Image(systemName: location.path == library.myAssets.path ? "star.square" : "folder")
                .foregroundStyle(AppTheme.Text.secondaryColor)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: location.name)
                    .font(.system(size: AppTheme.FontSize.md))
                    .foregroundStyle(AppTheme.Text.primaryColor)
                Text(verbatim: location.path)
                    .font(.system(size: AppTheme.FontSize.xs).monospaced())
                    .foregroundStyle(AppTheme.Text.tertiaryColor)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            Button(L10n.string("Show in Finder")) { NSWorkspace.shared.open(location.url) }
                .buttonStyle(.link)
            if location.path != library.myAssets.path {
                Button(L10n.string("Remove")) { library.removeLocation(path: location.path) }
                    .buttonStyle(.link)
            }
        }
    }

    private func addFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = L10n.string("Add")
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            library.addLocation(url)
        }
    }
}
