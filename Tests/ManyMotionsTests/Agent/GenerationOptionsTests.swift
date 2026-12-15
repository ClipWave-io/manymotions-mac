import Foundation
import Testing
@testable import ManyMotions

@Suite("generate_* options")
@MainActor
struct GenerationOptionsTests {
    @Test func dryRunQuotesOnlyWhenAsked() throws {
        let h = ToolHarness()
        #expect(h.executor.dryRunQuote([:], model: "M", credits: 12) == nil)
        let quote = try #require(h.executor.dryRunQuote(["dryRun": true], model: "M", credits: 12, details: ["durationSeconds": 5]))
        let text = ToolHarness.textOf(quote)
        #expect(text.contains("\"status\":\"quote\"") && text.contains("\"estimatedCredits\":12"))
    }

    @Test func dryRunSkipsTheSignInGate() async {
        let h = ToolHarness()
        let quote = await h.runRaw("generate_image", args: ["prompt": "a red chair", "dryRun": true])
        #expect(!ToolHarness.textOf(quote).contains("signing in"))
        let real = await h.runRaw("generate_image", args: ["prompt": "a red chair"])
        #expect(real.isError)
    }

    @Test func stemSeparationWithoutACatalogModelSaysSoAndChangesNothing() async {
        let h = ToolHarness(timeline: Fixtures.timeline(tracks: [
            Fixtures.audioTrack(clips: [Fixtures.clip(id: "song", mediaType: .audio, start: 0, duration: 60)]),
        ]))
        let before = h.editor.timeline
        let result = await h.runRaw("generate_audio", args: ["sourceClipId": "song", "dryRun": true])
        #expect(result.isError)
        #expect(ToolHarness.textOf(result).contains("isn't available on ManyMotions yet"))
        #expect(h.editor.timeline == before)
    }

    @Test func labelGroupsGenerationsInAFolder() throws {
        let h = ToolHarness()
        let id = try #require(try h.executor.resolveFolder(["label": "opening/concepts"], editor: h.editor))
        #expect(h.editor.folders.first { $0.id == id }?.name == "opening-concepts")
        #expect(try h.executor.resolveFolder(["label": "opening/concepts"], editor: h.editor) == id)
    }
}
