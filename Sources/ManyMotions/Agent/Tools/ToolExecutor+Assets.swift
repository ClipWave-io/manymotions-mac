import Foundation

/// get_assets / manage_assets: the Assets library shared across projects.
extension ToolExecutor {
    func getAssets(_ args: [String: Any]) throws -> ToolResult {
        try validateUnknownKeys(args, allowed: ["folder", "offset"], path: "get_assets")
        let library = assetLibrary
        if args["offset"] != nil, args["folder"] == nil { throw ToolError("get_assets.offset needs folder.") }
        guard let folderPath = args.string("folder") else {
            library.ensureMyAssets()
            let locations: [[String: Any]] = library.locations.map { location in
                let reachable = FileManager.default.fileExists(atPath: location.path)
                var row: [String: Any] = ["name": location.name, "path": location.path, "available": reachable]
                if reachable {
                    let contents = AssetLibrary.contents(of: location.url)
                    row["assetCount"] = contents.files.count
                    row["folders"] = contents.folders.map(\.path)
                    row["assets"] = contents.files.prefix(20).map(Self.assetRow)
                    if contents.files.count > 20 { row["more"] = "List the rest with get_assets folder: \(location.path)." }
                }
                return row
            }
            return .ok(Self.jsonString([
                "locations": locations,
                "note": "An asset's id is its absolute path. Pass image, video, or audio ids to inspect_media asset or import_media source.asset; documents are read with file tools.",
            ]) ?? "{}")
        }
        let folder = URL(fileURLWithPath: folderPath, isDirectory: true).standardizedFileURL
        guard let location = library.location(containing: folder) else {
            throw ToolError("get_assets.folder: \(folderPath) isn't inside an Assets location. Call get_assets without folder for the locations.")
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw ToolError("get_assets.folder: no folder at \(folderPath).")
        }
        let offset = args.int("offset") ?? 0
        guard offset >= 0 else { throw ToolError("get_assets.offset: must be 0 or more.") }
        let contents = AssetLibrary.contents(of: folder)
        let page = contents.files.dropFirst(offset).prefix(AssetLibrary.pageSize)
        var payload: [String: Any] = [
            "folder": folder.path,
            "location": location.name,
            "folders": contents.folders.map(\.path),
            "assets": page.map(Self.assetRow),
            "total": contents.files.count,
            "offset": offset,
        ]
        if offset + page.count < contents.files.count { payload["nextOffset"] = offset + page.count }
        return .ok(Self.jsonString(payload) ?? "{}")
    }

    nonisolated static func assetRow(_ item: AssetLibrary.Item) -> [String: Any] {
        var row: [String: Any] = [
            "id": item.url.path, "name": item.url.lastPathComponent, "type": item.kind, "sizeBytes": item.size,
        ]
        if let modified = item.modified { row["modified"] = ISO8601DateFormatter().string(from: modified) }
        return row
    }

