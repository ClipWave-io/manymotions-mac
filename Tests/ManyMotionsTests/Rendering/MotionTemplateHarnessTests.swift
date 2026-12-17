import AVFoundation
import AppKit
import CoreText
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import ManyMotions

/// The animation harness: every Lottie motion template, in every aspect, filled with its example text,
/// must pass LottieLint (keyframe analysis + rendered-frame analysis over our footage), match its golden
/// frames, and look the same baked to video (preview/export) as rendered directly.
///
/// CLI: `scripts/animation-check.sh` runs this suite and writes a report (MM_ANIMATION_REPORT_DIR);
/// `--record` rewrites the goldens (MM_RECORD_GOLDENS=1); `--previews` renders the gallery previews.
@MainActor
@Suite("Motion templates — animation harness", .serialized)
struct MotionTemplateHarnessTests {
    static let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let fixtures = repo.appendingPathComponent("Tests/ManyMotionsTests/Fixtures/Animation")
    static let goldens = repo.appendingPathComponent("Tests/ManyMotionsTests/Fixtures/Animation/Goldens")
    static let palette = ["accent": "#E02E24", "ink": "#111111", "background": "#F4F2EE", "plate": "#FFFFFF", "plateInk": "#111111"]

    static let fontsRegistered: Bool = {
        let root = repo.appendingPathComponent("Sources/ManyMotions/Resources/Fonts")
        let urls = (FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? [])
            .filter { ["ttf", "otf"].contains($0.pathExtension.lowercased()) }
        CTFontManagerRegisterFontURLs(urls as CFArray, .process, true, nil)
        return true
    }()

    static var templates: [MotionTemplate] { MotionCatalog.lottie }

    static func footage(_ aspect: String) -> [CGImage] {
        let key = aspect.replacingOccurrences(of: ":", with: "x")
        let files = (try? FileManager.default.contentsOfDirectory(at: fixtures, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.lastPathComponent.hasPrefix("footage-\(key)-") }.sorted { $0.path < $1.path }.compactMap { url in
            guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            return CGImageSourceCreateImageAtIndex(src, 0, nil)
        }
    }

    static func role(_ t: MotionTemplate) -> LottieLint.Role {
        t.category == "Transition" ? .transition : (t.kind == .overlay ? .overlay : .full)
    }

    static func bound(_ t: MotionTemplate, aspect: String) throws -> Data {
        _ = fontsRegistered
        let url = try #require(MotionCatalog.lottieURL(t.id, aspect: aspect))
        return try LottieTemplateBinder.bind(try Data(contentsOf: url), props: t.props, palette: palette)
    }

    // MARK: - The catalogue itself

    @Test func catalogueIsSmallAndComplete() throws {
        let all = Self.templates
        #expect((15...25).contains(all.count), "expected 15–25 polished templates, found \(all.count)")
        for t in all {
            #expect(t.isLottie)
            for aspect in MotionCatalog.aspects {
                #expect(MotionCatalog.lottieURL(t.id, aspect: aspect).map { FileManager.default.fileExists(atPath: $0.path) } == true,
                        "\(t.id) has no \(aspect) Lottie")
            }
            #expect(!(t.instructions ?? "").isEmpty, "\(t.id) has no instructions")
        }
    }

    // MARK: - Keyframe analysis

    @Test(arguments: MotionCatalog.lottie.map(\.id))
    func keyframesAreProfessional(id: String) throws {
        let t = try #require(MotionCatalog.shared.template(id))
        for aspect in MotionCatalog.aspects {
            let issues = LottieLint.motion(try Self.bound(t, aspect: aspect))
            let errors = issues.filter { $0.severity == .error }
            #expect(errors.isEmpty, "\(id) \(aspect):\n\(errors.map(\.description).joined(separator: "\n"))")
            let warnings = issues.filter { $0.severity == .warning }
            #expect(warnings.isEmpty, "\(id) \(aspect) warnings:\n\(warnings.map(\.description).joined(separator: "\n"))")
        }
    }

    // MARK: - Rendered-frame analysis

    @Test(arguments: MotionCatalog.lottie.map(\.id))
    func renderedFramesPass(id: String) async throws {
        let t = try #require(MotionCatalog.shared.template(id))
        var lines: [String] = []
        for aspect in MotionCatalog.aspects {
            let data = try Self.bound(t, aspect: aspect)
            let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
            var options = LottieLint.Options.standard(role: Self.role(t), width: root["w"] as? Double ?? 1920, height: root["h"] as? Double ?? 1080)
            options.footage = Self.footage(aspect)
            options.renderLongSide = 384
            let report = await LottieLint.render(data, options: options)
            for issue in report.issues { lines.append("\(aspect) \(issue)") }
            #expect(report.errors.isEmpty, "\(id) \(aspect):\n\(report.errors.map(\.description).joined(separator: "\n"))")
            if Self.role(t) != .transition, let s = report.entranceSeconds {
                #expect(s >= 0.15 && s <= 2.0, "\(id) \(aspect): entrance lands after \(s) s")
            }
        }
        Self.writeReport(id: id, lines: lines)
    }

