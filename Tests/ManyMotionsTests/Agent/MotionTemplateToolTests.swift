import Foundation
import Testing
@testable import ManyMotions

@Suite("Motion templates: get_motion_templates / apply_motion_template", .serialized)
@MainActor
struct MotionTemplateToolTests {
    private func json(_ executor: ToolExecutor, _ name: String, _ args: [String: Any]) async throws -> [String: Any] {
        let result = await executor.execute(name: name, args: args, source: "agent")
        let text = result.content.compactMap { block -> String? in
            if case .text(let text) = block { return text }
            return nil
        }.joined()
        #expect(!result.isError, "\(text)")
        return try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }

    /// The native Lottie set: fewer templates, each with a preview, a poster and a Lottie per aspect.
    @Test func bundledCatalogIsTheLottieSetWithPreviews() throws {
        let catalog = MotionCatalog.shared
        #expect((15...25).contains(catalog.templates.count))
        #expect(catalog.templates.allSatisfy { $0.isLottie })
        #expect(Set(catalog.templates.map(\.category)).isSubset(of: Set(MotionCatalog.categories)))
        #expect(Set(catalog.templates.map(\.id)).count == catalog.templates.count)
        for template in catalog.templates {
            #expect(!template.description.isEmpty, "\(template.id)")
            for field in template.fields {
                #expect(ToolExecutor.motionPropKeys.contains(field), "\(template.id).\(field)")
            }
            let preview = try #require(MotionCatalog.previewURL(template.id))
            let poster = try #require(MotionCatalog.posterURL(template.id))
            #expect(FileManager.default.fileExists(atPath: preview.path), "\(template.id) preview")
            #expect(FileManager.default.fileExists(atPath: poster.path), "\(template.id) poster")
        }
    }

    @Test func bothAgentsGetTheMotionTools() {
        for tools in [ToolDefinitions.mcpServer, ToolDefinitions.inAppAgent] {
            let names = Set(tools.map(\.name))
            #expect(names.isSuperset(of: [.getMotionTemplates, .applyMotionTemplate]))
        }
    }

    @Test func listsAndDescribesTemplates() async throws {
        let executor = ToolExecutor(editor: EditorViewModel())
        let list = try await json(executor, "get_motion_templates", ["category": "Transition"])
        let rows = try #require(list["templates"] as? [[String: Any]])
        #expect(!rows.isEmpty && rows.allSatisfy { $0["category"] as? String == "Transition" })
        let detail = try await json(executor, "get_motion_templates", ["id": "counter-rise"])
        let fields = try #require(detail["fields"] as? [String: Any])
        #expect(fields["value"] as? Double == 120000)
        #expect(detail["kind"] as? String == "full")
        #expect(detail["engine"] as? String == "lottie")
        #expect((detail["maxChars"] as? [String: Any])?["label"] != nil)
    }

    @Test func applyPlacesTheFilledLottieOnANewTopTrack() async throws {
        let (editor, cleanup) = Self.openProject()
        defer { cleanup() }
        let executor = ToolExecutor(editor: editor)
        let tracksBefore = editor.timeline.tracks.count
        let result = try await json(executor, "apply_motion_template", [
            "id": "lower-third",
            "props": ["name": "Ada Example", "role": "Editor", "accent": "#00AAFF"],
            "startFrame": 30,
            "durationFrames": 60,
        ])
        #expect(result["template"] as? String == "lower-third")
        #expect((result["format"] as? String)?.hasPrefix("lottie") == true)
        #expect(result["mediaRef"] is String)
        #expect(editor.timeline.tracks.count == tracksBefore + 1)
        let placed = try #require(editor.timeline.tracks.first?.clips.first)
        #expect(placed.startFrame == 30 && placed.durationFrames == 60)
    }

    @Test func applyRefusesUnknownFieldsAndSlotTemplatesWithoutAClip() async throws {
        let (editor, cleanup) = Self.openProject()
        defer { cleanup() }
        let executor = ToolExecutor(editor: editor)
        let unknown = await executor.execute(name: "apply_motion_template", args: ["id": "lower-third", "props": ["colour": "red"]], source: "agent")
        #expect(unknown.isError)
        let slot = await executor.execute(name: "apply_motion_template", args: ["id": "split-words"], source: "agent")
        #expect(slot.isError)
        let long = await executor.execute(name: "apply_motion_template",
                                          args: ["id": "lower-third", "props": ["name": String(repeating: "Very Long Name ", count: 4)]], source: "agent")
        #expect(long.isError, "text over the template's character limit must be refused")
    }

    private static func openProject() -> (EditorViewModel, () -> Void) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("mm-motion-tool-\(UUID().uuidString)", isDirectory: true)
        let editor = EditorViewModel()
        editor.projectURL = root.appendingPathComponent("Motion.mmproj", isDirectory: true)
        return (editor, { try? FileManager.default.removeItem(at: root) })
    }

}
