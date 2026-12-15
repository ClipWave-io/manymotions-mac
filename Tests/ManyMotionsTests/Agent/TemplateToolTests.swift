import Foundation
import Testing
@testable import ManyMotions

@MainActor
private final class TemplateHarness {
    let editor = EditorViewModel()
    let directory: URL
    let store: SkillStore
    let executor: ToolExecutor

    init() {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("manymotions-templates-\(UUID().uuidString)", isDirectory: true)
        store = SkillStore(directory: directory)
        executor = ToolExecutor(editor: editor, skillStore: store)
    }

    func json(_ name: String, _ args: [String: Any], source: String = "agent") async throws -> [String: Any] {
        let result = await executor.execute(name: name, args: args, source: source)
        let text = result.content.compactMap { block -> String? in
            if case .text(let text) = block { return text }
            return nil
        }.joined()
        #expect(!result.isError, "\(text)")
        return try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }

    func cleanUp() { try? FileManager.default.removeItem(at: directory) }
}

@Suite("Templates: get_skills / save_skill")
@MainActor
struct TemplateToolTests {
    @Test func bothAgentsGetTheTemplateTools() {
        for tools in [ToolDefinitions.mcpServer, ToolDefinitions.inAppAgent] {
            let names = Set(tools.map(\.name))
            #expect(names.isSuperset(of: [.getSkills, .saveSkill, .getAssets, .manageAssets, .searchVoices]))
        }
        let getSkills = ToolDefinitions.mcpServer.first { $0.name == .getSkills }
        let properties = getSkills?.inputSchema["properties"] as? [String: [String: Any]]
        let sources = properties?["source"]?["enum"] as? [String]
        #expect(Set(sources ?? []).isSuperset(of: ["palmier", "local"]))
        let save = ToolDefinitions.mcpServer.first { $0.name == .saveSkill }?.inputSchema["properties"] as? [String: Any] ?? [:]
        let saveKeys = Set(save.keys)
        #expect(saveKeys.isSuperset(of: ["projectId", "timelineId", "name", "title", "description", "instructions", "tags", "files", "previewRange", "replace"]))
    }

    @Test func bundledLibraryHasOverAHundredValidTemplates() {
        let bundled = TemplateLibrary.bundled
        #expect(bundled.count >= 100)
        #expect(bundled.filter { $0.source == .palmier }.count == 13)
        for entry in bundled {
            #expect(TemplateLibrary.isValidName(entry.name), "\(entry.name)")
            #expect(!entry.description.isEmpty && entry.description.count <= 1024)
            #expect(!TemplateLibrary.instructions(for: entry).isEmpty)
        }
        // Our templates only name tools this app has.
        let toolNames = Set(ToolName.allCases.map(\.rawValue))
        for entry in bundled where entry.source == .manymotions {
            let text = TemplateLibrary.instructions(for: entry)
            for match in text.matches(of: /`([a-z]+_[a-z_]+)`/) {
                let name = String(match.1)
                if name.contains("_"), ["set_project_settings", "get_timeline"].contains(name) || name.hasPrefix("get_") || name.hasPrefix("add_") || name.hasPrefix("apply_") || name.hasPrefix("manage_") || name.hasPrefix("detect_") || name.hasPrefix("remove_") || name.hasPrefix("inspect_") || name.hasPrefix("edit_") || name.hasPrefix("subject_") || name.hasPrefix("import_") || name.hasPrefix("list_") || name.hasPrefix("set_") || name.hasPrefix("split_") || name.hasPrefix("insert_") || name.hasPrefix("capture_") || name.hasPrefix("sync_") || name.hasPrefix("create_") || name.hasPrefix("search_") || name.hasPrefix("change_") || name.hasPrefix("update_") {
                    #expect(toolNames.contains(name), "\(entry.name) mentions unknown tool \(name)")
                }
            }
        }
        #expect(FileManager.default.fileExists(atPath: TemplateLibrary.bundledRoot!.appendingPathComponent("palmier/LICENSE").path))
        #expect(FileManager.default.fileExists(atPath: TemplateLibrary.bundledRoot!.appendingPathComponent("palmier/NOTICE").path))
    }

