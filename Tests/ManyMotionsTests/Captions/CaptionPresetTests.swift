import AppKit
import Foundation
import Testing
@testable import ManyMotions

@Suite("Caption presets and composed text animation")
@MainActor
struct CaptionPresetTests {
    @Test(arguments: [
        ("I grind my", 2, "I grind\nmy"),
        ("one", 3, "one"),
        ("the whole kitchen smells like a cafe", 2, "the whole kitchen\nsmells like a cafe"),
        ("a b c", 5, "a\nb\nc"),
        ("solo line", 1, "solo line"),
    ])
    func balancedLinesKeepTheLongestLineShort(text: String, lines: Int, expected: String) {
        #expect(CaptionBuilder.balancedLines(text, lines: lines) == expected)
    }

    @Test func everyPalmierPresetNameExists() {
        let names = ["regular", "beirutPop", "beirutWordFade", "beirutSingleWord", "monoTypewriterBox", "darkPillHighlight",
                     "darkPillKaraoke", "purplePillKaraoke", "serifPillKaraoke", "serifPop", "magentaBlock", "yellowHighlight",
                     "wideYellowAnton", "serifWordFade", "shrikhandSingleWord", "purpleBlock", "condensedYellowItalic",
                     "markerBlueOutline", "condensedRedImpact", "lightPillKaraoke", "tallYellowSerif"]
        #expect(names.allSatisfy { CaptionStylePreset(rawValue: $0) != nil })
    }

