import Foundation
import Testing
@testable import ManyMotions

@Suite("Assets: get_assets / manage_assets")
@MainActor
struct AssetLibraryToolTests {
    private func harness() -> (ToolExecutor, AssetLibrary, URL) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("manymotions-assets-\(UUID().uuidString)", isDirectory: true)
        let defaults = UserDefaults(suiteName: "assets-\(UUID().uuidString)")!
        let library = AssetLibrary(myAssets: root.appendingPathComponent("My Assets"), defaults: defaults)
        let executor = ToolExecutor(editor: EditorViewModel(), assetLibrary: library)
        return (executor, library, root)
    }

    private func json(_ executor: ToolExecutor, _ name: String, _ args: [String: Any]) async throws -> [String: Any] {
        let result = await executor.execute(name: name, args: args)
        let text = result.content.compactMap { block -> String? in
            if case .text(let text) = block { return text }
            return nil
        }.joined()
        #expect(!result.isError, "\(text)")
        return try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }

    @Test func addListRenameMoveAndTrash() async throws {
        let (executor, library, root) = harness()
        defer { try? FileManager.default.removeItem(at: root) }
        let outside = root.appendingPathComponent("brief.txt")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data("Brand brief".utf8).write(to: outside)
        let logo = root.appendingPathComponent("logo.png")
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: logo)

        let added = try await json(executor, "manage_assets", ["add": [
            ["path": outside.path, "into": library.myAssets.appendingPathComponent("Brand").path],
            ["path": logo.path, "name": "Main Logo"],
        ]])
        let rows = try #require(added["added"] as? [[String: Any]])
        #expect(rows.map { $0["type"] as? String } == ["document", "image"])
        #expect(FileManager.default.fileExists(atPath: outside.path), "originals stay where they are")
        let logoId = try #require(rows[1]["id"] as? String)
        #expect(logoId.hasSuffix("/Main Logo.png"))

        let listing = try await json(executor, "get_assets", [:])
        let location = try #require((listing["locations"] as? [[String: Any]])?.first)
        #expect(location["name"] as? String == "My Assets")
        #expect((location["folders"] as? [String])?.first?.hasSuffix("/Brand") == true)

        let again = try await json(executor, "manage_assets", ["add": [["path": logo.path, "name": "Main Logo"]]])
        #expect(((again["added"] as? [[String: Any]])?.first?["id"] as? String)?.hasSuffix("Main Logo 2.png") == true)

        let renamed = try await json(executor, "manage_assets", ["renames": [["asset": logoId, "name": "Logo Dark"]]])
        let renamedId = try #require((renamed["renamed"] as? [[String: Any]])?.first?["id"] as? String)
        #expect(renamedId.hasSuffix("/Logo Dark.png"))

        let brand = library.myAssets.appendingPathComponent("Brand").path
        let moved = try await json(executor, "manage_assets", ["moves": [["asset": renamedId, "into": brand]]])
        let movedId = try #require((moved["moved"] as? [[String: Any]])?.first?["id"] as? String)
        #expect(movedId == brand + "/Logo Dark.png")

        let folder = try await json(executor, "get_assets", ["folder": brand])
        #expect(folder["total"] as? Int == 2)

        _ = try await json(executor, "manage_assets", ["deletes": [movedId]])
        #expect(!FileManager.default.fileExists(atPath: movedId))
    }

    @Test func refusesPathsOutsideLocations() async {
        let (executor, _, root) = harness()
        defer { try? FileManager.default.removeItem(at: root) }
        let outside = await executor.execute(name: "get_assets", args: ["folder": "/tmp"])
        #expect(outside.isError)
        let delete = await executor.execute(name: "manage_assets", args: ["deletes": ["/etc/hosts"]])
        #expect(delete.isError)
        let inspect = await executor.execute(name: "inspect_media", args: ["asset": "/etc/hosts"])
        #expect(inspect.isError)
    }

    @Test func fileNamesKeepTheExtension() throws {
        let source = URL(fileURLWithPath: "/x/clip.MOV")
        #expect(try AssetLibrary.fileName("Hero shot", keepingExtensionOf: source) == "Hero shot.MOV")
        #expect(try AssetLibrary.fileName("Hero shot.mov", keepingExtensionOf: source) == "Hero shot.MOV")
        #expect(throws: (any Error).self) { try AssetLibrary.fileName("a/b", keepingExtensionOf: source) }
    }
}
