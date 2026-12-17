import AppKit
import CoreText
import Foundation
import Lottie
import Vision

/// Checks a Lottie for the things that make motion look amateur, in two passes:
/// - `motion(_:)` reads every animated property's keyframes (no rendering): pops, linear moves,
///   too-fast moves, velocity jumps between segments, overshoot, unsupported features, missing fonts.
/// - `render(_:)` draws every frame with lottie-ios (the same renderer preview and export use) and
///   measures the pictures: frame-to-frame pops and flashing, text outside the safe area or off the
///   canvas, text overlapping text or a face, low contrast, entrances that never settle, graphics
///   still on screen in the last frame.
/// Thresholds come from docs/parity/animation/RESEARCH.md.
enum LottieLint {
    struct Issue: Codable, Hashable, Sendable, CustomStringConvertible {
        enum Severity: String, Codable, Sendable { case error, warning }
        var severity: Severity
        var rule: String
        var layer: String?
        var frame: Int?
        var message: String

        var description: String {
            "[\(severity.rawValue)] \(rule)\(layer.map { " @\($0)" } ?? "")\(frame.map { " f\($0)" } ?? ""): \(message)"
        }
    }

    enum Role: String, Sendable { case full, overlay, transition }

    struct Options: Sendable {
        var role: Role = .full
        /// Fraction margins (left, top, right, bottom) text must stay inside.
        var safe: (l: Double, t: Double, r: Double, b: Double) = (0.05, 0.05, 0.05, 0.05)
        /// Footage frames an overlay is composited over for contrast and face checks.
        var footage: [CGImage] = []
        var renderLongSide: CGFloat = 480

        static func standard(role: Role, width: Double, height: Double) -> Options {
            var o = Options()
            o.role = role
            if height > width * 1.1 {
                // TikTok / Reels UI: caption + buttons cover the bottom third and the right rail.
                o.safe = (0.08, 0.10, 0.08, 0.30)
            } else {
                o.safe = (0.05, 0.05, 0.05, 0.05)  // EBU R95 graphics-safe
            }
            return o
        }
    }

    struct Report: Sendable {
        var issues: [Issue] = []
        var frames: Int = 0
        var entranceSeconds: Double?
        var holdFrame: Int?
        var errors: [Issue] { issues.filter { $0.severity == .error } }
    }

    typealias JSON = [String: Any]

    // MARK: - Pass 1: keyframes