    @Test func listFiltersBySourceAndTagsAndReadsOneTemplate() async throws {
        let h = TemplateHarness()
        defer { h.cleanUp() }
        await h.store.reloadSkills()

        let all = try await h.json("get_skills", [:])
        #expect((all["count"] as? Int ?? 0) >= 100)

        let palmier = try await h.json("get_skills", ["source": "palmier"])
        let rows = try #require(palmier["skills"] as? [[String: Any]])
        #expect(rows.count == 13)
        #expect(rows.allSatisfy { $0["source"] as? String == "palmier" })

        let tagged = try await h.json("get_skills", ["tags": ["travel"]])
        let taggedRows = try #require(tagged["skills"] as? [[String: Any]])
        #expect(!taggedRows.isEmpty)
        #expect(taggedRows.allSatisfy { ($0["tags"] as? [String] ?? []).contains("travel") })

        let detail = try await h.json("get_skills", ["id": "travel-montage-beat"])
        #expect(detail["source"] as? String == "manymotions")
        #expect((detail["instructions"] as? String)?.contains("detect_beats") == true)
        #expect((detail["starter"] as? [String: Any])?["aspect"] as? String == "9:16")

        let file = try await h.json("get_skills", ["id": "caption-templates", "source": "palmier", "file": "SKILL.md"])
        #expect((file["text"] as? String)?.isEmpty == false)
    }

    @Test func saveSkillWritesALocalTemplateAndRefusesDuplicates() async throws {
        let h = TemplateHarness()
        defer { h.cleanUp() }
        let args: [String: Any] = [
            "name": "warm-interview-look", "title": "Warm Interview Look",
            "description": "Warm grade and lower thirds for sit-down interviews.",
            "instructions": "## Steps\n1. `apply_color` temperature 7000.",
            "tags": ["interview", "color"],
        ]
        let saved = try await h.json("save_skill", args)
        #expect(saved["status"] as? String == "saved")
        #expect(h.store.skills.contains { $0.id == "warm-interview-look" })

        let local = try await h.json("get_skills", ["source": "local"])
        let row = try #require((local["skills"] as? [[String: Any]])?.first)
        #expect(row["title"] as? String == "Warm Interview Look")
        #expect(row["tags"] as? [String] == ["interview", "color"])

        let duplicate = await h.executor.execute(name: "save_skill", args: args)
        #expect(duplicate.isError)

        var replacing = args
        replacing["replace"] = true
        replacing["instructions"] = "## Steps\n1. Changed."
        let replaced = try await h.json("save_skill", replacing)
        #expect(replaced["status"] as? String == "replaced")
        let detail = try await h.json("get_skills", ["id": "warm-interview-look", "source": "local"])
        #expect(detail["instructions"] as? String == "## Steps\n1. Changed.")

        let bad = await h.executor.execute(name: "save_skill", args: ["name": "Bad Name", "title": "x", "description": "x", "instructions": "x"])
        #expect(bad.isError)
    }

    @Test func refsResolveFilesInsideTemplatesOnly() async throws {
        let h = TemplateHarness()
        defer { h.cleanUp() }
        let entry = try #require(TemplateLibrary.find("palmier/caption-templates"))
        #expect(entry.ref == "skill:palmier/caption-templates")
        #expect(TemplateLibrary.file("../../etc/passwd", in: entry) == nil)
        #expect(TemplateLibrary.resolveFileRef("skill:palmier/caption-templates/SKILL.md", store: h.store) != nil)
        #expect(TemplateLibrary.resolveFileRef("skill:palmier/caption-templates/../../LICENSE", store: h.store) == nil)
    }

    @Test func attachedTemplateTravelsWithTheMessageContext() throws {
        let entry = try #require(TemplateLibrary.find("kinetic-typography"))
        let hint = TemplateLibrary.attachmentHint(entry)
        #expect(hint.contains("skill:manymotions/kinetic-typography"))
        #expect(hint.contains("detect_beats"))
    }

    /// Every add_texts entry and apply_color grade written in our templates is accepted by the tools as written.
    @Test func templateToolArgumentsAreValid() async throws {
        for entry in TemplateLibrary.bundled where entry.source == .manymotions {
            let text = TemplateLibrary.instructions(for: entry)
            for line in text.split(separator: "\n") {
                let snippets = line.matches(of: /`(\{[^`]+\})`/).map { String($0.1) }
                guard let snippet = snippets.first else { continue }
                let json = snippet.replacingOccurrences(of: "{start}", with: "0").replacingOccurrences(of: "{end}", with: "30")
                guard let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] else {
                    Issue.record("\(entry.name): unparsable JSON \(snippet)")
                    continue
                }
                let h = ToolHarness(timeline: Fixtures.timeline(tracks: [
                    Fixtures.videoTrack(clips: [Fixtures.clip(id: "shot", start: 0, duration: 60)]),
                ]))
                let result: ToolResult
                if line.contains("`add_texts`") && !line.contains("behindSubjectClipId") {
                    result = await h.runRaw("add_texts", args: ["entries": [object]])
                } else if line.contains("`apply_color`") {
                    result = await h.runRaw("apply_color", args: object.merging(["clipIds": ["shot"]]) { a, _ in a })
                } else if line.contains("`set_project_settings`") {
                    result = await h.runRaw("set_project_settings", args: object)
                } else {
                    continue
                }
                #expect(!result.isError, "\(entry.name): \(ToolHarness.textOf(result)) for \(snippet)")
            }
        }
    }
}
