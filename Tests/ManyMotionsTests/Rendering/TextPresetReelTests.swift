import CoreImage
import CoreText
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import ManyMotions

/// `MM_TEXT_REEL=<dir>` renders text animation presets over footage frames (`MM_TEXT_REEL_FOOTAGE`, a folder of
/// numbered JPEGs) into <dir>/<preset>/NNNN.png through the real text renderer, for the proof reels and the
/// before/after comparisons. Uses only API that existed before batch 9 so the same file renders the old engine.
@Suite("Text preset reel")
struct TextPresetReelTests {
    @Test func renderTextPresetReel() throws {
        let env = ProcessInfo.processInfo.environment
        guard let out = env["MM_TEXT_REEL"], !out.isEmpty, let footageDir = env["MM_TEXT_REEL_FOOTAGE"] else { return }
        let presets = (env["MM_TEXT_REEL_PRESETS"] ?? "popIn,bounce,elastic,glitch,splitLetters,wave,wordPop,flip,slideUp,punchIn")
            .split(separator: ",").compactMap { TextAnimation.Preset(rawValue: String($0)) }
        let frames = Int(env["MM_TEXT_REEL_FRAMES"] ?? "") ?? 75
        let fonts = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/ManyMotions/Resources/Fonts")
        let fontURLs = (FileManager.default.enumerator(at: fonts, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? [])
            .filter { ["ttf", "otf"].contains($0.pathExtension.lowercased()) }
        CTFontManagerRegisterFontURLs(fontURLs as CFArray, .process, true, nil)
        let footage = (try FileManager.default.contentsOfDirectory(atPath: footageDir)).filter { $0.hasSuffix(".jpg") }.sorted()
        let size = CGSize(width: 1920, height: 1080)
        let ctx = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!])
        for preset in presets {
            var clip = Clip(mediaRef: "", startFrame: 0, durationFrames: frames)
            clip.id = "reel-\(preset.rawValue)"
            clip.mediaType = .text
            clip.textContent = env["MM_TEXT_REEL_TEXT"] ?? "MAKE IT MOVE"
            var style = TextStyle()
            style.fontName = "Anton"
            style.fontSize = 150
            style.color = .init(r: 1, g: 1, b: 1, a: 1)
            style.shadow.enabled = true
            clip.textStyle = style
            clip.transform = Transform(centerX: 0.66, centerY: 0.42, width: 0.6, height: 0.3)
            clip.textAnimation = TextAnimation(preset: preset, perWordFrames: 6, highlight: .init(r: 1, g: 0.85, b: 0, a: 1))
            let folder = URL(fileURLWithPath: out).appendingPathComponent(preset.rawValue)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for f in 0..<frames {
                let bgURL = URL(fileURLWithPath: footageDir).appendingPathComponent(footage[f % max(1, footage.count)])
                guard let bg = CIImage(contentsOf: bgURL) else { continue }
                let bgScaled = bg.transformed(by: CGAffineTransform(scaleX: size.width / bg.extent.width, y: size.height / bg.extent.height))
                var image = bgScaled
                if let text = TextFrameRenderer.image(clip: clip, frame: f, renderSize: size) {
                    image = text.composited(over: bgScaled)
                }
                guard let cg = ctx.createCGImage(image.cropped(to: CGRect(origin: .zero, size: size)), from: CGRect(origin: .zero, size: size)) else { continue }
                let url = folder.appendingPathComponent(String(format: "%04d.png", f))
                guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { continue }
                CGImageDestinationAddImage(dest, cg, nil)
                CGImageDestinationFinalize(dest)
            }
        }
    }
}
