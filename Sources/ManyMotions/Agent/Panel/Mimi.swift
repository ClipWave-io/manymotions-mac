import SwiftUI

/// Mimi, the ManyMotions assistant: the same face, greeting and memory as the chat widget on the
/// ManyMotions dashboard (app/components/SiteAssistant.tsx on the website). The agent behind the
/// panel is unchanged; the server turns it into Mimi (persona + memory, see MANYMOTIONS_API.md).
enum MimiStyle {
    /// Website accent #3388ff.
    static let blue = Color(red: 0x33 / 255, green: 0x88 / 255, blue: 0xFF / 255)
    static let ring: [Color] = [
        blue,
        Color(red: 0x8B / 255, green: 0x5C / 255, blue: 0xF6 / 255),
        Color(red: 0xEC / 255, green: 0x48 / 255, blue: 0x99 / 255),
        Color(red: 0xF5 / 255, green: 0x9E / 255, blue: 0x0B / 255),
        blue,
    ]
    static let core: [Gradient.Stop] = [
        .init(color: .white, location: 0),
        .init(color: Color(red: 0xC7 / 255, green: 0xD7 / 255, blue: 0xFF / 255), location: 0.18),
        .init(color: Color(red: 0x5B / 255, green: 0x7C / 255, blue: 0xFF / 255), location: 0.55),
        .init(color: Color(red: 0x3B / 255, green: 0x1D / 255, blue: 0x8F / 255), location: 1),
    ]
}

