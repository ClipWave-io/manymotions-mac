import Foundation
import MCP
import Testing
@testable import ManyMotions

/// In-memory MCP client/server pair over a harness editor, for end-to-end tool tests.
@MainActor
enum MCPTestSession {
    static func run(
        _ harness: ToolHarness,
        _ body: (Client) async throws -> Void
    ) async throws {
        let server = Server(
            name: "manymotions-test",
            version: "1.0.0",
            capabilities: .init(tools: .init(listChanged: false))
        )
        await MCPService.registerTools(on: server, executor: harness.executor)
        let transports = await InMemoryTransport.createConnectedPair()
        let client = Client(name: "mcp-test", version: "1.0.0")
        try await server.start(transport: transports.server)
        do {
            _ = try await client.connect(transport: transports.client)
            try await body(client)
        } catch {
            await server.stop()
            await client.disconnect()
            throw error
        }
        await server.stop()
        await client.disconnect()
    }

    static func payload(_ content: [Tool.Content]) throws -> [String: Any] {
        for item in content {
            if case .text(let text, _, _) = item {
                return try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
            }
        }
        throw CocoaError(.coderReadCorrupt)
    }

    static func text(_ content: [Tool.Content]) -> String {
        for item in content {
            if case .text(let text, _, _) = item { return text }
        }
        return ""
    }

    static func schemaProperties(_ client: Client, tool name: String) async throws -> [String: Value] {
        let (tools, _) = try await client.listTools()
        let tool = try #require(tools.first { $0.name == name })
        return try #require(tool.inputSchema.objectValue?["properties"]?.objectValue)
    }
}
