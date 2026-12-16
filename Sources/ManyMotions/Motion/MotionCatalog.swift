import Foundation

/// A parameter value of a motion template: text, number, switch, or list of strings.
enum MotionValue: Codable, Hashable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case list([String])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(Double.self) { self = .number(value) }
        else if let value = try? container.decode(String.self) { self = .string(value) }
        else { self = .list(try container.decode([String].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .list(let value): try container.encode(value)
        }
    }

    var json: Any {
        switch self {
        case .string(let value): value
        case .number(let value): value
        case .bool(let value): value
        case .list(let value): value
        }
    }

    /// Converts a JSON value from a tool call, keeping the kind of the default it replaces.
    static func from(_ raw: Any, like template: MotionValue?) -> MotionValue? {
        switch (raw, template) {
        case (let value as Bool, _): return .bool(value)
        case (let value as NSNumber, _): return .number(value.doubleValue)
        case (let value as String, .number?): return Double(value).map(MotionValue.number)
        case (let value as String, .list?): return .list(value.split(separator: "\n").map(String.init))
        case (let value as String, _): return .string(value)
        case (let value as [Any], _): return .list(value.map { "\($0)" })
        default: return nil
        }
    }
}

/// How a template lands on the timeline.
enum MotionKind: String, Codable, Sendable {
    /// Full-frame graphic on its own ground (rendered opaque unless `transparent` is set).
    case full
    /// Overlay with an alpha channel, meant to sit above footage.
    case overlay
    /// Full-frame layout built around the user's clip(s).
    case slot
}

struct MotionTemplate: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let component: String
    let title: String
    let category: String
    let tags: [String]
    let kind: MotionKind
    let seconds: Double
    let description: String
    let fields: [String]
    let props: [String: MotionValue]
    var slots: Int?
    var optionalSlot: Bool?

    var slotCount: Int { slots ?? 0 }
    var needsClip: Bool { kind == .slot }

    func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return true }
        return ([title, id, description, category] + tags).contains { $0.lowercased().contains(q) }
    }
}

/// The motion-graphics template catalogue (`motion/src/catalog.json`, copied into the bundle with previews).
struct MotionCatalog: Codable, Sendable {
    static let categories = ["Motion", "Layout", "Title", "Transition", "Effects"]
    static let aspects = ["16:9", "9:16", "1:1"]

    let version: Int
    let defaults: [String: MotionValue]
    let useCases: [String]
    let templates: [MotionTemplate]

    nonisolated static var root: URL? {
        if let override = ProcessInfo.processInfo.environment["MANYMOTIONS_MOTION_TEMPLATES_DIR"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        return BundledResource.url("MotionTemplates")
    }

    nonisolated static let shared: MotionCatalog = {
        guard let url = root?.appendingPathComponent("catalog.json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(MotionCatalog.self, from: data)
        else { return MotionCatalog(version: 0, defaults: [:], useCases: [], templates: []) }
        return catalog
    }()

    func template(_ id: String) -> MotionTemplate? { templates.first { $0.id == id } }

    static func previewURL(_ id: String) -> URL? { root?.appendingPathComponent("previews/\(id).mp4") }
    static func posterURL(_ id: String) -> URL? { root?.appendingPathComponent("posters/\(id).jpg") }

    /// The template's defaults merged with `overrides`; unknown keys are refused by the caller.
    func resolvedProps(_ template: MotionTemplate, overrides: [String: MotionValue]) -> [String: MotionValue] {
        var props = defaults
        props["seconds"] = .number(template.seconds)
        props["transparent"] = .bool(template.kind == .overlay)
        for (key, value) in template.props { props[key] = value }
        for (key, value) in overrides { props[key] = value }
        return props
    }
}
