import Foundation
import Testing
@testable import ManyMotions

struct EditReviewTests {
    @Test func blackGapsAndCutsComeFromPictureClips() {
        var timeline = Timeline()
        timeline.fps = 30
        var track = Track(type: .video)
        track.clips = [
            Clip(mediaRef: "a", startFrame: 0, durationFrames: 30),
            Clip(mediaRef: "b", startFrame: 40, durationFrames: 20),
        ]
        timeline.tracks = [track]
        #expect(EditReview.cutFrames(in: timeline) == [30, 40])
        #expect(EditReview.blackGaps(in: timeline) == [30..<40])
    }

    @Test func letterAnimationCutShortIsReported() {
        var timeline = Timeline()
        timeline.fps = 30
        var clip = Clip(mediaRef: "", mediaType: .text, sourceClipType: .text, startFrame: 0, durationFrames: 10)
        clip.textContent = "EVERY"
        clip.textAnimation = TextAnimation(preset: .splitLetters)
        var track = Track(type: .video)
        track.clips = [clip]
        timeline.tracks = [track]
        #expect(EditReview.settleFrames(clip) > 10)
        #expect(EditReview.animationIssues(timeline).map(\.kind) == ["animation_cut_short"])
    }

    @Test func titleTimingFollowsSpokenWords() {
        var timeline = Timeline()
        timeline.fps = 30
        var title = Clip(mediaRef: "", mediaType: .text, sourceClipType: .text, startFrame: 95, durationFrames: 45)
        title.textContent = "Bitter coffee?"
        var track = Track(type: .video)
        track.clips = [title]
        timeline.tracks = [track]
        let words = [
            EditReview.SpokenWord(text: "tired", start: 40, end: 50),
            EditReview.SpokenWord(text: "of", start: 50, end: 54),
            EditReview.SpokenWord(text: "bitter", start: 54, end: 64),
            EditReview.SpokenWord(text: "coffee", start: 64, end: 76),
            EditReview.SpokenWord(text: "grinding", start: 90, end: 104),
        ]
        let kinds = EditReview.timingIssues(timeline: timeline, words: words, beats: []).issues.map(\.kind)
        #expect(kinds.contains("text_off_speech"))
        #expect(kinds.contains("starts_mid_word"))

        timeline.tracks[0].clips[0].startFrame = 54
        let fixed = EditReview.timingIssues(timeline: timeline, words: words, beats: [])
        #expect(fixed.issues.isEmpty)
        #expect(fixed.payload["titlesOnSpeech"] as? String == "1/1")
    }

    @Test func titlesOverMusicStartOnBeats() {
        var timeline = Timeline()
        timeline.fps = 30
        var track = Track(type: .video)
        track.clips = [0, 20, 40].map { start in
            var c = Clip(mediaRef: "", mediaType: .text, sourceClipType: .text, startFrame: start, durationFrames: 10)
            c.textContent = "GO"
            return c
        }
        timeline.tracks = [track]
        let result = EditReview.timingIssues(timeline: timeline, words: [], beats: [0, 15, 30, 45])
        #expect(result.issues.map(\.kind) == ["text_off_beat"])
    }
}

@MainActor
struct ReviewEditToolTests {
    @Test func overlappingAndUnsafeTextIsCaught() async throws {
        let editor = EditorViewModel()
        let executor = ToolExecutor(editor: editor)
        _ = await executor.execute(name: "set_project_settings", args: ["aspectRatio": "9:16"])
        for (content, y) in [("BIG TITLE", 0.5), ("BIG TITLE TOO", 0.5), ("bottom line", 0.95)] {
            let add = await executor.execute(name: "add_texts", args: ["entries": [
                ["startFrame": 0, "endFrame": 60, "content": content, "transform": ["y": y]],
            ]])
            #expect(!add.isError)
        }
        let result = await executor.execute(name: "review_edit", args: [:])
        #expect(!result.isError, "\(result.content)")
        #expect(result.content.contains { if case .image = $0 { true } else { false } })
        let text = result.content.compactMap { block -> String? in
            if case .text(let t) = block { return t }
            return nil
        }.joined()
        let json = try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        let kinds = Set((json["issues"] as? [[String: Any]] ?? []).compactMap { $0["kind"] as? String })
        #expect(kinds.contains("text_overlap"))
        #expect(kinds.contains("outside_safe_area"))
        #expect(kinds.contains("black_gap"))
    }
}
