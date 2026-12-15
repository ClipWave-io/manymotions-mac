import Foundation

/// Where a template comes from. The app shows skills as templates; tools keep the `skill` naming.
enum TemplateSource: String, CaseIterable, Sendable, Codable {
    /// Bundled templates written by ManyMotions.
    case manymotions
    /// Bundled Apache-2.0 skills from palmier-skills (unmodified copies, see Templates/palmier/NOTICE).
    case palmier
    /// The user's own templates in `~/.manymotions/skills/`.
    case local

    /// Lookup order when an id exists in more than one source: the user's own copy wins.
    static let precedence: [TemplateSource] = [.local, .manymotions, .palmier]
}

/// One template (skill): a folder with a SKILL.md and optional files such as a poster or assets.
struct TemplateEntry: Identifiable, Hashable, Sendable {
    let name: String
    let source: TemplateSource
    let title: String
    let description: String
    let tags: [String]
    let category: String
    let aspect: String?
    let duration: String?
    let symbol: String
    let tints: [String]
    let folder: URL

    var id: String { key }
    var key: String { "\(source.rawValue)/\(name)" }
    var ref: String { "skill:\(key)" }
    var skillFile: URL { folder.appendingPathComponent("SKILL.md") }

    var posterURL: URL? {
        ["poster.jpg", "poster.png", "preview.jpg", "preview.png", "assets/poster.jpg", "assets/poster.png"]
            .map { folder.appendingPathComponent($0) }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return true }
        return ([title, name, description, category] + tags).contains { $0.lowercased().contains(q) }
    }
}

/// Reads bundled and user templates. Bundled ones are scanned once; local ones follow `SkillStore`.
enum TemplateLibrary {
    static let localCategory = "My Templates"