    // MARK: - Golden frames

    @Test(arguments: MotionCatalog.lottie.map(\.id))
    func goldenFrames(id: String) async throws {
        let t = try #require(MotionCatalog.shared.template(id))
        let data = try Self.bound(t, aspect: "16:9")
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let op = (root["op"] as? NSNumber)?.intValue ?? 1
        let hold = LottieTemplateBinder.holdFrame(root) ?? op / 2
        let size = CGSize(width: 256, height: 144)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("golden-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let record = ProcessInfo.processInfo.environment["MM_RECORD_GOLDENS"] == "1"
        try FileManager.default.createDirectory(at: Self.goldens, withIntermediateDirectories: true)
        for (label, frame) in [("enter", max(1, hold / 3)), ("hold", hold), ("exit", max(0, op - 6))] {
            let raster = try #require(await LottieLint.frames(data, size: size, dir: dir, name: label, count: 1, at: frame).first)
            let url = Self.goldens.appendingPathComponent("\(id)-\(label).png")
            if record || !FileManager.default.fileExists(atPath: url.path) {
                try Self.writePNG(raster, to: url)
                continue
            }
            let golden = try #require(Self.readPNG(url, size: size))
            var differing = 0
            var i = 0
            while i < raster.bytes.count {
                let d = (0..<4).map { abs(Int(raster.bytes[i + $0]) - Int(golden.bytes[i + $0])) }.max() ?? 0
                if d > 28 { differing += 1 }
                i += 4
            }
            let fraction = Double(differing) / Double(raster.width * raster.height)
            #expect(fraction < 0.015, "\(id) \(label) frame differs from its golden in \(String(format: "%.1f", fraction * 100))% of pixels (re-record with scripts/animation-check.sh --record if intended)")
        }
    }

    // MARK: - Preview == export

    /// The preview player and the exporter both play the baked ProRes; it must match a direct render.
    @Test func bakedVideoMatchesDirectRender() async throws {
        let t = try #require(MotionCatalog.shared.template("lower-third"))
        let data = try Self.bound(t, aspect: "16:9")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bake-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let json = dir.appendingPathComponent("lt.json")
        try data.write(to: json)
        let size = CGSize(width: 480, height: 270)
        let mov = try await LottieVideoGenerator.lottieVideo(for: json, mediaRef: "harness-\(UUID().uuidString.prefix(6))", size: size)
        defer { try? FileManager.default.removeItem(at: mov) }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: mov))
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        for frame in [8, 30, 90] {
            let image = try await generator.image(at: CMTime(value: CMTimeValue(frame), timescale: 30)).image
            let baked = try #require(LottieLint.raster(image, size: size))
            let direct = try #require(await LottieLint.frames(data, size: size, dir: dir, name: "d", count: 1, at: frame).first)
            var worst = 0.0, total = 0.0
            var i = 0
            while i < baked.bytes.count {
                let d = Double(abs(Int(baked.bytes[i + 3]) - Int(direct.bytes[i + 3])))
                worst = max(worst, d); total += d
                i += 4
            }
            let mean = total / Double(baked.width * baked.height)
            #expect(mean < 2.0, "frame \(frame): baked video differs from the direct render (mean alpha diff \(mean))")
        }
    }

    // MARK: - Binder

    @Test func binderFillsCountersListsAndPlates() throws {
        _ = Self.fontsRegistered
        let bar = try #require(MotionCatalog.shared.template("bar-chart"))
        let url = try #require(MotionCatalog.lottieURL("bar-chart", aspect: "16:9"))
        let out = try LottieTemplateBinder.bind(try Data(contentsOf: url),
                                                props: ["title": .string("Sales"), "items": .list(["A: 10", "B: 1,500"])],
                                                palette: Self.palette)
        let text = String(decoding: out, as: UTF8.self)
        #expect(text.contains("\"1,500\"") || text.contains("1500"))
        #expect(!text.contains("value2|"), "unused bars must be dropped")
        _ = bar
        // Retiming keeps the exit at the end.
        let lt = try #require(MotionCatalog.lottieURL("lower-third", aspect: "16:9"))
        let long = try LottieTemplateBinder.bind(try Data(contentsOf: lt), props: [:], palette: Self.palette, frames: 300)
        let root = try #require(try JSONSerialization.jsonObject(with: long) as? [String: Any])
        #expect((root["op"] as? NSNumber)?.intValue == 300)
        #expect(throws: (any Error).self) {
            try LottieTemplateBinder.bind(try Data(contentsOf: lt), props: [:], palette: Self.palette, frames: 20)
        }
    }

    /// check_lottie (the agent's tool) runs the same checks and returns frames, in reasonable time.
    @Test func checkLottieToolReportsAndSamplesFrames() async throws {
        let t = try #require(MotionCatalog.shared.template("lower-third"))
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("check-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("lt.json")
        try Self.bound(t, aspect: "16:9").write(to: file)
        let editor = EditorViewModel()
        editor.projectURL = dir.appendingPathComponent("P.mmproj", isDirectory: true)
        let started = Date()
        let result = await ToolExecutor(editor: editor).execute(name: "check_lottie", args: ["path": file.path, "frames": 4], source: "agent")
        #expect(!result.isError)
        #expect(Date().timeIntervalSince(started) < 90)
        let images = result.content.filter { if case .image = $0 { return true } else { return false } }
        #expect(images.count == 4)
        let text = result.content.compactMap { if case .text(let t) = $0 { t } else { nil } }.joined()
        #expect(text.contains("\"ok\":true") || text.contains("\"ok\" : true"), "\(text.prefix(600))")
    }

    @Test func lintCatchesAmateurMotion() {
        // Linear 3-frame slam with a hold-keyframe opacity pop: the things the founder called garbage.
        let bad = """
        {"v":"5.7.4","fr":30,"ip":0,"op":60,"w":1920,"h":1080,"layers":[{"ty":4,"nm":"box","ind":1,"ip":0,"op":60,"st":0,"sr":1,"ao":0,"bm":0,"ddd":0,
         "ks":{"o":{"a":1,"k":[{"t":0,"s":[0],"h":1},{"t":10,"s":[100]}]},"r":{"a":0,"k":0},"a":{"a":0,"k":[0,0,0]},
               "s":{"a":0,"k":[100,100,100]},
               "p":{"a":1,"k":[{"t":10,"s":[-400,540,0],"o":{"x":[0],"y":[0]},"i":{"x":[1],"y":[1]}},{"t":13,"s":[960,540,0]}]}},
         "shapes":[{"ty":"gr","it":[{"ty":"rc","p":{"a":0,"k":[0,0]},"s":{"a":0,"k":[300,300]},"r":{"a":0,"k":0}},
           {"ty":"fl","c":{"a":0,"k":[1,0,0,1]},"o":{"a":0,"k":100},"r":1},
           {"ty":"tr","p":{"a":0,"k":[0,0]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}}]}]}]}
        """
        let rules = Set(LottieLint.motion(Data(bad.utf8)).map(\.rule))
        #expect(rules.contains("pop"))
        #expect(rules.contains("too-fast"))
        #expect(rules.contains("linear"))
    }

    // MARK: - Report / previews

    static func writeReport(id: String, lines: [String]) {
        guard let dir = ProcessInfo.processInfo.environment["MM_ANIMATION_REPORT_DIR"], !dir.isEmpty else { return }
        let url = URL(fileURLWithPath: dir).appendingPathComponent("templates/\(id).txt")
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? (lines.isEmpty ? "ok\n" : lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    /// `MM_LOTTIE_PREVIEWS=<dir>`: renders every template over footage at 1080p frames into <dir>/<id>/<aspect>/NNNN.png
    /// (scripts/animation-check.sh encodes them into the gallery previews, posters and the founder's reel).
    @Test func renderPreviewFrames() async throws {
        guard let out = ProcessInfo.processInfo.environment["MM_LOTTIE_PREVIEWS"], !out.isEmpty else { return }
        let only = ProcessInfo.processInfo.environment["MM_LOTTIE_PREVIEW_IDS"].map { Set($0.split(separator: ",").map(String.init)) }
        let aspects = (ProcessInfo.processInfo.environment["MM_LOTTIE_PREVIEW_ASPECTS"] ?? "16:9").split(separator: ",").map(String.init)
        let longSide = CGFloat(Double(ProcessInfo.processInfo.environment["MM_LOTTIE_PREVIEW_SIZE"] ?? "") ?? 1920)
        for t in Self.templates where only == nil || only!.contains(t.id) {
            for aspect in aspects {
                let data = try Self.bound(t, aspect: aspect)
                let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
                let w = root["w"] as? Double ?? 1920, h = root["h"] as? Double ?? 1080
                let op = (root["op"] as? NSNumber)?.intValue ?? 1
                let k = longSide / CGFloat(max(w, h))
                let size = CGSize(width: (CGFloat(w) * k).rounded(), height: (CGFloat(h) * k).rounded())
                let folder = URL(fileURLWithPath: out).appendingPathComponent("\(t.id)/\(aspect.replacingOccurrences(of: ":", with: "x"))")
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                for (f, image) in await LottieLint.images(data, size: size, range: 0..<op, dir: folder) {
                    let url = folder.appendingPathComponent(String(format: "%04d.png", f))
                    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { continue }
                    CGImageDestinationAddImage(dest, image, nil)
                    CGImageDestinationFinalize(dest)
                }
            }
        }
    }

    static func writePNG(_ r: LottieLint.Raster, to url: URL) throws {
        var bytes = r.bytes
        let ctx = try #require(CGContext(data: &bytes, width: r.width, height: r.height, bitsPerComponent: 8, bytesPerRow: r.width * 4,
                                         space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let image = try #require(ctx.makeImage())
        let dest = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, image, nil)
        CGImageDestinationFinalize(dest)
    }

    static func readPNG(_ url: URL, size: CGSize) -> LottieLint.Raster? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        return LottieLint.raster(image, size: size)
    }
}
