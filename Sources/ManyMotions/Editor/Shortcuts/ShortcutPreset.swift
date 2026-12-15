import Foundation

/// Starting keymaps modeled on other editors' default layouts.
enum ShortcutPreset: String, CaseIterable, Codable, Sendable {
    case manyMotions = "manymotions"
    case davinciResolve = "davinci_resolve"
    case premierePro = "premiere_pro"
    case finalCutPro = "final_cut_pro"
    case capCut = "capcut"

    var title: String {
        switch self {
        case .manyMotions: L10n.key("ManyMotions")
        case .davinciResolve: L10n.key("DaVinci Resolve")
        case .premierePro: L10n.key("Premiere Pro")
        case .finalCutPro: L10n.key("Final Cut Pro")
        case .capCut: L10n.key("CapCut")
        }
    }

    var bindings: [EditorCommand: [KeyBinding]] {
        var map = Self.shared
        for (command, keys) in overrides { map[command] = keys }
        return map.filter { !$0.value.isEmpty }
    }

    /// Transport keys every layout shares.
    private static let shared: [EditorCommand: [KeyBinding]] = [
        .playPause: [KeyBinding("space")],
        .stepBackward: [KeyBinding("left")],
        .stepForward: [KeyBinding("right")],
        .skipBackward: [KeyBinding("left", .shift)],
        .skipForward: [KeyBinding("right", .shift)],
        .goToStart: [KeyBinding("home")],
        .goToEnd: [KeyBinding("end")],
        .markIn: [KeyBinding("i")],
        .markOut: [KeyBinding("o")],
        .clearInOut: [KeyBinding("x", .option)],
        .addMarker: [KeyBinding("m")],
    ]

    private var overrides: [EditorCommand: [KeyBinding]] {
        switch self {
        case .manyMotions: [
            .selectionTool: [KeyBinding("v")],
            .razorTool: [KeyBinding("c")],
            .trimTool: [KeyBinding("t")],
            .handTool: [KeyBinding("h")],
            .splitAtPlayhead: [KeyBinding("k", .command)],
            .rippleTrimStart: [KeyBinding("q")],
            .rippleTrimEnd: [KeyBinding("w")],
            .trimStart: [KeyBinding("q", .option), KeyBinding("[")],
            .trimEnd: [KeyBinding("w", .option), KeyBinding("]")],
            .delete: [KeyBinding("delete")],
            .rippleDelete: [KeyBinding("delete", .shift)],
            .selectForwardOnTrack: [KeyBinding("a")],
            .selectForwardOnAllTracks: [KeyBinding("a", .shift)],
            .zoomIn: [KeyBinding("=", .command)],
            .zoomOut: [KeyBinding("-", .command)],
            .zoomToFit: [KeyBinding("z", .shift)],
        ]
        case .davinciResolve: [
            .selectionTool: [KeyBinding("a")],
            .razorTool: [KeyBinding("b")],
            .trimTool: [KeyBinding("t")],
            .handTool: [KeyBinding("h")],
            .splitAtPlayhead: [KeyBinding("b", .command)],
            .rippleTrimStart: [KeyBinding("[", [.command, .shift])],
            .rippleTrimEnd: [KeyBinding("]", [.command, .shift])],
            .trimStart: [KeyBinding("[", .shift)],
            .trimEnd: [KeyBinding("]", .shift)],
            .delete: [KeyBinding("forwardDelete")],
            .rippleDelete: [KeyBinding("delete")],
            .selectForwardOnTrack: [KeyBinding("y", .option)],
            .selectForwardOnAllTracks: [KeyBinding("y")],
            .zoomIn: [KeyBinding("=", .command)],
            .zoomOut: [KeyBinding("-", .command)],
            .zoomToFit: [KeyBinding("z", .shift)],
        ]
        case .premierePro: [
            .selectionTool: [KeyBinding("v")],
            .razorTool: [KeyBinding("c")],
            .trimTool: [KeyBinding("b")],
            .handTool: [KeyBinding("h")],
            .splitAtPlayhead: [KeyBinding("k", .command)],
            .rippleTrimStart: [KeyBinding("q")],
            .rippleTrimEnd: [KeyBinding("w")],
            .trimStart: [KeyBinding("q", .option)],
            .trimEnd: [KeyBinding("w", .option)],
            .delete: [KeyBinding("delete")],
            .rippleDelete: [KeyBinding("delete", .shift)],
            .selectForwardOnTrack: [KeyBinding("a")],
            .selectForwardOnAllTracks: [KeyBinding("a", .shift)],
            .zoomIn: [KeyBinding("=")],
            .zoomOut: [KeyBinding("-")],
            .zoomToFit: [KeyBinding("\\")],
        ]
        case .finalCutPro: [
            .selectionTool: [KeyBinding("a")],
            .razorTool: [KeyBinding("b")],
            .trimTool: [KeyBinding("t")],
            .handTool: [KeyBinding("h")],
            .splitAtPlayhead: [KeyBinding("b", .command)],
            .rippleTrimStart: [KeyBinding("[", .option)],
            .rippleTrimEnd: [KeyBinding("]", .option)],
            .trimStart: [],
            .trimEnd: [],
            .delete: [KeyBinding("delete", .shift)],
            .rippleDelete: [KeyBinding("delete")],
            .selectForwardOnTrack: [],
            .selectForwardOnAllTracks: [],
            .zoomIn: [KeyBinding("=", .command)],
            .zoomOut: [KeyBinding("-", .command)],
            .zoomToFit: [KeyBinding("z", .shift)],
        ]
        case .capCut: [
            .selectionTool: [KeyBinding("a")],
            .razorTool: [KeyBinding("b")],
            .trimTool: [],
            .handTool: [KeyBinding("h")],
            .splitAtPlayhead: [KeyBinding("b", .command)],
            .rippleTrimStart: [KeyBinding("q")],
            .rippleTrimEnd: [KeyBinding("w")],
            .trimStart: [KeyBinding("q", .option)],
            .trimEnd: [KeyBinding("w", .option)],
            .delete: [KeyBinding("delete")],
            .rippleDelete: [KeyBinding("delete", .shift)],
            .selectForwardOnTrack: [],
            .selectForwardOnAllTracks: [],
            .zoomIn: [KeyBinding("=", .command)],
            .zoomOut: [KeyBinding("-", .command)],
            .zoomToFit: [KeyBinding("z", .shift)],
        ]
        }
    }
}
