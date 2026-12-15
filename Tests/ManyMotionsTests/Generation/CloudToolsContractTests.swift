import AVFoundation
import Foundation
import Testing
@testable import ManyMotions

/// Contract §4a, §5, §5a: cloud tools, stem results, and voices, decoded the way the server sends them.
@Suite("Cloud tools contract")
struct CloudToolsContractTests {
    @Test func stemSeparationEntryDecodesWithItsMode() throws {
        let json = #"""
        {"id":"manymotions/stem-separation","kind":"audio","displayName":"Stem Separation","allowedEndpoints":["opaque"],
         "responseShape":"audio","audioPricing":{"mode":"perSecond","rate":2.5},
         "uiCapabilities":{"category":"cleanup","supportsLyrics":false,"supportsInstrumental":false,
           "supportsStyleInstructions":false,"minPromptLength":0,"inputs":["audio","video"],
           "modes":["stem-separation"],"minSeconds":1,"maxSeconds":600}}
        """#
        let entry = try JSONDecoder().decode(CatalogEntry.self, from: Data(json.utf8))
        guard case .audio(let caps) = entry.uiCapabilities else { Issue.record("expected audio"); return }
        let model = AudioModelConfig(entry: entry, caps: caps)
        #expect(model.modes == ["stem-separation"])
        #expect(model.usesSourceURL)
        #expect(!model.supportsVoiceSearch)
        #expect(ToolExecutor.stemRoles(model: model.id) == ["voice", "music", "sfx"])
        #expect(ToolExecutor.stemRoles(model: "manymotions/music-stems") == ["voice", "drums", "bass", "other"])
    }

    @Test func voicesListMakesATtsModelSearchable() throws {
        let json = #"""
        {"id":"fal-ai/elevenlabs/tts/eleven-v3","kind":"audio","displayName":"Eleven v3","allowedEndpoints":["opaque"],
         "responseShape":"audio","uiCapabilities":{"category":"tts","voices":["George","Aria"],"defaultVoice":"Aria",
           "supportsLyrics":false,"supportsInstrumental":false,"supportsStyleInstructions":false,"minPromptLength":1}}
        """#
        let entry = try JSONDecoder().decode(CatalogEntry.self, from: Data(json.utf8))
        guard case .audio(let caps) = entry.uiCapabilities else { Issue.record("expected audio"); return }
        let model = AudioModelConfig(entry: entry, caps: caps)
        #expect(model.supportsVoiceSearch)
        #expect(ToolExecutor.audioModelInfo(model)["supportsVoiceSearch"] as? Bool == true)
    }

    @Test func stemJobsReadResultStemsInOrder() throws {
        let json = #"""
        {"_id":"j1","status":"succeeded","resultUrls":[],"errorMessage":null,"costCredits":150,
         "resultStems":[{"role":"voice","url":"https://x/v.mp3"},{"role":"music","url":"https://x/m.mp3"},{"role":"sfx","url":"https://x/s.mp3"}]}
        """#
        let job = try JSONDecoder().decode(BackendGenerationJob.self, from: Data(json.utf8))
        #expect(job.resultStems?.map(\.role) == ["voice", "music", "sfx"])
        #expect(GenerationService.resultURLs(of: job) == ["https://x/v.mp3", "https://x/m.mp3", "https://x/s.mp3"])

        let plain = try JSONDecoder().decode(BackendGenerationJob.self, from: Data(#"{"_id":"j2","status":"running"}"#.utf8))
        #expect(plain.resultStems == nil)
        #expect(GenerationService.resultURLs(of: plain).isEmpty)
    }

    @Test func voicesPageMatchesTheServerShape() throws {
        let json = #"""
        {"voices":[{"id":"George","name":"George","gender":"male","language":"en","accent":"british","age":"middle_aged",
          "description":"Warm, captivating storyteller","category":"premade","previewUrl":"https://x/george.mp3"}],"hasMore":false}
        """#
        let page = try JSONDecoder().decode(VoiceLibrary.Page.self, from: Data(json.utf8))
        #expect(page.voices.first?.accent == "british")
        #expect(page.voices.first?.age == "middle_aged")
        #expect(!page.hasMore)
    }

    @Test func maskVideoBecomesMaskFramesAtSourceTimes() async throws {
        var frames = MagicMaskFrames(width: 64, height: 64, timescale: 600, isStill: false)
        let half = (0..<64 * 64).map { UInt8($0 % 64 < 32 ? 255 : 0) }
        for i in 0..<6 { try frames.set(half, at: CMTimeValue(i * 20)) }
        let video = FileManager.default.temporaryDirectory.appendingPathComponent("mask-\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: video) }
        try await frames.writeVideo(to: video)

        let read = try await CloudSmartMask.frames(fromMaskVideo: video, offsetSeconds: 2)
        #expect(read.width == 64 && read.height == 64)
        let first = try #require(read.sortedTimes.first)
        #expect(abs(Double(first) / 600 - 2) < 0.05, "times are shifted to the clip's source span")
        let bytes = try #require(try read.bytes(at: first))
        #expect(bytes[10] > 200 && bytes[50] < 50, "white stays white, black stays black")
    }

    @Test @MainActor func cloudMaskRefusesWithoutTheServerModel() async {
        let h = ToolHarness(timeline: Fixtures.timeline(tracks: [
            Fixtures.videoTrack(clips: [Fixtures.clip(id: "shot", start: 0, duration: 60)]),
        ]))
        let before = h.editor.timeline
        let result = await h.runRaw("manage_masks", args: [
            "action": "create", "clipId": "shot", "type": "magic", "prompt": "red car", "engine": "cloud",
        ])
        #expect(result.isError)
        #expect(h.editor.timeline == before)
    }
}
