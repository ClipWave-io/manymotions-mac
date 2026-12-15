import Foundation
import Testing
@testable import ManyMotions

@Suite("search_voices")
struct VoiceSearchTests {
    @Test func standardVoicesMatchEveryQueryWord() {
        let voices = ["Aria", "Roger", "Sarah", "Laura", "Charlie"]
        #expect(VoiceLibrary.standardVoices(voices, query: nil) == voices)
        #expect(VoiceLibrary.standardVoices(voices, query: "ar") == ["Aria", "Sarah", "Charlie"])
        #expect(VoiceLibrary.standardVoices(voices, query: "ar ia") == ["Aria"])
    }

    @Test func libraryQueryCarriesFilters() {
        let query = VoiceLibrary.Query(model: "tts-1", query: "warm narrator", gender: "female", language: "en", page: 2)
        let items = Dictionary(uniqueKeysWithValues: query.items.map { ($0.name, $0.value ?? "") })
        #expect(items == ["model": "tts-1", "query": "warm narrator", "gender": "female", "language": "en", "page": "2"])
    }

    @Test func missingEndpointFallsBackGracefully() async {
        let result = await VoiceLibrary.search(VoiceLibrary.Query(model: "m")) { _ in
            throw ManyMotionsAPIError.api(status: 404, code: .notFound, message: "nope")
        }
        guard case .unavailable(let reason) = result else {
            Issue.record("expected unavailable")
            return
        }
        #expect(reason.contains("isn't available"))
    }

    @Test func decodesALibraryPage() async throws {
        let json = #"{"voices":[{"id":"v1","name":"June","gender":"female","language":"en","previewUrl":"https://x/p.mp3"}],"hasMore":true}"#
        let page = try JSONDecoder().decode(VoiceLibrary.Page.self, from: Data(json.utf8))
        #expect(page.voices.first?.name == "June")
        #expect(page.hasMore)
    }

    @Test @MainActor func unknownModelIsRefused() async {
        let executor = ToolExecutor(editor: EditorViewModel())
        let result = await executor.execute(name: "search_voices", args: ["model": "no-such-model"])
        #expect(result.isError)
    }
}
