import Foundation

/// What a click or drag in the viewer does while a mask tool is active.
enum MaskInteraction: Equatable {
    /// Hover highlights the subject under the cursor; click creates a tracked subject mask.
    case pick(clipId: String, purpose: PickPurpose)
    /// Drag paints into (or erases from) a subject mask; radius is a fraction of frame height.
    case brush(clipId: String, maskId: String, erase: Bool, radius: Double)

    enum PickPurpose: Equatable { case mask, subjectFront }

    var clipId: String {
        switch self {
        case .pick(let id, _), .brush(let id, _, _, _): id
        }
    }
}
