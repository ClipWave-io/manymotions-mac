import AppKit
import Foundation
import SwiftUI
import Testing
@testable import ManyMotions

/// The chat panel is Mimi (Agent/Panel/Mimi.swift). With MIMI_SNAPSHOT_DIR set, the welcome
/// screen and a short conversation are also rendered to PNG there, for side-by-side review
/// with the website widget.
@Suite("Mimi chat panel")
@MainActor
struct MimiPanelTests {
    @Test func editorStartersMatchTheBrief() {
        #expect(MimiStarter.editor.map(\.title) == [
            "Make a 15 s ad from my clips", "Put the title behind me", "Add captions",
            "Cut to the beat", "Remove the background", "Pick a template",
        ])
        #expect(Set(MimiStarter.editor.map(\.id)).count == MimiStarter.editor.count)
    }

    @Test func orbSitsOnTheFirstReplyAfterEachUserMessage() {
        let u1 = AgentMessage(role: .user, blocks: [.text("Add captions")])
        let a1 = AgentMessage(role: .assistant, blocks: [.toolUse(id: "t1", name: "add_captions", inputJSON: "{}")])
        let r1 = AgentMessage(role: .user, blocks: [.toolResult(toolUseId: "t1", content: [], isError: false)])
        let a2 = AgentMessage(role: .assistant, blocks: [.text("Done.")])
        let u2 = AgentMessage(role: .user, blocks: [.text("Thanks")])
        let a3 = AgentMessage(role: .assistant, blocks: [.text("Anytime!")])
        let ids = AgentPanelView.avatarMessageIds([u1, a1, r1, a2, u2, a3])
        #expect(ids == [a1.id, a3.id])
    }

    @Test func rendersSnapshotsWhenAsked() throws {
        guard let dir = ProcessInfo.processInfo.environment["MIMI_SNAPSHOT_DIR"] else { return }
        let url = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try write(MimiSnapshotPanel(conversation: false), to: url.appendingPathComponent("mac-mimi-welcome.png"))
        try write(MimiSnapshotPanel(conversation: true), to: url.appendingPathComponent("mac-mimi-conversation.png"))
        try write(
            HStack(spacing: 24) {
                MimiOrb(size: 96, angle: 0)
                MimiOrb(size: 96, angle: 120)
                MimiOrb(size: 48, angle: 240)
                MimiOrb(size: 22, angle: 0)
            }
            .padding(24)
            .background(Color(red: 0.07, green: 0.08, blue: 0.12)),
            to: url.appendingPathComponent("mac-mimi-orb.png")
        )
    }

    private func write(_ view: some View, to url: URL) throws {
        let renderer = ImageRenderer(content: view.environment(\.colorScheme, .dark))
        renderer.scale = 2
        let image = try #require(renderer.nsImage)
        let tiff = try #require(image.tiffRepresentation)
        let png = try #require(NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]))
        try png.write(to: url)
    }
}

/// The panel's Mimi pieces as they appear in the app (tab bar badge, welcome or messages, the
/// composer's outline). The real composer is an NSTextView, which ImageRenderer cannot draw, so
/// its frame is drawn with the same shape, border and send button colours.
private struct MimiSnapshotPanel: View {
    let conversation: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                MimiBadge(busy: false, orbAngle: 40)
                Text(verbatim: conversation ? "Captions" : "New chat")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(AppTheme.Text.primaryColor)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
                Spacer()
                Image(systemName: "plus").foregroundStyle(AppTheme.Text.tertiaryColor)
                Image(systemName: "clock.arrow.circlepath").foregroundStyle(AppTheme.Text.tertiaryColor)
            }
            .font(.system(size: 12))
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06)))
            .padding(.horizontal, 12)
            .padding(.top, 10)

            if conversation {
                VStack(alignment: .leading, spacing: 20) {
                    AgentMessageView(message: AgentMessage(role: .user, blocks: [.text("Add captions in my brand style")]), toolResults: [:])
                    AgentMessageView(
                        message: AgentMessage(role: .assistant, blocks: [.text("Sure, Ilai! I'll use your teal and black brand colours with Helvetica, like last time.")]),
                        toolResults: [:],
                        showsAvatar: true
                    )
                    HStack(spacing: 10) {
                        MimiOrb(size: 22, busy: true, angle: 200)
                        HStack(spacing: 5) {
                            ForEach(0..<3, id: \.self) { i in
                                Circle().fill(AppTheme.Text.tertiaryColor).frame(width: 5, height: 5).opacity(i == 0 ? 1 : 0.25)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .frame(maxHeight: .infinity, alignment: .top)
            } else {
                MimiWelcomeView(firstName: "Ilai", factsCount: 3, orbAngle: 40) { _ in }
                    .padding(.horizontal, 24)
                    .frame(maxHeight: .infinity)
            }

            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: "Ask Mimi anything… @ for media, / for templates")
                    .font(.body)
                    .foregroundStyle(AppTheme.Text.mutedColor)
                    .padding(.horizontal, 16).padding(.top, 12)
                HStack(spacing: 10) {
                    Text(verbatim: "Sonnet 5").font(.system(size: 11, weight: .medium)).foregroundStyle(AppTheme.Text.secondaryColor)
                    Text(verbatim: "Medium").font(.system(size: 11, weight: .medium)).foregroundStyle(AppTheme.Text.secondaryColor)
                    Spacer()
                    Image(systemName: "arrow.up")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(MimiStyle.blue))
                }
                .padding(8)
            }
            .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5))
            .padding(12)
        }
        .frame(width: 400, height: 600)
        .background(Color(red: 0x12 / 255, green: 0x14 / 255, blue: 0x1F / 255))
    }
}
