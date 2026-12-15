import AppKit
import Foundation

/// The user's Assets library, shared across projects. Each location is an ordinary folder on disk
/// (a Mac folder, or a synced Drive / Dropbox / network folder); an asset's id is its absolute file path.
@Observable
@MainActor
final class AssetLibrary {
    struct Location: Codable, Hashable, Sendable {
        let name: String
        let path: String
        var url: URL { URL(fileURLWithPath: path, isDirectory: true) }
    }

    struct Item: Sendable {
        let url: URL
        let kind: String
        let size: Int
        let modified: Date?
    }

    enum Conflict: String { case keepBoth, replace }

    static let shared = AssetLibrary()
    static let pageSize = 100
    static let myAssetsName = "My Assets"
    private static let locationsKey = "assetLocations"

    let myAssets: URL
    private let defaults: UserDefaults
    private(set) var extraLocations: [Location]

    nonisolated static var defaultRoot: URL {
        if let override = ProcessInfo.processInfo.environment["MANYMOTIONS_ASSETS_DIR"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Movies/ManyMotions/Assets", isDirectory: true)
    }

    init(myAssets: URL = AssetLibrary.defaultRoot, defaults: UserDefaults = .standard) {
        self.myAssets = myAssets.standardizedFileURL
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.locationsKey),
           let saved = try? JSONDecoder().decode([Location].self, from: data) {
            extraLocations = saved
        } else {
            extraLocations = []
        }
    }

    var locations: [Location] {
        [Location(name: Self.myAssetsName, path: myAssets.path)] + extraLocations
    }

    func addLocation(_ url: URL) {
        let path = url.standardizedFileURL.path
        guard !locations.contains(where: { $0.path == path }) else { return }
        extraLocations.append(Location(name: url.lastPathComponent, path: path))
        persist()
    }

    func removeLocation(path: String) {
        extraLocations.removeAll { $0.path == path }
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(extraLocations) { defaults.set(data, forKey: Self.locationsKey) }
    }

    func ensureMyAssets() {
        try? FileManager.default.createDirectory(at: myAssets, withIntermediateDirectories: true)
    }

    /// The location containing `url` (or equal to it).
    func location(containing url: URL) -> Location? {
        let path = url.standardizedFileURL.path
        return locations
            .filter { path == $0.path || path.hasPrefix($0.path + "/") }
            .max { $0.path.count < $1.path.count }
    }

    // MARK: - Reading

    nonisolated static func kind(of url: URL) -> String {
        switch ClipType(fileExtension: url.pathExtension.lowercased()) {
        case .video?: "video"
        case .image?: "image"
        case .audio?: "audio"
        default: "document"
        }
    }