    nonisolated static var bundledRoot: URL? {
        if let override = ProcessInfo.processInfo.environment["MANYMOTIONS_TEMPLATES_DIR"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        return BundledResource.url("Templates")
    }

    nonisolated static let bundled: [TemplateEntry] = {
        guard let root = bundledRoot else { return [] }
        return scanBundled(root: root)
    }()

    nonisolated static func scanBundled(root: URL) -> [TemplateEntry] {
        var entries: [TemplateEntry] = []
        for source in [TemplateSource.manymotions, .palmier] {
            let directory = root.appendingPathComponent(source.rawValue, isDirectory: true)
            let meta = loadMeta(directory.appendingPathComponent("meta.json"))
            let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
            for name in names.sorted() where !name.hasPrefix(".") {
                let folder = directory.appendingPathComponent(name, isDirectory: true)
                guard let text = try? String(contentsOf: folder.appendingPathComponent("SKILL.md"), encoding: .utf8),
                      let entry = entry(text: text, name: name, source: source, folder: folder, meta: meta[name])
                else { continue }
                entries.append(entry)
            }
        }
        return entries
    }

    private struct Meta: Decodable {
        let title: String
        let category: String
        let tags: [String]
        let symbol: String
        let tint: [String]
    }

    nonisolated private static func loadMeta(_ url: URL) -> [String: Meta] {
        guard let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: Meta].self, from: data)) ?? [:]
    }

    nonisolated private static func entry(text: String, name: String, source: TemplateSource, folder: URL, meta: Meta?) -> TemplateEntry? {
        guard let required = SkillFrontmatter.requiredFields(text) else { return nil }
        let fields = SkillFrontmatter.parse(text).fields
        let tags = meta?.tags ?? list(fields["tags"])
        return TemplateEntry(
            name: name,
            source: source,
            title: meta?.title ?? fields["title"] ?? displayTitle(required.name),
            description: required.description,
            tags: tags.map { $0.lowercased() },
            category: meta?.category ?? fields["category"] ?? (source == .local ? localCategory : "Other"),
            aspect: fields["aspect"],
            duration: fields["duration"],
            symbol: meta?.symbol ?? fields["symbol"] ?? "sparkles.rectangle.stack",
            tints: meta?.tint ?? list(fields["tint"]),
            folder: folder
        )
    }

    /// "a, b" or "[a, b]" → ["a", "b"].
    nonisolated static func list(_ raw: String?) -> [String] {
        guard var raw else { return [] }
        raw = raw.trimmingCharacters(in: CharacterSet(charactersIn: "[] "))
        return raw.split(separator: ",")
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " \"'")) }
            .filter { !$0.isEmpty }
    }

    nonisolated static func displayTitle(_ name: String) -> String {
        name.split(separator: "-").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
    }

    // MARK: - Local templates

    @MainActor private static var localCache: [String: TemplateEntry] = [:]

    @MainActor
    static func local(store: SkillStore = .shared) -> [TemplateEntry] {
        store.skills.compactMap { skill in
            let cacheKey = "\(store.storageURL.path)|\(skill.id)|\(store.contentSHA(for: skill.id) ?? "")"
            if let cached = localCache[cacheKey] { return cached }
            guard let text = try? String(contentsOf: skill.path, encoding: .utf8),
                  let entry = entry(text: text, name: skill.id, source: .local,
                                    folder: skill.path.deletingLastPathComponent(), meta: nil)
            else { return nil }
            localCache[cacheKey] = entry
            return entry
        }
    }

    /// Unmodified community installs of a skill that is already bundled are shown once, as the bundled copy.
    @MainActor
    static func all(store: SkillStore = .shared) -> [TemplateEntry] {
        let bundledPalmier = Set(bundled.filter { $0.source == .palmier }.map(\.name))
        let local = local(store: store).filter { entry in
            !(bundledPalmier.contains(entry.name) && store.origin(for: entry.name) == .community)
        }
        return local + bundled
    }

    // MARK: - Lookup

    /// Accepts `name`, `source/name`, or `skill:source/name`. Ambiguous names resolve by `TemplateSource.precedence`.
    @MainActor
    static func find(_ raw: String, source: TemplateSource? = nil, store: SkillStore = .shared) -> TemplateEntry? {
        var id = raw.hasPrefix("skill:") ? String(raw.dropFirst("skill:".count)) : raw
        var source = source
        if let slash = id.firstIndex(of: "/"), let prefix = TemplateSource(rawValue: String(id[..<slash])) {
            source = source ?? prefix
            id = String(id[id.index(after: slash)...])
        }
        let candidates = all(store: store).filter { $0.name == id && (source == nil || $0.source == source) }
        return TemplateSource.precedence.lazy.compactMap { s in candidates.first { $0.source == s } }.first
    }

    @MainActor
    static func sources(of name: String, store: SkillStore = .shared) -> [TemplateSource] {
        all(store: store).filter { $0.name == name }.map(\.source)
    }

    /// The Markdown recipe without frontmatter.
    nonisolated static func instructions(for entry: TemplateEntry) -> String {
        guard let text = try? String(contentsOf: entry.skillFile, encoding: .utf8) else { return "" }
        return SkillFrontmatter.parse(text).body
    }

    /// The get_skills(id) result for a template (without cross-source notes).
    nonisolated static func detail(_ entry: TemplateEntry) -> [String: Any] {
        var payload: [String: Any] = [
            "id": entry.name, "source": entry.source.rawValue, "ref": entry.ref,
            "title": entry.title, "description": entry.description, "category": entry.category,
            "folder": entry.folder.path,
            "instructions": instructions(for: entry),
        ]
        if !entry.tags.isEmpty { payload["tags"] = entry.tags }
        var starter: [String: Any] = [:]
        if let aspect = entry.aspect { starter["aspect"] = aspect }
        if let duration = entry.duration { starter["duration"] = duration }
        if !starter.isEmpty { payload["starter"] = starter }
        let files = files(in: entry).map { file -> [String: Any] in
            ["path": file.path, "type": fileKind(file.url), "ref": "\(entry.ref)/\(file.path)"]
        }
        if !files.isEmpty { payload["files"] = files }
        return payload
    }

    /// Context sent with a message that has a template attached.
    nonisolated static func attachmentHint(_ entry: TemplateEntry) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: detail(entry), options: [.sortedKeys])) ?? Data()
        let json = String(data: data, encoding: .utf8) ?? "{}"
        return "Template attached to this message: \(entry.title) (\(entry.ref)). Use it for this request; its get_skills result is: \(json)"
    }

    /// Files in a template folder other than SKILL.md, as paths relative to the folder.
    nonisolated static func files(in entry: TemplateEntry) -> [(path: String, url: URL)] {
        let root = entry.folder.standardizedFileURL
        guard let enumerator = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]
        ) else { return [] }
        var files: [(String, URL)] = []
        for case let url as URL in enumerator {
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
            let relative = String(url.standardizedFileURL.path.dropFirst(root.path.count + 1))
            guard relative != "SKILL.md" else { continue }
            files.append((relative, url))
        }
        return files.sorted { $0.0 < $1.0 }
    }

    /// Resolves a path inside a template folder, refusing anything that escapes it.
    nonisolated static func file(_ relative: String, in entry: TemplateEntry) -> URL? {
        let root = entry.folder.standardizedFileURL
        let url = root.appendingPathComponent(relative).standardizedFileURL
        guard url.path.hasPrefix(root.path + "/"), FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    /// Resolves `skill:<source>/<name>/<path>` (or the older `skill:<name>/<path>`) to a file and its template.
    @MainActor
    static func resolveFileRef(_ ref: String, store: SkillStore = .shared) -> (entry: TemplateEntry, url: URL)? {
        guard ref.hasPrefix("skill:") else { return nil }
        let parts = ref.dropFirst("skill:".count).split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        if parts.count >= 3, let source = TemplateSource(rawValue: parts[0]),
           let entry = find(parts[1], source: source, store: store),
           let url = file(parts[2...].joined(separator: "/"), in: entry) {
            return (entry, url)
        }
        if parts.count >= 2, let entry = find(parts[0], store: store),
           let url = file(parts[1...].joined(separator: "/"), in: entry) {
            return (entry, url)
        }
        return nil
    }

    nonisolated static func fileKind(_ url: URL) -> String {
        switch ClipType(fileExtension: url.pathExtension.lowercased()) {
        case .video?: "video"
        case .image?: "image"
        case .audio?: "audio"
        default: "text"
        }
    }

    /// Valid template folder name: lowercase letters, digits, single hyphens, at most 64 characters.
    nonisolated static func isValidName(_ name: String) -> Bool {
        guard (1...64).contains(name.count) else { return false }
        return name.range(of: #"^[a-z0-9]+(-[a-z0-9]+)*$"#, options: .regularExpression) != nil
    }

    nonisolated static func slug(_ text: String) -> String {
        let lowered = text.lowercased().folding(options: .diacriticInsensitive, locale: nil)
        let mapped = lowered.map { $0.isLetter || $0.isNumber ? String($0) : "-" }.joined()
        let collapsed = mapped.split(separator: "-").joined(separator: "-")
        return String(collapsed.prefix(64)).trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }
}