    func manageAssets(_ args: [String: Any], editor: EditorViewModel?) throws -> ToolResult {
        try validateUnknownKeys(args, allowed: ["add", "moves", "renames", "deletes", "onConflict"], path: "manage_assets")
        let library = assetLibrary
        let conflict: AssetLibrary.Conflict
        if let raw = args.string("onConflict") {
            guard let value = AssetLibrary.Conflict(rawValue: raw) else {
                throw ToolError("manage_assets.onConflict: expected keepBoth or replace.")
            }
            conflict = value
        } else {
            conflict = .keepBoth
        }
        let adds = args["add"] as? [[String: Any]] ?? []
        let moves = args["moves"] as? [[String: Any]] ?? []
        let renames = args["renames"] as? [[String: Any]] ?? []
        let deletes = try (args["deletes"] as? [Any] ?? []).map { raw -> String in
            guard let id = raw as? String else { throw ToolError("manage_assets.deletes: expected asset ids.") }
            return id
        }
        guard !(adds.isEmpty && moves.isEmpty && renames.isEmpty && deletes.isEmpty) else {
            throw ToolError("manage_assets: pass at least one of add, moves, renames, or deletes.")
        }

        // Validate every entry before changing anything.
        var addSources: [(URL, URL?, String?)] = []
        for (i, item) in adds.enumerated() {
            try validateUnknownKeys(item, allowed: ["mediaRef", "path", "into", "name"], path: "manage_assets.add[\(i)]")
            let mediaRef = item.string("mediaRef")
            let path = item.string("path")
            guard (mediaRef == nil) != (path == nil) else {
                throw ToolError("manage_assets.add[\(i)]: set exactly one of mediaRef or path.")
            }
            var source: URL
            var name = item.string("name")
            if let mediaRef {
                guard let editor else { throw ToolError("manage_assets.add[\(i)].mediaRef needs an open project.") }
                let media = try asset(mediaRef, editor: editor)
                guard [.video, .image, .audio].contains(media.type), !media.isGenerating else {
                    throw ToolError("manage_assets.add[\(i)]: \(mediaRef) must be ready image, video, or audio media.")
                }
                source = media.url
                if name == nil {
                    let stem = (media.name as NSString).deletingPathExtension
                    name = stem.isEmpty ? nil : stem
                }
            } else {
                source = URL(fileURLWithPath: path!)
                guard source.path.hasPrefix("/") else { throw ToolError("manage_assets.add[\(i)].path: expected an absolute path.") }
            }
            source = source.standardizedFileURL
            addSources.append((source, item.string("into").map { URL(fileURLWithPath: $0, isDirectory: true) }, name))
        }
        for (i, item) in moves.enumerated() where item.string("asset") == nil || item.string("into") == nil {
            throw ToolError("manage_assets.moves[\(i)]: asset and into are required.")
        }
        for (i, item) in renames.enumerated() where item.string("asset") == nil || item.string("name") == nil {
            throw ToolError("manage_assets.renames[\(i)]: asset and name are required.")
        }

        var results: [String: Any] = [:]
        var failures: [String] = []
        func attempt<T>(_ label: String, _ body: () throws -> T) -> T? {
            do { return try body() } catch {
                failures.append("\(label): \(error.localizedDescription)")
                return nil
            }
        }
        let added: [[String: Any]] = addSources.enumerated().compactMap { i, entry in
            attempt("add[\(i)]") {
                let url = try library.add(file: entry.0, into: entry.1, name: entry.2, onConflict: conflict)
                return ["id": url.path, "name": url.lastPathComponent, "type": AssetLibrary.kind(of: url)]
            }
        }
        let moved: [[String: Any]] = moves.enumerated().compactMap { i, item in
            attempt("moves[\(i)]") {
                let url = try library.move(asset: URL(fileURLWithPath: item.string("asset")!),
                                           into: URL(fileURLWithPath: item.string("into")!, isDirectory: true),
                                           onConflict: conflict)
                return ["from": item.string("asset")!, "id": url.path]
            }
        }
        let renamed: [[String: Any]] = renames.enumerated().compactMap { i, item in
            attempt("renames[\(i)]") {
                let url = try library.rename(asset: URL(fileURLWithPath: item.string("asset")!), to: item.string("name")!)
                return ["from": item.string("asset")!, "id": url.path]
            }
        }
        let deleted: [String] = deletes.enumerated().compactMap { i, id in
            attempt("deletes[\(i)]") {
                try library.trash(asset: URL(fileURLWithPath: id))
                return id
            }
        }
        if !added.isEmpty { results["added"] = added }
        if !moved.isEmpty { results["moved"] = moved }
        if !renamed.isEmpty { results["renamed"] = renamed }
        if !deleted.isEmpty { results["trashed"] = deleted }
        if !failures.isEmpty { results["failed"] = failures }
        let json = Self.jsonString(results) ?? "{}"
        return failures.isEmpty ? .ok(json) : (results.count == 1 ? .error(json) : .ok(json))
    }

    /// An Assets file as an inspectable, not-imported media asset.
    func assetFromLibrary(_ id: String, path: String) throws -> MediaAsset {
        let url = URL(fileURLWithPath: id).standardizedFileURL
        guard assetLibrary.location(containing: url) != nil else {
            throw ToolError("\(path): \(id) isn't in an Assets location (see get_assets).")
        }
        guard FileManager.default.fileExists(atPath: url.path) else { throw ToolError("\(path): no file at \(id).") }
        guard let type = ClipType(fileExtension: url.pathExtension.lowercased()), [.video, .image, .audio].contains(type) else {
            throw ToolError("\(path): \(url.lastPathComponent) is a document; read it with file tools instead.")
        }
        return MediaAsset(id: id, url: url, type: type, name: url.lastPathComponent, duration: 0)
    }
}
