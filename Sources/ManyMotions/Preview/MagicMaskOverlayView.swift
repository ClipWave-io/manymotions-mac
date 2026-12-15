import AppKit
import SwiftUI

/// Viewer overlay for mask tools: hover highlights the subject under the cursor and a click masks it;
/// in brush mode a drag paints into or erases from a subject mask.
struct MagicMaskOverlayView: View {
    let interaction: MaskInteraction
    @Environment(EditorViewModel.self) private var editor

    @State private var candidates: [MagicMaskTracker.PreviewCandidate] = []
    @State private var candidateImages: [CGImage] = []
    @State private var hovered: Int?
    @State private var loading = false
    @State private var cursor: CGPoint?
    @State private var stroke: [CGPoint] = []

    var body: some View {
        GeometryReader { geometry in
            let rect = clipRect(in: geometry.size)
            ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(AppTheme.Background.clearColor)
                    .contentShape(Rectangle())
                if let hovered, candidateImages.indices.contains(hovered), let rect {
                    Image(decorative: candidateImages[hovered], scale: 1)
                        .resizable()
                        .frame(width: rect.width, height: rect.height)
                        .offset(x: rect.minX, y: rect.minY)
                        .allowsHitTesting(false)
                }
                if case .brush(_, _, let erase, let radius) = interaction, let rect {
                    let diameter = max(4, radius * 2 * rect.height)
                    Path { path in
                        guard let first = stroke.first else { return }
                        path.move(to: first)
                        for point in stroke.dropFirst() { path.addLine(to: point) }
                    }
                    .stroke(erase ? Color(AppTheme.Status.error).opacity(AppTheme.Opacity.medium) : AppTheme.Accent.timecodeColor.opacity(AppTheme.Opacity.medium),
                            style: StrokeStyle(lineWidth: diameter, lineCap: .round, lineJoin: .round))
                    .allowsHitTesting(false)
                    if let cursor {
                        Circle()
                            .stroke(AppTheme.Text.primaryColor, lineWidth: AppTheme.BorderWidth.thin)
                            .frame(width: diameter, height: diameter)
                            .position(cursor)
                            .allowsHitTesting(false)
                    }
                }
                if loading {
                    ProgressView().controlSize(.small).padding(AppTheme.Spacing.sm)
                }
            }
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    cursor = location
                    NSCursor.crosshair.set()
                    updateHover(at: location, rect: rect)
                case .ended:
                    cursor = nil
                    hovered = nil
                    NSCursor.arrow.set()
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        cursor = value.location
                        if case .brush = interaction { stroke.append(value.location) }
                    }
                    .onEnded { value in
                        defer { stroke = [] }
                        guard let rect else { NSSound.beep(); return }
                        switch interaction {
                        case .pick(let clipId, let purpose):
                            pick(at: value.location, rect: rect, clipId: clipId, purpose: purpose)
                        case .brush(let clipId, let maskId, let erase, let radius):
                            commitStroke(rect: rect, clipId: clipId, maskId: maskId, erase: erase, radius: radius)
                        }
                    }
            )
        }
        .task(id: candidateKey) { await loadCandidates() }
        .onDisappear { NSCursor.arrow.set() }
    }

    // MARK: - Geometry

    private var clip: Clip? { editor.clipFor(id: interaction.clipId) }

    /// The clip's displayed frame in view coordinates (rotation ignored).
    private func clipRect(in size: CGSize) -> CGRect? {
        guard let clip else { return nil }
        let canvas = PreviewHitTester.videoContentRect(in: size, timeline: editor.timeline)
        let t = clip.transformAt(frame: editor.currentFrame)
        let tl = t.topLeft
        return CGRect(x: canvas.minX + tl.x * canvas.width, y: canvas.minY + tl.y * canvas.height,
                      width: t.width * canvas.width, height: t.height * canvas.height)
    }

    private func normalized(_ point: CGPoint, in rect: CGRect) -> MaskPoint? {
        guard rect.width > 0, rect.height > 0 else { return nil }
        var x = (point.x - rect.minX) / rect.width
        if let clip, clip.transform.flipHorizontal { x = 1 - x }
        let y = (point.y - rect.minY) / rect.height
        guard (0...1).contains(x), (0...1).contains(y) else { return nil }
        return MaskPoint(x: x, y: y)
    }

    // MARK: - Pick

    private var candidateKey: String {
        guard case .pick = interaction, let clip, clip.contains(timelineFrame: editor.currentFrame) else { return "none" }
        let seconds = clip.sourceSeconds(atTimelineFrame: editor.currentFrame, fps: editor.timeline.fps)
        return "\(clip.mediaRef)@\(Int(seconds * 30))"
    }

    private func loadCandidates() async {
        hovered = nil
        candidates = []
        candidateImages = []
        guard case .pick = interaction, let clip, clip.contains(timelineFrame: editor.currentFrame),
              let url = editor.mediaResolver.expectedURL(for: clip.mediaRef) else { return }
        loading = true
        defer { loading = false }
        let seconds = clip.sourceSeconds(atTimelineFrame: editor.currentFrame, fps: editor.timeline.fps)
        do {
            let found = try await MagicMaskTracker.previewCandidates(sourceURL: url, isImage: clip.mediaType == .image, seconds: seconds)
            guard !Task.isCancelled else { return }
            candidates = found
            candidateImages = found.compactMap(Self.tint)
        } catch {
            Log.preview.warning("magic mask hover preview failed: \(Log.detail(error))")
        }
    }

    private func updateHover(at location: CGPoint, rect: CGRect?) {
        guard case .pick = interaction, let rect, let point = normalized(location, in: rect) else { hovered = nil; return }
        hovered = candidates.firstIndex { $0.contains(point) }
    }

    private func pick(at location: CGPoint, rect: CGRect, clipId: String, purpose: MaskInteraction.PickPurpose) {
        guard let point = normalized(location, in: rect) else { NSSound.beep(); return }
        let target = candidates.first { $0.contains(point) }?.target ?? .subject
        do {
            switch purpose {
            case .mask:
                try editor.addSubjectMask(clipId: clipId, target: target, points: [point], atFrame: editor.currentFrame)
            case .subjectFront:
                try editor.bringSubjectToFront(clipId: clipId, target: target, points: [point], atFrame: editor.currentFrame)
            }
            editor.maskInteraction = nil
        } catch {
            editor.refuseWithToast(error.localizedDescription)
        }
    }

    // MARK: - Brush

    private func commitStroke(rect: CGRect, clipId: String, maskId: String, erase: Bool, radius: Double) {
        let points = stroke.compactMap { normalized($0, in: rect) }
        guard !points.isEmpty, let clip else { return }
        let thinned = points.enumerated().filter { $0.offset % 2 == 0 || $0.offset == points.count - 1 }.map(\.element)
        let mask = MaskStroke(sourceSeconds: clip.sourceSeconds(atTimelineFrame: editor.currentFrame, fps: editor.timeline.fps),
                              points: Array(thinned.prefix(512)), radius: radius, erase: erase)
        do {
            try editor.refineSubjectMask(clipId: clipId, maskId: maskId, strokes: [mask])
        } catch {
            editor.refuseWithToast(error.localizedDescription)
        }
    }

    /// Accent-tinted coverage image for the hover highlight.
    private static func tint(_ candidate: MagicMaskTracker.PreviewCandidate) -> CGImage? {
        let w = candidate.width, h = candidate.height
        var rgba = [UInt8](repeating: 0, count: w * h * 4)
        for i in 0..<(w * h) {
            let a = UInt16(candidate.bytes[i]) * 110 / 255
            rgba[i * 4] = UInt8(UInt16(51) * a / 255)
            rgba[i * 4 + 1] = UInt8(UInt16(136) * a / 255)
            rgba[i * 4 + 2] = UInt8(a)
            rgba[i * 4 + 3] = UInt8(a)
        }
        guard let provider = CGDataProvider(data: Data(rgba) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