    @Test func presetFontsResolveToTheirWeightedFaces() {
        let fonts = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/ManyMotions/Resources/Fonts")
        if let files = FileManager.default.enumerator(at: fonts, includingPropertiesForKeys: nil)?.allObjects as? [URL] {
            for url in files where url.pathExtension == "ttf" {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
        for preset in CaptionStylePreset.allCases {
            var style = TextStyle.caption
            var animation: TextAnimation?
            preset.apply(to: &style, animation: &animation)
            let font = style.attributes(size: 40)[.font] as? NSFont
            #expect(font?.fontName == style.fontName || preset == .regular || preset == .minimal || style.isItalic,
                    "\(preset.rawValue): \(style.fontName) resolved to \(font?.fontName ?? "nil")")
        }
    }

    private func textHarness(content: String = "I grind my beans") -> ToolHarness {
        var clip = Fixtures.clip(id: "t", mediaType: .text, start: 0, duration: 60)
        clip.textContent = content
        clip.textStyle = TextStyle.caption
        let h = ToolHarness(timeline: Fixtures.timeline(tracks: [Fixtures.videoTrack(clips: [clip])]))
        h.editor.undo.attach(UndoManager())
        return h
    }

    @Test func effectDeliveryAndHighlightComposeFromTheCurrentPreset() async throws {
        let h = textHarness()
        _ = try await h.runOK("update_text", args: ["clipIds": ["t"], "animation": "wordPop"])
        _ = try await h.runOK("update_text", args: ["clipIds": ["t"], "highlight": "karaoke"])
        let animation = try #require(h.editor.clipFor(id: "t")?.textAnimation)
        #expect(animation.composition == .init(effect: .pop, delivery: .word, highlight: .karaoke))
        #expect(animation.renderMode == .perWord)

        _ = try await h.runOK("update_text", args: ["clipIds": ["t"], "animationEnabled": false])
        #expect(h.editor.clipFor(id: "t")?.textAnimation?.isEnabled == false)
        #expect(h.editor.clipFor(id: "t")?.textAnimation?.composition?.highlight == .karaoke)
    }

    @Test func wordOverridesStoreOnlyWhatDiffersAndValidateIndices() async throws {
        let h = textHarness()
        _ = try await h.runOK("update_text", args: [
            "clipIds": ["t"], "words": [1], "style": ["color": "#FF0000", "fontSize": 96], "opacity": 0.5, "effect": "pop",
        ])
        let override = try #require(h.editor.clipFor(id: "t")?.textAnimation?.wordOverride(at: 1))
        #expect(override.color == TextStyle.RGBA(hex: "#FF0000"))
        #expect(override.scale == 2)
        #expect(override.opacity == 0.5)
        #expect(override.effect == .pop)

        _ = try await h.runOK("update_text", args: ["clipIds": ["t"], "words": [1], "effect": "default", "opacity": 1])
        #expect(h.editor.clipFor(id: "t")?.textAnimation?.wordOverride(at: 1)?.effect == nil)
        #expect(h.editor.clipFor(id: "t")?.textAnimation?.wordOverride(at: 1)?.opacity == nil)

        let missing = await h.runRaw("update_text", args: ["clipIds": ["t"], "words": [9], "opacity": 0.2])
        #expect(missing.isError)
        let noWords = await h.runRaw("update_text", args: ["clipIds": ["t"], "opacity": 0.2])
        #expect(noWords.isError)
        let wholeClipField = await h.runRaw("update_text", args: ["clipIds": ["t"], "words": [0], "delivery": "word"])
        #expect(wholeClipField.isError)
        let outline = await h.runRaw("update_text", args: ["clipIds": ["t"], "words": [0], "style": ["outline": ["enabled": true]]])
        #expect(outline.isError)
    }

    @Test func presetMovesTheCaptionToItsPlacement() async throws {
        let h = textHarness()
        _ = try await h.runOK("update_text", args: ["clipIds": ["t"], "preset": "wideYellowAnton"])
        let clip = try #require(h.editor.clipFor(id: "t"))
        #expect(clip.textStyle?.fontName == "Anton-Regular")
        #expect(abs(clip.transform.centerY - (CaptionStylePreset.wideYellowAnton.centerY ?? 0)) < 1e-9)
        #expect(clip.textAnimation?.composition?.delivery == .word)
    }

    @Test func wordDeliveryHidesWordsUntilSpokenAndKaraokeKeepsThemLit() {
        let animation = TextAnimation(composition: .init(effect: .fade, delivery: .word, highlight: .karaoke))
        let word = WordTiming(text: "grind", startFrame: 10, endFrame: 20)
        let base = TextStyle.RGBA(r: 1, g: 1, b: 1, a: 1)
        let early = TextAnimator.composedState(animation, composition: animation.composition!, effect: .fade,
                                               word: word, nextWord: nil, line: nil, rel: 5, base: base)
        let late = TextAnimator.composedState(animation, composition: animation.composition!, effect: .fade,
                                              word: word, nextWord: nil, line: nil, rel: 40, base: base)
        #expect(early.opacity == 0)
        #expect(late.opacity == 1)
        #expect(late.fill == 1)
    }

    @Test func composedClipRendersDifferentFramesAsWordsArrive() throws {
        var clip = Fixtures.clip(id: "t", mediaType: .text, start: 0, duration: 60)
        clip.textContent = "Make it pop"
        clip.textStyle = TextStyle(fontSize: 120)
        clip.transform = Transform(centerX: 0.5, centerY: 0.5, width: 0.9, height: 0.4)
        clip.textAnimation = TextAnimation(composition: .init(effect: .fromRight, delivery: .word, highlight: .block))
        clip.wordTimings = [WordTiming(text: "Make", startFrame: 0, endFrame: 20),
                            WordTiming(text: "it", startFrame: 20, endFrame: 40),
                            WordTiming(text: "pop", startFrame: 40, endFrame: 60)]
        let size = CGSize(width: 640, height: 360)
        let first = try #require(TextFrameRenderer.image(clip: clip, frame: 5, renderSize: size))
        let last = try #require(TextFrameRenderer.image(clip: clip, frame: 55, renderSize: size))
        #expect(first.extent.width > 0)
        #expect(first !== last)
    }

    @Test func textAnimationRoundTripsAndOldFilesDecode() throws {
        let animation = TextAnimation(
            preset: .none, highlight: .init(r: 1, g: 0, b: 0, a: 1),
            composition: .init(effect: .blurIn, delivery: .line, highlight: .color),
            isEnabled: false,
            wordOverrides: [.init(index: 2, opacity: 0.4)]
        )
        #expect(try JSONDecoder().decode(TextAnimation.self, from: JSONEncoder().encode(animation)) == animation)
        let legacy = try JSONDecoder().decode(TextAnimation.self, from: Data(#"{"preset":"karaoke","perWordFrames":4}"#.utf8))
        #expect(legacy.isEnabled && legacy.composition == nil && legacy.wordOverrides.isEmpty)
        #expect(legacy.effectiveComposition?.highlight == .karaoke)
    }
}
