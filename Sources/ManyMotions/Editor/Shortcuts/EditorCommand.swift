import Foundation

/// Editor actions that can be bound to keys. Raw values are persisted.
enum EditorCommand: String, CaseIterable, Codable, Sendable {
    case playPause, stepBackward, stepForward, skipBackward, skipForward, goToStart, goToEnd
    case selectionTool, razorTool, trimTool, handTool
    case splitAtPlayhead, rippleTrimStart, rippleTrimEnd, trimStart, trimEnd
    case delete, rippleDelete, selectForwardOnTrack, selectForwardOnAllTracks
    case markIn, markOut, clearInOut, addMarker
    case zoomIn, zoomOut, zoomToFit

    enum Group: String, CaseIterable {
        case playback, tools, editing, marking, timeline

        var title: String {
            switch self {
            case .playback: L10n.key("Playback")
            case .tools: L10n.key("Tools")
            case .editing: L10n.key("Editing")
            case .marking: L10n.key("Marking")
            case .timeline: L10n.key("Timeline")
            }
        }
    }

    var group: Group {
        switch self {
        case .playPause, .stepBackward, .stepForward, .skipBackward, .skipForward, .goToStart, .goToEnd: .playback
        case .selectionTool, .razorTool, .trimTool, .handTool: .tools
        case .splitAtPlayhead, .rippleTrimStart, .rippleTrimEnd, .trimStart, .trimEnd,
             .delete, .rippleDelete, .selectForwardOnTrack, .selectForwardOnAllTracks: .editing
        case .markIn, .markOut, .clearInOut, .addMarker: .marking
        case .zoomIn, .zoomOut, .zoomToFit: .timeline
        }
    }

    var title: String {
        switch self {
        case .playPause: L10n.key("Play / Pause")
        case .stepBackward: L10n.key("Step Backward")
        case .stepForward: L10n.key("Step Forward")
        case .skipBackward: L10n.key("Skip Backward")
        case .skipForward: L10n.key("Skip Forward")
        case .goToStart: L10n.key("Go to Start")
        case .goToEnd: L10n.key("Go to End")
        case .selectionTool: L10n.key("Selection Tool")
        case .razorTool: L10n.key("Razor Tool")
        case .trimTool: L10n.key("Trim Tool")
        case .handTool: L10n.key("Hand Tool")
        case .splitAtPlayhead: L10n.key("Split at Playhead")
        case .rippleTrimStart: L10n.key("Ripple Trim Start to Playhead")
        case .rippleTrimEnd: L10n.key("Ripple Trim End to Playhead")
        case .trimStart: L10n.key("Trim Start to Playhead")
        case .trimEnd: L10n.key("Trim End to Playhead")
        case .delete: L10n.key("Delete")
        case .rippleDelete: L10n.key("Ripple Delete")
        case .selectForwardOnTrack: L10n.key("Select Forward on Track")
        case .selectForwardOnAllTracks: L10n.key("Select Forward on All Tracks")
        case .markIn: L10n.key("Mark In")
        case .markOut: L10n.key("Mark Out")
        case .clearInOut: L10n.key("Clear In and Out")
        case .addMarker: L10n.key("Add Marker")
        case .zoomIn: L10n.key("Zoom In")
        case .zoomOut: L10n.key("Zoom Out")
        case .zoomToFit: L10n.key("Zoom to Fit")
        }
    }
}