    static func motion(_ data: Data) -> [Issue] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? JSON else {
            return [Issue(severity: .error, rule: "invalid", message: "Not JSON.")]
        }
        var issues: [Issue] = []
        do { _ = try LottieAnimation.from(data: data) } catch {
            issues.append(Issue(severity: .error, rule: "invalid", message: "lottie-ios cannot read it: \(error.localizedDescription)"))
        }
        let w = (root["w"] as? Double) ?? 1920, h = (root["h"] as? Double) ?? 1080
        let fps = (root["fr"] as? Double) ?? 30
        let op = (root["op"] as? Double) ?? 0
        let diag = (w * w + h * h).squareRoot()
        var layerLists: [[JSON]] = [root["layers"] as? [JSON] ?? []]
        for asset in root["assets"] as? [JSON] ?? [] { if let l = asset["layers"] as? [JSON] { layerLists.append(l) } }
        if containsKey("x", in: root, where: { $0 is String }) {
            issues.append(Issue(severity: .error, rule: "expression", message: "After Effects expressions do not run in lottie-ios; bake them to keyframes."))
        }
        for layers in layerLists {
            for layer in layers {
                let name = layer["nm"] as? String ?? "layer"
                let display = String(name.split(separator: "|").first ?? "")
                let tags = Set(name.split(separator: "|").dropFirst().map { String($0.split(separator: "=").first ?? "") })
                if layer["ef"] != nil { issues.append(Issue(severity: .warning, rule: "effects", layer: display, message: "Layer effects are ignored by lottie-ios.")) }
                if (layer["ddd"] as? Int) == 1 { issues.append(Issue(severity: .warning, rule: "3d", layer: display, message: "3D layers render flat in lottie-ios.")) }
                if let t = layer["t"] as? JSON {
                    for doc in ((t["d"] as? JSON)?["k"] as? [JSON]) ?? [] {
                        if let font = (doc["s"] as? JSON)?["f"] as? String, !fontAvailable(font) {
                            issues.append(Issue(severity: .error, rule: "missing-font", layer: display, message: "Font \(font) is not installed; text would fall back to the system font."))
                            break
                        }
                    }
                    for animator in t["a"] as? [JSON] ?? [] {
                        let props = Set(((animator["a"] as? JSON) ?? [:]).keys)
                        if !props.subtracting(["o", "fc", "sc", "sw", "t"]).isEmpty {
                            issues.append(Issue(severity: .warning, rule: "text-animator", layer: display,
                                                message: "lottie-ios only animates opacity, colour and tracking per character; per-character position/scale/rotation is ignored. Use one text layer per word."))
                        }
                    }
                }
                var props: [(String, JSON)] = []
                if let ks = layer["ks"] as? JSON { for k in ["o", "p", "s", "r"] { if let p = ks[k] as? JSON { props.append((k, p)) } } }
                collectShapeProps(layer["shapes"] as? [JSON] ?? [], into: &props)
                for (key, prop) in props {
                    issues += analyse(prop, key: key, layer: display, tags: tags, diag: diag, fps: fps, op: op)
                }
            }
        }
        return issues
    }

    private static func collectShapeProps(_ items: [JSON], into props: inout [(String, JSON)]) {
        for item in items {
            switch item["ty"] as? String {
            case "gr": collectShapeProps(item["it"] as? [JSON] ?? [], into: &props)
            case "tr": for k in ["o", "p", "s", "r"] { if let p = item[k] as? JSON { props.append((k, p)) } }
            case "tm": for k in ["s", "e"] { if let p = item[k] as? JSON { props.append(("trim", p)) } }
            case "rc", "el": if let p = item["s"] as? JSON { props.append(("size", p)) }
            case "st": if let p = item["w"] as? JSON { props.append(("strokeWidth", p)) }
            default: break
            }
        }
    }

    private static func containsKey(_ key: String, in value: Any, where match: (Any) -> Bool) -> Bool {
        if let dict = value as? JSON {
            if let v = dict[key], match(v), dict["k"] != nil { return true }
            return dict.values.contains { containsKey(key, in: $0, where: match) }
        }
        if let array = value as? [Any] { return array.contains { containsKey(key, in: $0, where: match) } }
        return false
    }

    static func fontAvailable(_ name: String) -> Bool {
        let font = CTFontCreateWithName(name as CFString, 12, nil)
        return (CTFontCopyPostScriptName(font) as String) == name
    }

    /// A keyframe segment with its easing curve.
    struct Segment {
        var t0: Double, t1: Double
        var v0: [Double], v1: [Double]
        var hold: Bool
        var out: (Double, Double), into: (Double, Double)

        var isLinear: Bool { !hold && abs(out.0 - out.1) < 0.01 && abs(into.0 - into.1) < 0.01 }

        /// Eased progress 0…1 at normalised time x.
        func progress(_ x: Double) -> Double {
            if hold { return x >= 1 ? 1 : 0 }
            return LottieLint.bezier(x, out.0, out.1, into.0, into.1)
        }
    }

    static func segments(_ prop: JSON) -> [Segment] {
        guard (prop["a"] as? Int) == 1 || (prop["a"] as? Bool) == true, let keys = prop["k"] as? [JSON], keys.count > 1 else { return [] }
        var out: [Segment] = []
        for (a, b) in zip(keys, keys.dropFirst()) {
            guard let t0 = (a["t"] as? NSNumber)?.doubleValue, let t1 = (b["t"] as? NSNumber)?.doubleValue,
                  let v0 = numbers(a["s"]), let v1 = numbers(b["s"]) ?? numbers(a["e"]), t1 > t0 else { continue }
            let o = a["o"] as? JSON, i = a["i"] as? JSON
            out.append(Segment(
                t0: t0, t1: t1, v0: v0, v1: v1,
                hold: (a["h"] as? NSNumber)?.intValue == 1,
                out: (first(o?["x"]) ?? 0, first(o?["y"]) ?? 0),
                into: (first(i?["x"]) ?? 1, first(i?["y"]) ?? 1)
            ))
        }
        return out
    }

    private static func numbers(_ v: Any?) -> [Double]? {
        if let a = v as? [NSNumber] { return a.map(\.doubleValue) }
        if let n = v as? NSNumber { return [n.doubleValue] }
        return nil
    }

    private static func first(_ v: Any?) -> Double? {
        if let a = v as? [NSNumber] { return a.first?.doubleValue }
        return (v as? NSNumber)?.doubleValue
    }

    /// cubic-bezier(x1, y1, x2, y2) evaluated at x.
    static func bezier(_ x: Double, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> Double {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        func bx(_ s: Double) -> Double { 3 * (1 - s) * (1 - s) * s * x1 + 3 * (1 - s) * s * s * x2 + s * s * s }
        func by(_ s: Double) -> Double { 3 * (1 - s) * (1 - s) * s * y1 + 3 * (1 - s) * s * s * y2 + s * s * s }
        var lo = 0.0, hi = 1.0, s = x
        for _ in 0..<40 {
            s = (lo + hi) / 2
            if bx(s) < x { lo = s } else { hi = s }
        }
        return by(s)
    }

    /// Normalises a change so 1.0 means "a lot" for that property.
    private static func magnitude(_ key: String, _ a: [Double], _ b: [Double], diag: Double) -> Double {
        let dims = min(a.count, b.count, key == "p" ? 2 : 3)
        var d = 0.0
        for i in 0..<dims { d = max(d, abs(b[i] - a[i])) }
        switch key {
        case "o", "trim": return d / 100
        case "s": return d / 100
        case "r": return d / 90
        case "strokeWidth": return d / (diag * 0.05)
        default: return d / diag * 4  // position / size: a quarter of the diagonal == 1
        }
    }

    private static func analyse(_ prop: JSON, key: String, layer: String, tags: Set<String>, diag: Double, fps: Double, op: Double) -> [Issue] {
        var segs = segments(prop)
        guard !segs.isEmpty else { return [] }
        var issues: [Issue] = []
        let exempt = tags.contains("blink") || tags.contains("cut")
        // Springs and other baked curves are sampled every frame with linear segments: merge them.
        var merged: [Segment] = []
        var i = 0
        while i < segs.count {
            var s = segs[i]
            if s.isLinear, s.t1 - s.t0 <= 1 {
                var j = i
                while j + 1 < segs.count, segs[j + 1].isLinear, segs[j + 1].t1 - segs[j + 1].t0 <= 1 { j += 1 }
                if j > i {
                    s = Segment(t0: segs[i].t0, t1: segs[j].t1, v0: segs[i].v0, v1: segs[j].v1, hold: false, out: (0.3, 0.6), into: (0.4, 1))
                    let peak = segs[i...j].map(\.v1).flatMap { $0 }.max() ?? 0
                    if key == "s", let target = s.v1.first, target > 0, (peak - target) / target > 0.12 {
                        issues.append(Issue(severity: .warning, rule: "overshoot", layer: layer, frame: Int(s.t0),
                                            message: "Spring overshoots \(Int(((peak - target) / target) * 100))% (keep it under 12%)."))
                    }
                    i = j
                }
            }
            merged.append(s)
            i += 1
        }
        segs = merged
        if let last = segs.last, op > 0, last.t1 > op + 1, !exempt {
            issues.append(Issue(severity: .warning, rule: "after-end", layer: layer, frame: Int(last.t1), message: "Keyframes run past the end of the animation."))
        }
        for (n, s) in segs.enumerated() {
            let change = magnitude(key, s.v0, s.v1, diag: diag)
            guard change > 0.0005 else { continue }
            let seconds = (s.t1 - s.t0) / fps
            if s.hold {
                if !exempt, (key == "o" && change > 0.5) || (key == "p" && change > 0.2) || (key == "s" && change > 0.3) {
                    issues.append(Issue(severity: .error, rule: "pop", layer: layer, frame: Int(s.t1),
                                        message: "\(key) jumps in one frame (hold keyframe); animate it over 0.2–0.4 s."))
                }
                continue
            }
            if s.isLinear, key != "r", !exempt, change / max(seconds, 0.001) > 0.08, seconds < 3 {
                issues.append(Issue(severity: .warning, rule: "linear", layer: layer, frame: Int(s.t0),
                                    message: "\(key) moves on a linear curve over \(String(format: "%.2f", seconds)) s; ease it (expo-out to enter, cubic-in to leave)."))
            }
            if seconds < 0.13, change > 0.15, !exempt {
                issues.append(Issue(severity: .error, rule: "too-fast", layer: layer, frame: Int(s.t0),
                                    message: "\(key) changes \(Int(change * 100))% in \(Int(seconds * 1000)) ms; under ~130 ms reads as a pop."))
            }
            if key == "o", !exempt {
                // Steepest opacity step between two frames.
                var worst = 0.0
                let frames = max(1, Int((s.t1 - s.t0).rounded()))
                for f in 0..<frames {
                    let a = s.progress(Double(f) / Double(frames)), b = s.progress(Double(f + 1) / Double(frames))
                    worst = max(worst, abs(b - a) * change)
                }
                if worst > 0.45 {
                    issues.append(Issue(severity: .error, rule: "opacity-pop", layer: layer, frame: Int(s.t0),
                                        message: "Opacity changes \(Int(worst * 100))% between two frames; use a cubic-out fade of 0.25 s or more."))
                }
            }
            if key == "s", s.v1.first ?? 0 > 0 {
                var peak = 0.0
                for f in 0...20 { peak = max(peak, s.progress(Double(f) / 20)) }
                let target = s.v1[0], start = s.v0[0]
                let over = (peak - 1) * abs(target - start) / max(abs(target), 1)
                if over > 0.12 {
                    issues.append(Issue(severity: .warning, rule: "overshoot", layer: layer, frame: Int(s.t0),
                                        message: "Scale overshoots \(Int(over * 100))%; keep overshoot under 12%."))
                }
            }
            if n + 1 < segs.count {
                let next = segs[n + 1]
                guard !next.hold, abs(next.t0 - s.t1) < 0.5 else { continue }
                let vA = velocityAtEnd(s, key: key, diag: diag, fps: fps)
                let vB = velocityAtStart(next, key: key, diag: diag, fps: fps)
                let big = max(abs(vA), abs(vB))
                if big > 0.6, !exempt {
                    let jump = abs(vA - vB) / big
                    if jump > 0.6 {
                        issues.append(Issue(severity: .warning, rule: "velocity-jump", layer: layer, frame: Int(s.t1),
                                            message: "\(key) speed jumps from \(String(format: "%.2f", vA)) to \(String(format: "%.2f", vB)) per second at this keyframe; ease into and out of it."))
                    }
                }
            }
        }
        return issues
    }

    private static func signedChange(_ s: Segment, key: String, diag: Double) -> Double {
        let d = (s.v1.first ?? 0) - (s.v0.first ?? 0)
        let d2 = s.v1.count > 1 && s.v0.count > 1 ? s.v1[1] - s.v0[1] : 0
        let dominant = abs(d) >= abs(d2) ? d : d2
        let scale = magnitude(key, s.v0, s.v1, diag: diag) / max(abs(dominant), 1e-9)
        return dominant * scale
    }

    private static func velocityAtEnd(_ s: Segment, key: String, diag: Double, fps: Double) -> Double {
        let slope = abs(1 - s.into.0) < 1e-6 ? 0 : (1 - s.into.1) / (1 - s.into.0)
        return signedChange(s, key: key, diag: diag) * slope / ((s.t1 - s.t0) / fps)
    }

    private static func velocityAtStart(_ s: Segment, key: String, diag: Double, fps: Double) -> Double {
        let slope = abs(s.out.0) < 1e-6 ? (s.out.1 > 0 ? 10 : 0) : s.out.1 / s.out.0
        return signedChange(s, key: key, diag: diag) * slope / ((s.t1 - s.t0) / fps)
    }

    // MARK: - Pass 2: rendered frames

    /// A rendered frame as premultiplied RGBA bytes.
    struct Raster {
        let width: Int, height: Int
        var bytes: [UInt8]

        func alpha(_ x: Int, _ y: Int) -> UInt8 { bytes[(y * width + x) * 4 + 3] }
    }

    @MainActor
    static func render(_ data: Data, options: Options) async -> Report {
        var report = Report()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("lottie-lint-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        guard let root = try? JSONSerialization.jsonObject(with: data) as? JSON,
              let w = root["w"] as? Double, let h = root["h"] as? Double, let op = (root["op"] as? NSNumber)?.intValue else {
            report.issues.append(Issue(severity: .error, rule: "invalid", message: "Not a Lottie composition."))
            return report
        }
        let fps = (root["fr"] as? Double) ?? 30
        let hold = LottieTemplateBinder.holdFrame(root)
        report.holdFrame = hold
        report.frames = op
        let scale = min(1, options.renderLongSide / CGFloat(max(w, h)))
        let size = CGSize(width: (CGFloat(w) * scale).rounded(), height: (CGFloat(h) * scale).rounded())
        let textNames = textLayerNames(root)

        // Full render, text-only render, and one render per text layer at the hold frame.
        let all = await frames(data, size: size, dir: dir, name: "all", count: op)
        let textOnly = await frames(variant(root, keep: { $0["ty"] as? Int == 5 }), size: size, dir: dir, name: "text", count: op)
        guard all.count == op, textOnly.count == op else {
            report.issues.append(Issue(severity: .error, rule: "render", message: "lottie-ios could not render every frame."))
            return report
        }
        let W = Int(size.width), H = Int(size.height)
        let px = Double(W * H)

        // Background (full templates): the colour of the corners in the hold frame.
        func foreground(_ r: Raster, bg: [UInt8]?) -> (Int, Int, Int, Int, Int) {  // count, minX, minY, maxX, maxY
            var n = 0, x0 = Int.max, y0 = Int.max, x1 = -1, y1 = -1
            for y in 0..<r.height {
                for x in 0..<r.width {
                    let i = (y * r.width + x) * 4
                    let on: Bool
                    if let bg {
                        on = abs(Int(r.bytes[i]) - Int(bg[0])) + abs(Int(r.bytes[i + 1]) - Int(bg[1])) + abs(Int(r.bytes[i + 2]) - Int(bg[2])) > 45
                    } else {
                        on = r.bytes[i + 3] > 26
                    }
                    if on { n += 1; x0 = min(x0, x); y0 = min(y0, y); x1 = max(x1, x); y1 = max(y1, y) }
                }
            }
            return (n, x0, y0, x1, y1)
        }

        // 1. Frame-to-frame pops and flashing (whole picture).
        if options.role != .transition {
            var changes: [Double] = []
            for f in 1..<op {
                let a = all[f - 1].bytes, b = all[f].bytes
                var changed = 0
                var i = 0
                while i < a.count {
                    let d = max(abs(Int(a[i]) - Int(b[i])), abs(Int(a[i + 1]) - Int(b[i + 1])), abs(Int(a[i + 2]) - Int(b[i + 2])), abs(Int(a[i + 3]) - Int(b[i + 3])))
                    if d > 90 { changed += 1 }
                    i += 4
                }
                changes.append(Double(changed) / px)
            }
            for (f, c) in changes.enumerated() where c > 0.16 {
                report.issues.append(Issue(severity: .error, rule: "frame-pop", frame: f + 1,
                                           message: "\(Int(c * 100))% of the picture changes sharply between two frames."))
            }
            // Flashing (WCAG 2.3.1): the picture's brightness swinging up and down by 4 %+ more than three
            // times in one second. (A counter changing digits is not a flash.)
            let coverage = all.map { r -> Double in
                var sum = 0.0
                var i = 0
                while i < r.bytes.count { sum += Double(r.bytes[i]) * 0.2126 + Double(r.bytes[i + 1]) * 0.7152 + Double(r.bytes[i + 2]) * 0.0722; i += 16 }
                return sum / (Double(r.bytes.count / 16) * 255)
            }
            let window = Int(fps)
            var f = 0
            while f + window < coverage.count {
                var reversals = 0, dir = 0
                for g in f..<(f + window) {
                    let d = coverage[g + 1] - coverage[g]
                    guard abs(d) > 0.04 else { continue }
                    let s = d > 0 ? 1 : -1
                    if dir != 0, s != dir { reversals += 1 }
                    dir = s
                }
                if reversals > 6 {
                    report.issues.append(Issue(severity: .error, rule: "flashing", frame: f, message: "Text flickers more than three times in one second."))
                    break
                }
                f += window
            }
        }

        // 2. Text inside the safe area and on the canvas while it is meant to be read.
        let exitStart = op - Int((fps * 0.45).rounded())
        let readFrom = hold ?? op / 2
        let sx0 = Int(options.safe.l * Double(W)), sy0 = Int(options.safe.t * Double(H))
        let sx1 = W - Int(options.safe.r * Double(W)), sy1 = H - Int(options.safe.b * Double(H))
        if options.role != .transition, readFrom < exitStart {
            var reported = Set<String>()
            for f in stride(from: readFrom, to: exitStart, by: max(1, (exitStart - readFrom) / 6)) {
                let (n, x0, y0, x1, y1) = foreground(textOnly[f], bg: nil)
                guard n > 0 else { continue }
                if x0 <= 0 || y0 <= 0 || x1 >= W - 1 || y1 >= H - 1, !reported.contains("clip") {
                    reported.insert("clip")
                    report.issues.append(Issue(severity: .error, rule: "off-canvas", frame: f, message: "Text is cut off at the edge of the frame."))
                }
                let tol = 2
                if x0 < sx0 - tol || y0 < sy0 - tol || x1 > sx1 + tol || y1 > sy1 + tol, !reported.contains("safe") {
                    reported.insert("safe")
                    report.issues.append(Issue(severity: .error, rule: "safe-area", frame: f,
                                               message: "Text leaves the safe area (text box \(x0),\(y0)–\(x1),\(y1) of \(W)×\(H); safe \(sx0),\(sy0)–\(sx1),\(sy1))."))
                }
            }

            // 3. Entrance timing and settling.
            // Entrance timing from the summed alpha (a faint 10 % fade already counts as "covered" pixels).
            func ink(_ r: Raster) -> Double { stride(from: 3, to: r.bytes.count, by: 4).reduce(0.0) { $0 + Double(r.bytes[$1]) } }
            let target = Double(foreground(textOnly[readFrom], bg: nil).0)
            let targetInk = ink(textOnly[readFrom])
            if target > 0 {
                let reached = (0...readFrom).first { ink(textOnly[$0]) >= targetInk * 0.95 } ?? readFrom
                report.entranceSeconds = Double(reached) / fps
                if Double(reached) / fps > 2.2 {
                    report.issues.append(Issue(severity: .warning, rule: "slow-entrance", frame: reached,
                                               message: "Text takes \(String(format: "%.1f", Double(reached) / fps)) s to arrive; keep entrances under ~1.5 s."))
                }
            }
            let a = textOnly[readFrom].bytes, b = textOnly[min(op - 1, readFrom + 4)].bytes
            var moving = 0
            var i = 3
            while i < a.count { if abs(Int(a[i]) - Int(b[i])) > 120 { moving += 1 }; i += 4 }
            if Double(moving) / max(1, target) > 0.25 {
                report.issues.append(Issue(severity: .error, rule: "unsettled", frame: readFrom,
                                           message: "Text is still moving at the hold point; the entrance should land before it."))
            }

            // 4. Text overlapping text.
            var boxes: [(String, CGRect)] = []
            for name in textNames {
                let only = variant(root, keep: { ($0["nm"] as? String) == name })
                guard let r = await frames(only, size: size, dir: dir, name: "one", count: 1, at: readFrom).first else { continue }
                let (n, x0, y0, x1, y1) = foreground(r, bg: nil)
                if n > 4 { boxes.append((name, CGRect(x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1))) }
            }
            for i in boxes.indices {
                for j in boxes.indices where j > i {
                    let inter = boxes[i].1.intersection(boxes[j].1)
                    guard !inter.isNull else { continue }
                    let smaller = min(boxes[i].1.width * boxes[i].1.height, boxes[j].1.width * boxes[j].1.height)
                    if inter.width * inter.height > smaller * 0.08 {
                        report.issues.append(Issue(severity: .error, rule: "text-overlap", layer: short(boxes[i].0) + " × " + short(boxes[j].0), frame: readFrom,
                                                   message: "Two text layers overlap by \(Int(inter.width * inter.height / smaller * 100))%."))
                    }
                }
            }

            // 5. Contrast of every text layer against what is behind it (worst of the footage samples).
            let behind = all[readFrom]
            let bgVariant = await frames(variant(root, keep: { $0["ty"] as? Int != 5 }), size: size, dir: dir, name: "bg", count: 1, at: readFrom).first
            for name in textNames {
                guard let color = textColor(root, name: name),
                      let r = await frames(variant(root, keep: { ($0["nm"] as? String) == name }), size: size, dir: dir, name: "c", count: 1, at: readFrom).first
                else { continue }
                var lums: [Double] = []
                let backgrounds = options.role == .overlay && !options.footage.isEmpty ? options.footage.compactMap { raster($0, size: size) } : [nil]
                for footage in backgrounds {
                    var i = 0
                    while i < r.bytes.count {
                        if r.bytes[i + 3] > 200, let bg = bgVariant {
                            let a = Double(bg.bytes[i + 3]) / 255
                            var rgb = (0..<3).map { Double(bg.bytes[i + $0]) / 255 }
                            if a < 0.99 {
                                let under = footage.map { f in (0..<3).map { Double(f.bytes[i + $0]) / 255 } } ?? [0.5, 0.5, 0.5]
                                rgb = (0..<3).map { rgb[$0] + under[$0] * (1 - a) }
                            }
                            lums.append(luminance(rgb))
                        }
                        i += 4
                    }
                }
                _ = behind
                let visible = stride(from: 3, to: r.bytes.count, by: 4).reduce(0) { $0 + (r.bytes[$1] > 128 ? 1 : 0) }
                let text = (textDoc(root, name: name)?["t"] as? String) ?? ""
                let startsLater = (layerIn(root, name: name) ?? 0) > readFrom
                if visible < 8, !startsLater, !text.trimmingCharacters(in: .whitespaces).isEmpty {
                    report.issues.append(Issue(severity: .error, rule: "invisible-text", layer: short(name), frame: readFrom,
                                               message: "\"\(text.prefix(30))\" is not visible when it should be read (hidden by a matte, off the canvas, or transparent)."))
                    continue
                }
                guard lums.count > 8 else { continue }
                lums.sort()
                let textLum = luminance(color)
                // The 10th-worst percentile of the background behind the glyphs.
                let worstLow = lums[lums.count / 10], worstHigh = lums[lums.count * 9 / 10]
                let ratio = min(contrast(textLum, worstLow), contrast(textLum, worstHigh))
                let large = (textSize(root, name: name) ?? 40) / (min(w, h) / 1080) >= 44
                let need = large ? 3.0 : 4.5
                if ratio < need {
                    report.issues.append(Issue(severity: .error, rule: "contrast", layer: short(name), frame: readFrom,
                                               message: "Contrast \(String(format: "%.1f", ratio)):1 against what is behind it (needs \(need):1)."))
                }
            }

            // 6. Faces under the graphic (overlays over footage).
            if options.role == .overlay {
                for (k, frame) in options.footage.enumerated() {
                    for face in faces(in: frame) {
                        let rect = CGRect(x: face.minX * CGFloat(W), y: (1 - face.maxY) * CGFloat(H), width: face.width * CGFloat(W), height: face.height * CGFloat(H))
                        let (n, x0, y0, x1, y1) = foreground(all[readFrom], bg: nil)
                        guard n > 0 else { continue }
                        let inter = rect.intersection(CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0))
                        if !inter.isNull, inter.width * inter.height > rect.width * rect.height * 0.15 {
                            report.issues.append(Issue(severity: .warning, rule: "covers-face", frame: readFrom,
                                                       message: "The graphic covers \(Int(inter.width * inter.height / (rect.width * rect.height) * 100))% of a face in footage sample \(k + 1)."))
                        }
                    }
                }
            }
        }

        // 7. Nothing left on screen at the end (overlays) / the graphic has finished moving (full cards).
        if options.role != .transition {
            let last = foreground(textOnly[op - 1], bg: nil).0
            if Double(last) / px > 0.002 {
                report.issues.append(Issue(severity: .error, rule: "unfinished", frame: op - 1, message: "Text is still visible in the last frame; it should have exited."))
            }
        } else {
            let last = foreground(all[op - 1], bg: nil).0
            if Double(last) / px > 0.002 {
                report.issues.append(Issue(severity: .error, rule: "unfinished", frame: op - 1, message: "The transition still covers the picture in its last frame."))
            }
            let mid = (0..<op).map { Double(foreground(all[$0], bg: nil).0) / px }.max() ?? 0
            if mid < 0.97 {
                report.issues.append(Issue(severity: .error, rule: "no-cover", message: "The transition never covers the whole frame (max \(Int(mid * 100))%), so the cut shows."))
            }
        }
        return report
    }

    /// Quick layout check for a filled-in template (apply time): text inside the safe area, on the canvas and
    /// not overlapping other text, at the hold frame only. The full `render` pass is for the harness.
    @MainActor
    static func layout(_ data: Data, options: Options) async -> [Issue] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? JSON,
              let w = root["w"] as? Double, let h = root["h"] as? Double, let op = (root["op"] as? NSNumber)?.intValue else { return [] }
        let hold = LottieTemplateBinder.holdFrame(root) ?? op / 2
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("lottie-layout-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let scale = min(1, options.renderLongSide / CGFloat(max(w, h)))
        let size = CGSize(width: (CGFloat(w) * scale).rounded(), height: (CGFloat(h) * scale).rounded())
        let W = Int(size.width), H = Int(size.height)
        var issues: [Issue] = []
        var boxes: [(String, CGRect)] = []
        for name in textLayerNames(root) {
            guard let r = await frames(variant(root, keep: { ($0["nm"] as? String) == name }), size: size, dir: dir, name: "l", count: 1, at: hold).first
            else { continue }
            var x0 = Int.max, y0 = Int.max, x1 = -1, y1 = -1
            for y in 0..<H { for x in 0..<W where r.bytes[(y * W + x) * 4 + 3] > 26 { x0 = min(x0, x); y0 = min(y0, y); x1 = max(x1, x); y1 = max(y1, y) } }
            guard x1 >= 0 else { continue }
            if x0 <= 0 || y0 <= 0 || x1 >= W - 1 || y1 >= H - 1 {
                issues.append(Issue(severity: .error, rule: "off-canvas", layer: short(name), frame: hold, message: "\(short(name)) is cut off at the edge of the frame."))
            } else if x0 < Int(options.safe.l * Double(W)) - 2 || y0 < Int(options.safe.t * Double(H)) - 2
                        || x1 > W - Int(options.safe.r * Double(W)) + 2 || y1 > H - Int(options.safe.b * Double(H)) + 2 {
                issues.append(Issue(severity: .error, rule: "safe-area", layer: short(name), frame: hold, message: "\(short(name)) leaves the safe area."))
            }
            boxes.append((name, CGRect(x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1)))
        }
        for i in boxes.indices {
            for j in boxes.indices where j > i {
                let inter = boxes[i].1.intersection(boxes[j].1)
                guard !inter.isNull else { continue }
                let smaller = min(boxes[i].1.width * boxes[i].1.height, boxes[j].1.width * boxes[j].1.height)
                if inter.width * inter.height > smaller * 0.08 {
                    issues.append(Issue(severity: .error, rule: "text-overlap", layer: short(boxes[i].0) + " × " + short(boxes[j].0), frame: hold,
                                        message: "\(short(boxes[i].0)) and \(short(boxes[j].0)) overlap."))
                }
            }
        }
        return issues
    }

    // MARK: helpers

    static func luminance(_ rgb: [Double]) -> Double {
        func lin(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(rgb[0]) + 0.7152 * lin(rgb[1]) + 0.0722 * lin(rgb[2])
    }

    static func contrast(_ a: Double, _ b: Double) -> Double { (max(a, b) + 0.05) / (min(a, b) + 0.05) }

    private static func short(_ name: String) -> String { String(name.split(separator: "|").first ?? "") }

    private static func textLayerNames(_ root: JSON) -> [String] {
        var names: [String] = []
        func walk(_ layers: [JSON]) { for l in layers where l["ty"] as? Int == 5 { if let n = l["nm"] as? String { names.append(n) } } }
        walk(root["layers"] as? [JSON] ?? [])
        for a in root["assets"] as? [JSON] ?? [] { walk(a["layers"] as? [JSON] ?? []) }
        return names
    }

    private static func textDoc(_ root: JSON, name: String) -> JSON? {
        var found: JSON?
        func walk(_ layers: [JSON]) {
            for l in layers where (l["nm"] as? String) == name {
                found = (((l["t"] as? JSON)?["d"] as? JSON)?["k"] as? [JSON])?.last?["s"] as? JSON
            }
        }
        walk(root["layers"] as? [JSON] ?? [])
        for a in root["assets"] as? [JSON] ?? [] { walk(a["layers"] as? [JSON] ?? []) }
        return found
    }

    /// The layer's in-point (frame it starts).
    private static func layerIn(_ root: JSON, name: String) -> Int? {
        var found: Int?
        func walk(_ layers: [JSON]) { for l in layers where (l["nm"] as? String) == name { found = (l["ip"] as? NSNumber)?.intValue } }
        walk(root["layers"] as? [JSON] ?? [])
        for a in root["assets"] as? [JSON] ?? [] { walk(a["layers"] as? [JSON] ?? []) }
        return found
    }

    private static func textColor(_ root: JSON, name: String) -> [Double]? {
        (textDoc(root, name: name)?["fc"] as? [NSNumber])?.map(\.doubleValue)
    }

    private static func textSize(_ root: JSON, name: String) -> Double? {
        (textDoc(root, name: name)?["s"] as? NSNumber)?.doubleValue
    }

    /// The composition with only layers matching `keep` visible (others hidden; mattes and nulls stay).
    static func variant(_ root: JSON, keep: (JSON) -> Bool) -> Data {
        func edit(_ layers: [JSON]) -> [JSON] {
            layers.map { layer in
                var layer = layer
                let ty = layer["ty"] as? Int
                let structural = ty == 3 || ty == 0 || (layer["td"] as? Int) == 1
                if !structural, !keep(layer) { layer["hd"] = true }
                return layer
            }
        }
        var root = root
        root["layers"] = edit(root["layers"] as? [JSON] ?? [])
        if var assets = root["assets"] as? [JSON] {
            for i in assets.indices { if let l = assets[i]["layers"] as? [JSON] { assets[i]["layers"] = edit(l) } }
            root["assets"] = assets
        }
        return (try? JSONSerialization.data(withJSONObject: root)) ?? Data()
    }

    private static func variant(_ data: Data, keep: (JSON) -> Bool) -> Data {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? JSON else { return data }
        return variant(root, keep: keep)
    }

    /// Renders `count` frames starting at `at` with the app's Lottie renderer.
    @MainActor
    static func frames(_ data: Data, size: CGSize, dir: URL, name: String, count: Int, at start: Int = 0) async -> [Raster] {
        let url = dir.appendingPathComponent("\(name)-\(UUID().uuidString.prefix(6)).json")
        guard (try? data.write(to: url)) != nil,
              let view = try? await LottieVideoGenerator.loadView(forFileAt: url, target: size),
              let animation = view.animation else { return [] }
        var out: [Raster] = []
        for f in start..<(start + count) {
            guard let image = LottieVideoGenerator.renderFrame(view: view, frame: animation.startFrame + AnimationFrameTime(f), target: size),
                  let r = raster(image, size: size) else { return out }
            out.append(r)
        }
        return out
    }

    /// Renders frames `range` of a Lottie to images (previews, reels).
    @MainActor
    static func images(_ data: Data, size: CGSize, range: Range<Int>, dir: URL) async -> [(Int, CGImage)] {
        let url = dir.appendingPathComponent("img-\(UUID().uuidString.prefix(6)).json")
        guard (try? data.write(to: url)) != nil,
              let view = try? await LottieVideoGenerator.loadView(forFileAt: url, target: size),
              let animation = view.animation else { return [] }
        defer { try? FileManager.default.removeItem(at: url) }
        return range.compactMap { f in
            LottieVideoGenerator.renderFrame(view: view, frame: animation.startFrame + AnimationFrameTime(f), target: size).map { (f, $0) }
        }
    }

    static func raster(_ image: CGImage, size: CGSize) -> Raster? {
        let w = Int(size.width), h = Int(size.height)
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(image, in: CGRect(origin: .zero, size: size))
        // Bitmap memory row 0 is the top of the picture.
        return Raster(width: w, height: h, bytes: bytes)
    }

    /// Normalised face boxes (Vision coordinates, origin bottom-left).
    static func faces(in image: CGImage) -> [CGRect] {
        let request = VNDetectFaceRectanglesRequest()
        try? VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).map(\.boundingBox)
    }
}