    /// Direct files and subfolders of a folder, hidden items skipped, files in name order.
    nonisolated static func contents(of folder: URL) -> (files: [Item], folders: [URL]) {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]
        )) ?? []
        var files: [Item] = []
        var folders: [URL] = []
        for url in urls {
            let values = try? url.resourceValues(forKeys: Set(keys))
            if values?.isSymbolicLink == true { continue }
            if values?.isDirectory == true {
                folders.append(url)
            } else {
                files.append(Item(url: url, kind: kind(of: url), size: values?.fileSize ?? 0, modified: values?.contentModificationDate))
            }
        }
        files.sort { $0.url.lastPathComponent.localizedStandardCompare($1.url.lastPathComponent) == .orderedAscending }
        folders.sort { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        return (files, folders)
    }

    // MARK: - Changes

    enum AssetError: LocalizedError {
        case message(String)
        var errorDescription: String? { if case .message(let text) = self { return text }; return nil }
    }

    /// Copies a file into a folder inside a location. Returns the new file.
    @discardableResult
    func add(file: URL, into folder: URL?, name: String?, onConflict: Conflict) throws -> URL {
        let values = try? file.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard FileManager.default.fileExists(atPath: file.path) else { throw AssetError.message("No file at \(file.path).") }
        guard values?.isDirectory != true, values?.isSymbolicLink != true else {
            throw AssetError.message("\(file.lastPathComponent): folders and symbolic links can't be added.")
        }
        let destinationFolder = try folderInsideLocation(folder ?? myAssets)
        try FileManager.default.createDirectory(at: destinationFolder, withIntermediateDirectories: true)
        let fileName = try Self.fileName(name, keepingExtensionOf: file)
        let target = try resolveConflict(destinationFolder.appendingPathComponent(fileName), onConflict: onConflict)
        try FileManager.default.copyItem(at: file, to: target)
        return target
    }

    func move(asset: URL, into folder: URL, onConflict: Conflict) throws -> URL {
        let source = try existingAsset(asset)
        guard let own = location(containing: source) else { throw AssetError.message("\(asset.path) isn't in Assets.") }
        let destinationFolder = try folderInsideLocation(folder)
        guard location(containing: destinationFolder)?.path == own.path else {
            throw AssetError.message("moves stay inside the asset's own location (\(own.name)).")
        }
        try FileManager.default.createDirectory(at: destinationFolder, withIntermediateDirectories: true)
        let target = destinationFolder.appendingPathComponent(source.lastPathComponent)
        guard target.standardizedFileURL.path != source.standardizedFileURL.path else { return source }
        let resolved = try resolveConflict(target, onConflict: onConflict)
        try FileManager.default.moveItem(at: source, to: resolved)
        relinkOpenProjects(from: source, to: resolved)
        return resolved
    }

    func rename(asset: URL, to name: String) throws -> URL {
        let source = try existingAsset(asset)
        let fileName = try Self.fileName(name, keepingExtensionOf: source)
        let target = source.deletingLastPathComponent().appendingPathComponent(fileName)
        guard target.path != source.path else { return source }
        guard !FileManager.default.fileExists(atPath: target.path) else {
            throw AssetError.message("\(fileName) already exists in that folder; renames never replace.")
        }
        try FileManager.default.moveItem(at: source, to: target)
        relinkOpenProjects(from: source, to: target)
        return target
    }

    func trash(asset: URL) throws {
        let source = try existingAsset(asset)
        try FileManager.default.trashItem(at: source, resultingItemURL: nil)
    }

    private func existingAsset(_ url: URL) throws -> URL {
        let url = url.standardizedFileURL
        guard let own = location(containing: url), url.path != own.path else {
            throw AssetError.message("\(url.path) isn't an asset in any Assets location (see get_assets).")
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), !isDirectory.boolValue else {
            throw AssetError.message("No asset file at \(url.path).")
        }
        return url
    }

    private func folderInsideLocation(_ folder: URL) throws -> URL {
        let folder = folder.standardizedFileURL
        guard location(containing: folder) != nil else {
            throw AssetError.message("\(folder.path) isn't inside an Assets location (see get_assets).")
        }
        return folder
    }

    private func resolveConflict(_ target: URL, onConflict: Conflict) throws -> URL {
        guard FileManager.default.fileExists(atPath: target.path) else { return target }
        switch onConflict {
        case .replace:
            try FileManager.default.trashItem(at: target, resultingItemURL: nil)
            return target
        case .keepBoth:
            let base = target.deletingPathExtension().lastPathComponent
            let ext = target.pathExtension
            var n = 2
            while true {
                let candidate = target.deletingLastPathComponent()
                    .appendingPathComponent(ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)")
                if !FileManager.default.fileExists(atPath: candidate.path) { return candidate }
                n += 1
            }
        }
    }

    /// A name without a path; the source's extension is kept.
    nonisolated static func fileName(_ requested: String?, keepingExtensionOf source: URL) throws -> String {
        let ext = source.pathExtension
        guard let requested = requested?.trimmingCharacters(in: .whitespacesAndNewlines), !requested.isEmpty else {
            return source.lastPathComponent
        }
        guard !requested.contains("/"), !requested.contains(":"), requested != ".", requested != ".." else {
            throw AssetError.message("name must not contain a path: '\(requested)'.")
        }
        let stem = ext.isEmpty || !requested.lowercased().hasSuffix("." + ext.lowercased())
            ? requested : String(requested.dropLast(ext.count + 1))
        return ext.isEmpty ? stem : "\(stem).\(ext)"
    }

    /// Open projects that reference a moved or renamed asset follow it to the new path.
    private func relinkOpenProjects(from old: URL, to new: URL) {
        for project in AppState.shared.openProjects {
            let editor = project.editorViewModel
            for media in editor.mediaAssets where media.url.standardizedFileURL.path == old.standardizedFileURL.path {
                editor.relinkAsset(id: media.id, to: new)
            }
        }
    }

    func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