/// Mimi's face: a soft glowing orb that slowly turns (9 s a turn; 1.6 s while she works).
struct MimiOrb: View {
    var size: CGFloat = 36
    var busy: Bool = false
    /// Fixed ring angle (degrees) for snapshots; nil animates.
    var angle: Double? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let angle {
            face(angle: angle)
        } else if reduceMotion {
            face(angle: 0)
        } else {
            SwiftUI.TimelineView(.animation) { context in
                let period = busy ? 1.6 : 9.0
                let t = context.date.timeIntervalSinceReferenceDate
                face(angle: t.truncatingRemainder(dividingBy: period) / period * 360)
            }
        }
    }

    private func face(angle: Double) -> some View {
        let inner = max(size - 4, 1)
        return ZStack(alignment: .topLeading) {
            // conic-gradient(from 0deg, …) starts at 12 o'clock.
            Circle()
                .fill(AngularGradient(colors: MimiStyle.ring, center: .center, startAngle: .degrees(-90), endAngle: .degrees(270)))
                .rotationEffect(.degrees(angle))
                .frame(width: size, height: size)
            // radial-gradient(circle at 35% 30%, …) to the farthest corner.
            Circle()
                .fill(RadialGradient(
                    stops: MimiStyle.core,
                    center: UnitPoint(x: 0.35, y: 0.3),
                    startRadius: 0,
                    endRadius: inner * 0.955
                ))
                .frame(width: inner, height: inner)
                .offset(x: 2, y: 2)
            Circle()
                .fill(Color.white.opacity(0.8))
                .frame(width: size * 0.22, height: size * 0.22)
                .blur(radius: max(size / 48, 0.5))
                .offset(x: size * 0.26, y: size * 0.2)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// One starter chip under "Hi <name>". The title is what the user sees; the prompt is what is sent.
struct MimiStarter: Identifiable, Hashable {
    let id: String
    let title: String
    let prompt: String

    @MainActor static let editor: [MimiStarter] = [
        MimiStarter(
            id: "ad_15s",
            title: L10n.string("Make a 15 s ad from my clips"),
            prompt: "Make a 15-second ad from my clips. Pick the strongest moments, cut them tight to 15 seconds, open with a hook title and add captions."
        ),
        MimiStarter(
            id: "title_behind",
            title: L10n.string("Put the title behind me"),
            prompt: "Put a big title behind me: mask me out and place the title between me and the background, so the text sits behind my head."
        ),
        MimiStarter(
            id: "add_captions",
            title: L10n.string("Add captions"),
            prompt: "Add captions to this timeline. Transcribe the dialogue, phrase it for readability, and place text clips locked to the speech."
        ),
        MimiStarter(
            id: "cut_to_beat",
            title: L10n.string("Cut to the beat"),
            prompt: "Assemble my clips to the beat of a song. Detect the beats and cut or place clips so the edit hits the rhythm."
        ),
        MimiStarter(
            id: "remove_background",
            title: L10n.string("Remove the background"),
            prompt: "Remove the background from my main clip and keep only the subject."
        ),
        MimiStarter(
            id: "pick_template",
            title: L10n.string("Pick a template"),
            prompt: "Look at my media and suggest the templates that fit it best, then apply the one I pick."
        ),
    ]
}

/// What GET /mimi says about the signed-in user (first name, how many facts Mimi remembers).
@MainActor
@Observable
final class MimiProfile {
    static let shared = MimiProfile()

    private(set) var firstName: String?
    private(set) var factsCount = 0
    @ObservationIgnored private var loadedAt: Date?

    private struct Response: Decodable {
        let firstName: String?
        let facts: Int?
    }

    func refresh(force: Bool = false) async {
        guard ManyMotionsAPI.currentToken != nil else { return }
        if !force, let loadedAt, Date().timeIntervalSince(loadedAt) < 300 { return }
        do {
            let r: Response = try await ManyMotionsAPI.get("mimi")
            firstName = r.firstName
            factsCount = r.facts ?? 0
            loadedAt = Date()
        } catch {
            // Older server or offline: the greeting falls back to the account name.
        }
    }
}

/// The empty chat: Mimi's orb, "Hi <name>! What do you want to do?" and the starter chips.
struct MimiWelcomeView: View {
    let firstName: String?
    var factsCount: Int = 0
    var starters: [MimiStarter] = MimiStarter.editor
    var orbAngle: Double? = nil
    let onPick: (MimiStarter) -> Void

    var body: some View {
        VStack(spacing: 0) {
            MimiOrb(size: 64, angle: orbAngle)
            Text(verbatim: greeting)
                .font(.system(size: 20, weight: .semibold))
                .tracking(-0.3)
                .foregroundStyle(AppTheme.Text.primaryColor)
                .multilineTextAlignment(.center)
                .padding(.top, 16)
            Text(L10n.string("Tell me in your own words and I'll do it in your edit."))
                .font(.system(size: 13))
                .foregroundStyle(AppTheme.Text.secondaryColor)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 260)
                .padding(.top, 6)
            if factsCount > 0 {
                Text(verbatim: factsCount == 1
                    ? L10n.string("I remember 1 thing about you")
                    : String(format: L10n.string("I remember %d things about you"), factsCount))
                    .font(.system(size: 11))
                    .foregroundStyle(AppTheme.Text.tertiaryColor)
                    .padding(.top, 4)
            }
            MimiChipFlow(spacing: 8) {
                ForEach(starters) { starter in
                    MimiStarterChip(title: starter.title) { onPick(starter) }
                }
            }
            .padding(.top, 24)
        }
        .frame(maxWidth: 400)
    }

    private var greeting: String {
        let ask = L10n.string("What do you want to do?")
        guard let firstName, !firstName.isEmpty else { return ask }
        return String(format: L10n.string("Hi %@!"), firstName) + " " + ask
    }
}

/// A starter pill: white/4% fill, white/10% border; Mimi blue on hover (as on the website).
struct MimiStarterChip: View {
    let title: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(verbatim: title)
                .font(.system(size: 13))
                .foregroundStyle(hovering ? AppTheme.Text.primaryColor : AppTheme.Text.primaryColor.opacity(0.8))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Capsule().fill(hovering ? MimiStyle.blue.opacity(0.1) : AppTheme.Interaction.fill(0.04)))
                .overlay(Capsule().strokeBorder(hovering ? MimiStyle.blue.opacity(0.6) : AppTheme.Interaction.fill(0.1), lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
    }
}

/// "Mimi" next to her orb, at the start of the chat panel's tab bar.
struct MimiBadge: View {
    var busy: Bool
    var orbAngle: Double? = nil

    var body: some View {
        HStack(spacing: 6) {
            MimiOrb(size: 18, busy: busy, angle: orbAngle)
            Text(verbatim: "Mimi")
                .font(.system(size: AppTheme.FontSize.sm, weight: .semibold))
                .foregroundStyle(AppTheme.Text.primaryColor)
                .fixedSize()
        }
        .help(L10n.string("Mimi, your ManyMotions assistant"))
        .accessibilityElement(children: .combine)
    }
}

/// Wraps chips into centred rows (flex-wrap + justify-center on the website).
struct MimiChipFlow: SwiftUI.Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(width: bounds.width, subviews: subviews) {
            var x = bounds.minX + (bounds.width - row.width) / 2
            for i in row.indices {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func rows(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if needed > width, !current.indices.isEmpty {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(i)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}
