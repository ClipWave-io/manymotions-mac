import Foundation
import Testing
@testable import ManyMotions

@Suite("account tools")
@MainActor
struct AccountToolTests {
    @Test func accountToolsAnswerWithoutAProjectAndValidateActions() async throws {
        let executor = ToolExecutor(projectProvider: { nil })
        let account = await executor.execute(name: "get_account", args: [:], source: "mcp")
        #expect(!account.isError)
        let text = ToolHarness.textOf(account)
        #expect(text.contains("\"status\"") && text.contains("topUpUsd"))
        #expect(await executor.execute(name: "manage_account", args: ["action": "cancel"], source: "mcp").isError)
        #expect(await executor.execute(name: "manage_account", args: ["action": "top_up", "dollars": 1], source: "mcp").isError)
        #expect(await executor.execute(name: "get_usage", args: ["groupBy": "color"], source: "mcp").isError)
    }

    @Test func tiersRankForUpgrades() {
        #expect(AccountTier.max.rank > AccountTier.pro.rank)
        #expect(AccountTier.pro.rank > AccountTier.none.rank)
    }
}
