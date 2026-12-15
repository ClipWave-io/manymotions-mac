import SwiftUI

/// Speed curve editor: drag points to change speed (vertical, log scale) and timing (horizontal).
/// Double-click adds a point; the selected interior point can be removed. Commits on release.
struct SpeedRampEditor: View {
    let ramp: SpeedRamp
    let onCommit: (SpeedRamp) -> Void

    @State private var draft: [SpeedRamp.Point]?
    @State private var dragIndex: Int?
    @State private var selectedIndex: Int?

    private var points: [SpeedRamp.Point] { draft ?? ramp.points }
    private static let logRange = log(SpeedRamp.speedRange.lowerBound)...log(SpeedRamp.speedRange.upperBound)

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.xs) {
            GeometryReader { geo in
                let size = geo.size
                ZStack {
                    RoundedRectangle(cornerRadius: AppTheme.Radius.sm)
                        .fill(AppTheme.Interaction.fill(AppTheme.Opacity.subtle))
                    Path { path in
                        let y = Self.y(forSpeed: 1, height: size.height)
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: size.width, y: y))
                    }
                    .stroke(AppTheme.Text.mutedColor, style: StrokeStyle(lineWidth: AppTheme.BorderWidth.thin, dash: [3, 3]))
                    Path { path in
                        for (i, p) in points.enumerated() {
                            let pt = Self.location(of: p, in: size)
                            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                        }
                    }
                    .stroke(AppTheme.Accent.primary, lineWidth: AppTheme.BorderWidth.medium)
                    ForEach(Array(points.enumerated()), id: \.offset) { index, point in
                        Circle()
                            .fill(index == selectedIndex ? AppTheme.Accent.primary : AppTheme.Text.primaryColor)
                            .frame(width: AppTheme.Curve.pointDiameter, height: AppTheme.Curve.pointDiameter)
                            .position(Self.location(of: point, in: size))
                    }
                }
                .contentShape(Rectangle())
                .gesture(dragGesture(size: size))
                .simultaneousGesture(
                    SpatialTapGesture(count: 2).onEnded { value in addPoint(at: value.location, size: size) }
                )
            }
            .frame(height: AppTheme.Curve.speedRampHeight)

            HStack(spacing: AppTheme.Spacing.sm) {
                if let index = selectedIndex, points.indices.contains(index) {
                    let point = points[index]
                    Text(L10n.string("\(String(format: "%.2f", point.speed))× at \(Int((point.position * 100).rounded()))%"))
                        .font(.system(size: AppTheme.FontSize.xs).monospacedDigit())
                        .foregroundStyle(AppTheme.Text.secondaryColor)
                    Spacer(minLength: 0)
                    if index > 0, index < points.count - 1 {
                        Button(L10n.string("Remove Point")) { removePoint(at: index) }
                            .buttonStyle(.plain)
                            .font(.system(size: AppTheme.FontSize.xs))
                            .foregroundStyle(AppTheme.Text.secondaryColor)
                    }
                } else {
                    Text(L10n.string("Drag points to change speed. Double-click to add a point."))
                        .font(.system(size: AppTheme.FontSize.xs))
                        .foregroundStyle(AppTheme.Text.tertiaryColor)
                }
            }
        }
        .onChange(of: ramp) { _, _ in
            draft = nil
            if let index = selectedIndex, index >= ramp.points.count { selectedIndex = nil }
        }
    }

    private func dragGesture(size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                var current = points
                if dragIndex == nil {
                    dragIndex = nearestIndex(to: value.startLocation, size: size)
                    selectedIndex = dragIndex
                }
                guard let index = dragIndex else { return }
                let speed = Self.speed(forY: value.location.y, height: size.height)
                var position = current[index].position
                if index > 0, index < current.count - 1 {
                    let x = min(1, max(0, value.location.x / max(1, size.width)))
                    let lower = current[index - 1].position + 0.01
                    let upper = current[index + 1].position - 0.01
                    position = lower <= upper ? min(upper, max(lower, x)) : position
                }
                current[index] = SpeedRamp.Point(position: position, speed: speed)
                draft = current
            }
            .onEnded { _ in
                defer { dragIndex = nil }
                guard dragIndex != nil, let draft else { return }
                commit(draft)
            }
    }

    private func nearestIndex(to location: CGPoint, size: CGSize) -> Int? {
        let radius = AppTheme.Curve.pointHitDiameter / 2
        let candidates = points.enumerated().map { index, point in
            (index, hypot(Self.location(of: point, in: size).x - location.x, Self.location(of: point, in: size).y - location.y))
        }
        guard let best = candidates.min(by: { $0.1 < $1.1 }), best.1 <= radius else { return nil }
        return best.0
    }

    private func addPoint(at location: CGPoint, size: CGSize) {
        guard points.count < SpeedRamp.maximumPoints else { return }
        let position = min(0.99, max(0.01, location.x / max(1, size.width)))
        guard !points.contains(where: { abs($0.position - position) < 0.01 }) else { return }
        var next = points
        next.append(SpeedRamp.Point(position: position, speed: Self.speed(forY: location.y, height: size.height)))
        next.sort { $0.position < $1.position }
        selectedIndex = next.firstIndex { $0.position == position }
        commit(next)
    }

    private func removePoint(at index: Int) {
        var next = points
        next.remove(at: index)
        selectedIndex = nil
        commit(next)
    }

    private func commit(_ next: [SpeedRamp.Point]) {
        guard let ramp = try? SpeedRamp(validating: next) else {
            draft = nil
            return
        }
        onCommit(ramp)
    }

    private static func location(of point: SpeedRamp.Point, in size: CGSize) -> CGPoint {
        CGPoint(x: point.position * size.width, y: y(forSpeed: point.speed, height: size.height))
    }

    private static func y(forSpeed speed: Double, height: CGFloat) -> CGFloat {
        let t = (log(speed) - logRange.lowerBound) / (logRange.upperBound - logRange.lowerBound)
        return height * (1 - CGFloat(t))
    }

    private static func speed(forY y: CGFloat, height: CGFloat) -> Double {
        let t = 1 - Double(min(height, max(0, y)) / max(1, height))
        let value = exp(logRange.lowerBound + t * (logRange.upperBound - logRange.lowerBound))
        return min(SpeedRamp.speedRange.upperBound, max(SpeedRamp.speedRange.lowerBound, (value * 100).rounded() / 100))
    }
}
