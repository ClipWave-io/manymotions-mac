import CoreImage
import Foundation
import Testing
@testable import ManyMotions

@Suite("Text animation presets")
struct TextAnimationPresetTests {
    private let size = CGSize(width: 640, height: 360)

    private func clip(_ preset: TextAnimation.Preset, content: String = "SALE 1,250") -> Clip {
        var c = Clip(mediaRef: "", startFrame: 0, durationFrames: 90)
        c.id = "preset-\(preset.rawValue)"
        c.mediaType = .text
        c.textContent = content
        var style = TextStyle()
        style.shadow.enabled = false
        c.textStyle = style
        c.transform = Transform(centerX: 0.5, centerY: 0.5, width: 0.9, height: 0.25)
        c.textAnimation = TextAnimation(preset: preset, perWordFrames: 6, highlight: .init(r: 1, g: 0, b: 0, a: 1))
        return c
    }

    @Test(arguments: TextAnimation.Preset.allCases.filter { $0 != .none })
    func everyPresetRendersMidAnimationAndSettled(_ preset: TextAnimation.Preset) {
        let c = clip(preset)
        #expect(TextFrameRenderer.image(clip: c, frame: 5, renderSize: size) != nil)
        #expect(TextFrameRenderer.image(clip: c, frame: 80, renderSize: size) != nil)
    }

    @Test(arguments: [TextAnimation.Preset.bounce, .elastic, .blurIn, .flip, .maskWipe])
    func entrancesSettleToIdentity(_ preset: TextAnimation.Preset) {
        let anim = TextAnimation(preset: preset, perWordFrames: 6)
        #expect(TextAnimator.clipEntry(anim, rel: TextAnimator.entranceFrames(anim)) == .identity)
        #expect(TextAnimator.clipEntry(anim, rel: 1) != .identity)
    }

    @Test func overshootPassesTargetBeforeSettling() {
        let peak = (1...99).map { Interpolation.overshoot.curve(Double($0) / 100) }.max() ?? 0
        #expect(peak > 1.05)
        #expect(Interpolation.overshoot.curve(1) == 1)
        #expect(Interpolation.easeIn.curve(0.5) < 0.5)
        #expect(Interpolation.easeOut.curve(0.5) > 0.5)
    }

    @Test func countUpKeepsFormattingAndLandsOnTarget() {
        #expect(TextAnimator.countedText("SALE 1,250", rel: 0, duration: 40) == "SALE 0")
        #expect(TextAnimator.countedText("SALE 1,250", rel: 40, duration: 40) == "SALE 1,250")
        #expect(TextAnimator.countedText("4.50 stars", rel: 0, duration: 40) == "0.00 stars")
        let mid = TextAnimator.countedText("SALE 1,250", rel: 10, duration: 40)
        #expect(mid != "SALE 0" && mid != "SALE 1,250")
    }

    @Test func karaokeFillsTheActiveWordProgressively() {
        let anim = TextAnimation(preset: .karaoke, perWordFrames: 6, highlight: .init(r: 0, g: 1, b: 1, a: 1))
        let word = WordTiming(text: "go", startFrame: 10, endFrame: 20)
        let base = TextStyle.RGBA()
        #expect(TextAnimator.wordState(anim, word: word, nextWord: nil, rel: 5, base: base).fill == 0)
        #expect(TextAnimator.wordState(anim, word: word, nextWord: nil, rel: 15, base: base).fill == 0.5)
        #expect(TextAnimator.wordState(anim, word: word, nextWord: nil, rel: 25, base: base).fill == 1)
    }

    @Test func strokeDrawTracesBeforeFilling() {
        let anim = TextAnimation(preset: .strokeDraw, perWordFrames: 6)
        let early = TextAnimator.strokeProgress(rel: 5, duration: 90, anim: anim)
        let late = TextAnimator.strokeProgress(rel: 90, duration: 90, anim: anim)
        #expect(early.stroke > 0 && early.fill == 0)
        #expect(late.stroke == 1 && late.fill == 1)
    }

    @Test func captionStylePresetSetsLookAndAnimationButKeepsSize() {
        var style = TextStyle(fontSize: 72)
        var animation: TextAnimation?
        CaptionStylePreset.hormozi.apply(to: &style, animation: &animation)
        #expect(style.fontSize == 72)
        #expect(style.fontCase == .uppercase)
        #expect(style.border.enabled)
        #expect(animation?.preset == .wordPunch)
    }
}
