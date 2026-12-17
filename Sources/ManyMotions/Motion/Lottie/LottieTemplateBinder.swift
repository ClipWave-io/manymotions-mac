import CoreText
import Foundation

/// Fills a Lottie motion template (from `motion/lottie`) with a user's text, numbers and colours.
///
/// Templates carry their bindings in layer and shape names: `Display|tag=value|tag=value`.
/// - `txt=key` text layer content (`case=upper`), `fc=slot` text colour, `box` = paragraph text
/// - `num=key` (`pre=`, `suf=`) counts from 0 to the value between its two text keyframes, expo-out
/// - `type=key` (`cps=`) typewriter: one text-selector step per character; `caret=key` follows it
/// - `drop=key.i` removes the layer when the list / sentence has no element `i`
/// - `fitw=k1,k2|pad|al=l|c|font|size|font2|size2|extra` sizes a rect to the widest of its texts;
///   `left=` / `right=` / `after=` / `anchorleft=` move layers with that change
/// - `bar=key.i|max=key` sets a bar's final height; `follow=barN` moves its value label with it
/// - `wordsbox=key|cx|cy|maxw|lh|size|font|hl` lays out `wordslot=key.i` holders as centred lines
/// - `col=slot` on fills / strokes, `trim=key` on a trim path's end
/// - a `hold` marker: `retime` stretches or shortens the composition there
enum LottieTemplateBinder {
    struct BindError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    typealias JSON = [String: Any]

    /// Binds `props` into the template JSON. `frames` retimes the composition when it has a hold marker.
    static func bind(_ source: Data, props: [String: MotionValue], palette: [String: String], frames: Int? = nil) throws -> Data {
        guard var root = try JSONSerialization.jsonObject(with: source) as? JSON else {
            throw BindError(message: "Not a Lottie composition.")
        }
        var context = Context(props: props, palette: palette, fps: (root["fr"] as? Double) ?? 30)
        var layers = root["layers"] as? [JSON] ?? []
        context.bind(&layers)
        root["layers"] = layers
        if var assets = root["assets"] as? [JSON] {
            for i in assets.indices {
                guard var inner = assets[i]["layers"] as? [JSON] else { continue }
                context.bind(&inner)
                assets[i]["layers"] = inner
            }
            root["assets"] = assets
        }
        if let frames { try retime(&root, to: frames) }
        return try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
    }

    /// Frames from the start to the end of the entrance (the hold marker), if the template has one.
    static func holdFrame(_ root: JSON) -> Int? {
        (root["markers"] as? [JSON])?.first { ($0["cm"] as? String) == "hold" }.flatMap { ($0["tm"] as? NSNumber)?.intValue }
    }

    /// Shortest length `retime` accepts: the entrance plus the exit.
    static func minimumFrames(_ data: Data) -> Int? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? JSON, let hold = holdFrame(root),
              let op = (root["op"] as? NSNumber)?.intValue else { return nil }
        let fps = (root["fr"] as? Double) ?? 30
        return min(op, hold + Int((fps * 0.6).rounded()))
    }

    // MARK: - Retiming

    static func retime(_ root: inout JSON, to frames: Int) throws {
        guard let hold = holdFrame(root), let op = (root["op"] as? NSNumber)?.intValue else { return }
        let delta = frames - op
        guard delta != 0 else { return }
        let fps = (root["fr"] as? Double) ?? 30
        guard frames >= hold + Int((fps * 0.6).rounded()) else {
            throw BindError(message: "Too short: this template needs at least \(String(format: "%.1f", Double(hold) / fps + 0.6)) s.")
        }
        func shift(_ value: Any) -> Any {
            if var dict = value as? JSON {
                for (k, v) in dict { dict[k] = shift(v) }
                if let keys = dict["k"] as? [JSON], keys.allSatisfy({ $0["t"] is NSNumber }) {
                    dict["k"] = keys.map { key -> JSON in
                        var key = key
                        if let t = (key["t"] as? NSNumber)?.doubleValue, t > Double(hold) { key["t"] = t + Double(delta) }
                        return key
                    }
                }
                if dict["ty"] != nil, let lop = (dict["op"] as? NSNumber)?.intValue, lop >= op - 1, lop < 50_000 {
                    dict["op"] = lop + delta
                }
                return dict
            }
            if let array = value as? [Any] { return array.map(shift) }
            return value
        }
        for key in ["layers", "assets"] { if let v = root[key] { root[key] = shift(v) } }
        root["op"] = frames
    }

    // MARK: - Binding

    struct Context {
        let props: [String: MotionValue]
        let palette: [String: String]
        let fps: Double
        /// Width change of each fitted plate, keyed by its first text key.
        var widthDelta: [String: Double] = [:]
        var barFraction: [String: (old: Double, new: Double)] = [:]

        mutating func bind(_ layers: inout [JSON]) {
            layers = layers.filter { !shouldDrop($0) }
            // Shapes first: plates fit their text, then layers that sit next to them move.
            for i in layers.indices { bindShapes(&layers[i]) }
            for i in layers.indices { bindBar(&layers[i]) }
            for i in layers.indices { bindText(&layers[i]) }
            layoutWords(&layers)
            for i in layers.indices { bindCaret(&layers[i]) }
            for i in layers.indices { moveWithPlates(&layers[i]) }
            fixIndices(&layers)
        }

        // MARK: values

        func value(_ path: String) -> String? {
            let parts = path.split(separator: ".").map(String.init)
            guard let head = parts.first, let raw = props[head] else { return nil }
            var text: String?
            switch raw {
            case .string(let s): text = s
            case .number(let n): text = Self.format(n)
            case .bool(let b): text = b ? "true" : "false"
            case .list(let items):
                guard parts.count >= 2, let i = Int(parts[1]) else { return items.joined(separator: " ") }
                guard items.indices.contains(i) else { return nil }
                let item = items[i]
                if parts.count >= 3 {
                    let pair = Self.pair(item)
                    return parts[2] == "value" ? pair.value : pair.label
                }
                return item
            }
            if parts.count >= 2, let i = Int(parts[1]), let text {
                let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
                return words.indices.contains(i) ? words[i] : nil
            }
            return text
        }

        func number(_ path: String) -> Double? {
            guard let text = value(path) else { return nil }
            let cleaned = text.filter { $0.isNumber || $0 == "." || $0 == "-" }
            return Double(cleaned)
        }

        static func pair(_ item: String) -> (label: String, value: String) {
            for sep in [":", "|", "="] {
                if let r = item.range(of: sep, options: .backwards) {
                    return (item[..<r.lowerBound].trimmingCharacters(in: .whitespaces),
                            item[r.upperBound...].trimmingCharacters(in: .whitespaces))
                }
            }
            return (item, "")
        }

        static func format(_ n: Double, decimals: Int = 0) -> String {
            let f = NumberFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.numberStyle = .decimal
            f.usesGroupingSeparator = abs(n) >= 10_000
            f.groupingSeparator = ","
            f.minimumFractionDigits = decimals
            f.maximumFractionDigits = decimals
            return f.string(from: NSNumber(value: n)) ?? "\(n)"
        }

        func color(_ slot: String) -> [Double]? {
            guard let hex = (props[slot].flatMap { if case .string(let s) = $0 { s } else { nil } }) ?? palette[slot] else { return nil }
            return Self.rgb(hex)
        }

        static func rgb(_ hex: String) -> [Double]? {
            var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            if s.hasPrefix("#") { s.removeFirst() }
            guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
            return [Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255, 1]
        }

        // MARK: tags

        static func tags(_ name: String?) -> [String: String] {
            guard let name else { return [:] }
            var out: [String: String] = [:]
            for part in name.split(separator: "|").dropFirst() {
                let kv = part.split(separator: "=", maxSplits: 1).map(String.init)
                out[kv[0]] = kv.count > 1 ? kv[1] : ""
            }
            return out
        }

        func shouldDrop(_ layer: JSON) -> Bool {
            guard let key = Self.tags(layer["nm"] as? String)["drop"] else { return false }
            return value(key) == nil
        }

        // MARK: text

        mutating func bindText(_ layer: inout JSON) {
            let tags = Self.tags(layer["nm"] as? String)
            guard var t = layer["t"] as? JSON, var d = t["d"] as? JSON, var docs = d["k"] as? [JSON] else { return }
            func edit(_ body: (inout JSON) -> Void) {
                docs = docs.map { var doc = $0; var s = doc["s"] as? JSON ?? [:]; body(&s); doc["s"] = s; return doc }
            }
            if let key = tags["txt"] ?? tags["type"], var text = value(key) {
                if tags["case"] == "upper" { text = text.uppercased() }
                edit { $0["t"] = text }
            }
            if let slot = tags["fc"], let rgb = color(slot) { edit { $0["fc"] = Array(rgb.prefix(3)) } }
            if let key = tags["num"], let target = number(key), docs.count >= 2,
               let t0 = (docs.first?["t"] as? NSNumber)?.intValue, let t1 = (docs.last?["t"] as? NSNumber)?.intValue, t1 > t0 {
                let raw = value(key) ?? ""
                let decimals = raw.split(separator: ".").dropFirst().first.map { $0.filter(\.isNumber).count } ?? 0
                let pre = tags["pre"].flatMap(value) ?? ""
                let suf = tags["suf"].flatMap(value) ?? ""
                let base = docs[0]["s"] as? JSON ?? [:]
                docs = (t0...t1).map { frame in
                    let p = Double(frame - t0) / Double(t1 - t0)
                    let eased = p >= 1 ? 1 : (1 - pow(2, -10 * p)) / (1 - pow(2, -10))
                    var s = base
                    s["t"] = pre + Self.format(target * min(1, eased), decimals: decimals) + suf
                    return ["s": s, "t": frame]
                }
            }
            if let key = tags["type"], let text = value(key), var animators = t["a"] as? [JSON], !animators.isEmpty,
               var selector = animators[0]["s"] as? JSON {
                let cps = Double(tags["cps"] ?? "") ?? 20
                let start = (((selector["s"] as? JSON)?["k"] as? [JSON])?.first?["t"] as? NSNumber)?.doubleValue ?? 0
                let count = text.count
                var keys: [JSON] = (0...count).map { i in
                    ["t": start + (Double(i) * fps / cps).rounded(), "s": [Double(i)], "h": 1]
                }
                keys[keys.count - 1].removeValue(forKey: "h")
                selector["s"] = ["a": 1, "k": keys]
                animators[0]["s"] = selector
                t["a"] = animators
            }
            d["k"] = docs
            t["d"] = d
            layer["t"] = t
        }

        // MARK: shapes

        mutating func bindShapes(_ layer: inout JSON) {
            guard var shapes = layer["shapes"] as? [JSON] else { return }
            for i in shapes.indices { bindShapeItem(&shapes[i]) }
            layer["shapes"] = shapes
        }

        mutating func bindShapeItem(_ item: inout JSON) {
            let tags = Self.tags(item["nm"] as? String)
            if let slot = tags["col"], let rgb = color(slot), var c = item["c"] as? JSON {
                c["k"] = rgb
                item["c"] = c
            }
            if let key = tags["trim"], let target = number(key), var e = item["e"] as? JSON, var keys = e["k"] as? [JSON], !keys.isEmpty {
                keys[keys.count - 1]["s"] = [min(100, max(0, target))]
                e["k"] = keys
                item["e"] = e
            }
            if var items = item["it"] as? [JSON] {
                for i in items.indices { bindShapeItem(&items[i]) }
                if let keys = tags["fitw"], let width = fittedWidth(keys: keys, tags: tags),
                   let r = items.firstIndex(where: { ($0["ty"] as? String) == "rc" }),
                   var size = items[r]["s"] as? JSON, var wh = size["k"] as? [Double], wh.count == 2 {
                    let old = wh[0]
                    wh[0] = width
                    size["k"] = wh
                    items[r]["s"] = size
                    if tags["al"] == "l", var p = items[r]["p"] as? JSON {
                        p["k"] = [width / 2, ((p["k"] as? [Double]) ?? [0, 0])[1]]
                        items[r]["p"] = p
                    }
                    let first = String(keys.split(separator: ",").first ?? "")
                    widthDelta[first] = width - old
                }
                item["it"] = items
            }
        }

        func fittedWidth(keys: String, tags: [String: String]) -> Double? {
            let pad = Double(tags["pad"] ?? "") ?? 0
            let extra = Double(tags["extra"] ?? "") ?? 0
            var widest = 0.0
            var found = false
            for (n, key) in keys.split(separator: ",").map(String.init).enumerated() {
                guard let text = value(key) else { continue }
                found = true
                let font = (n == 0 ? tags["font"] : tags["font2"] ?? tags["font"]) ?? "Poppins-Bold"
                let size = Double((n == 0 ? tags["size"] : tags["size2"] ?? tags["size"]) ?? "") ?? 40
                widest = max(widest, Self.textWidth(text, font: font, size: size))
            }
            return found ? widest + 2 * pad + extra : nil
        }

        static func textWidth(_ text: String, font: String, size: Double, tracking: Double = 0) -> Double {
            let ctFont = CTFontCreateWithName(font as CFString, size, nil)
            let attributes: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): ctFont,
                NSAttributedString.Key(kCTKernAttributeName as String): tracking * size / 1000,
            ]
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
            return Double(CTLineGetTypographicBounds(line, nil, nil, nil))
        }

        // MARK: bars

        mutating func bindBar(_ layer: inout JSON) {
            let tags = Self.tags(layer["nm"] as? String)
            guard let key = tags["bar"], let listKey = tags["max"], let v = number(key + ".value") else { return }
            guard case .list(let items)? = props[listKey] else { return }
            let values = items.compactMap { Double(Self.pair($0).value.filter { $0.isNumber || $0 == "." || $0 == "-" }) }
            guard let top = values.max(), top > 0 else { return }
            let fraction = max(0.02, v / top)
            guard var ks = layer["ks"] as? JSON, var s = ks["s"] as? JSON, var keys = s["k"] as? [JSON], !keys.isEmpty,
                  var last = keys[keys.count - 1]["s"] as? [Double], last.count >= 2 else { return }
            let name = String((layer["nm"] as? String ?? "").split(separator: "|").first ?? "")
            barFraction[name] = (last[1] / 100, fraction)
            last[1] = fraction * 100
            keys[keys.count - 1]["s"] = last
            s["k"] = keys
            ks["s"] = s
            layer["ks"] = ks
        }

        // MARK: word layout

        mutating func layoutWords(_ layers: inout [JSON]) {
            guard let box = layers.first(where: { Self.tags($0["nm"] as? String)["wordsbox"] != nil }) else { return }
            let tags = Self.tags(box["nm"] as? String)
            guard let key = tags["wordsbox"], let sentence = value(key) else { return }
            let words = sentence.split(whereSeparator: \.isWhitespace).map(String.init)
            let size = Double(tags["size"] ?? "") ?? 120
            let font = tags["font"] ?? "Anton-Regular"
            let cx = Double(tags["cx"] ?? "") ?? 960, cy = Double(tags["cy"] ?? "") ?? 540
            let maxw = Double(tags["maxw"] ?? "") ?? 1600
            let lh = (Double(tags["lh"] ?? "") ?? 1.1) * size
            let space = Self.textWidth(" ", font: font, size: size) * 1.15
            let widths = words.map { Self.textWidth($0, font: font, size: size) }
            var lines: [[Int]] = [[]]
            var lineWidth = 0.0
            for (i, w) in widths.enumerated() {
                let add = lines[lines.count - 1].isEmpty ? w : lineWidth + space + w
                if add > maxw, !lines[lines.count - 1].isEmpty {
                    lines.append([i])
                    lineWidth = w
                } else {
                    lines[lines.count - 1].append(i)
                    lineWidth = add
                }
            }
            var origin: [Int: (Double, Double)] = [:]
            for (n, line) in lines.enumerated() {
                let total = line.map { widths[$0] }.reduce(0, +) + space * Double(max(0, line.count - 1))
                var x = cx - total / 2
                let baseline = cy + (Double(n) - Double(lines.count - 1) / 2) * lh + size * 0.36
                for i in line {
                    origin[i] = (x, baseline)
                    x += widths[i] + space
                }
            }
            let highlight = tags["hl"].flatMap(value).map(Self.normalized)
            let accent = color("accent")
            for i in layers.indices {
                let lt = Self.tags(layers[i]["nm"] as? String)
                if let slot = lt["wordslot"], let index = Int(slot.split(separator: ".").last ?? ""), let (x, y) = origin[index],
                   var ks = layers[i]["ks"] as? JSON, var p = ks["p"] as? JSON {
                    // Word layers are authored around (0, 0): move every position key to the word's place.
                    func moved(_ v: [Double]) -> [Double] { var v = v; v[0] += x; if v.count > 1 { v[1] += y }; return v }
                    if var keys = p["k"] as? [JSON], keys.first?["t"] != nil {
                        for k in keys.indices { if let s = keys[k]["s"] as? [Double] { keys[k]["s"] = moved(s) } }
                        p["k"] = keys
                    } else if let v = p["k"] as? [Double] {
                        p["k"] = moved(v)
                    }
                    ks["p"] = p
                    layers[i]["ks"] = ks
                }
                if let txt = lt["txt"], txt.hasPrefix(key + "."), let index = Int(txt.split(separator: ".").last ?? ""),
                   let highlight, words.indices.contains(index), Self.normalized(words[index]) == highlight, let accent,
                   var t = layers[i]["t"] as? JSON, var d = t["d"] as? JSON, var docs = d["k"] as? [JSON] {
                    docs = docs.map { var doc = $0; var s = doc["s"] as? JSON ?? [:]; s["fc"] = Array(accent.prefix(3)); doc["s"] = s; return doc }
                    d["k"] = docs; t["d"] = d; layers[i]["t"] = t
                }
            }
        }

        static func normalized(_ word: String) -> String {
            word.lowercased().filter { $0.isLetter || $0.isNumber }
        }

        // MARK: caret

        mutating func bindCaret(_ layer: inout JSON) {
            let tags = Self.tags(layer["nm"] as? String)
            guard let key = tags["caret"], let text = value(key), var ks = layer["ks"] as? JSON,
                  let p = ((ks["p"] as? JSON)?["k"] as? [JSON]), let first = p.first, let start = first["s"] as? [Double] else { return }
            let font = tags["font"] ?? "Poppins-Bold"
            let size = Double(tags["size"] ?? "") ?? 60
            let cx = Double(tags["cx"] ?? "") ?? start[0]
            let cps = 20.0
            let typeStart = Double(fps) * 0.3
            let total = Self.textWidth(text, font: font, size: size)
            let left = cx - total / 2
            let chars = Array(text)
            var keys: [JSON] = []
            for i in 0...chars.count {
                let width = Self.textWidth(String(chars.prefix(i)), font: font, size: size)
                keys.append(["t": typeStart + (Double(i) * fps / cps).rounded(), "s": [left + width + size * 0.06, start[1], 0], "h": 1])
            }
            keys[keys.count - 1].removeValue(forKey: "h")
            keys.insert(["t": 0, "s": [left + size * 0.06, start[1], 0], "h": 1], at: 0)
            ks["p"] = ["a": 1, "k": keys]
            // Solid while typing, then a 0.5 s blink.
            let end = typeStart + Double(chars.count) * fps / cps
            var blink: [JSON] = [["t": 0, "s": [100], "h": 1]]
            var t = end + fps * 0.5
            var on = false
            while t < 100_000 && blink.count < 400 {
                blink.append(["t": t.rounded(), "s": [on ? 100 : 0], "h": 1])
                on.toggle()
                t += fps * 0.5
                if t > end + fps * 120 { break }
            }
            ks["o"] = ["a": 1, "k": blink]
            layer["ks"] = ks
        }

        // MARK: dependent positions

        mutating func moveWithPlates(_ layer: inout JSON) {
            let tags = Self.tags(layer["nm"] as? String)
            var dx = 0.0
            if let key = tags["left"], let d = widthDelta[key] { dx -= d / 2 }
            if let key = tags["right"], let d = widthDelta[key] { dx += d / 2 }
            if let key = tags["after"], let d = widthDelta[key] { dx += d }
            var absoluteX: Double?
            if let key = tags["anchorleft"], let text = value(key) {
                let w = Self.textWidth(text, font: tags["font"] ?? "Poppins-Bold", size: Double(tags["size"] ?? "") ?? 60)
                absoluteX = (Double(tags["cx"] ?? "") ?? 0) - w / 2 - (Double(tags["pad"] ?? "") ?? 0)
            }
            var ratio: Double?
            if let bar = tags["follow"], let f = barFraction[bar], f.old > 0 { ratio = f.new / f.old }
            guard dx != 0 || absoluteX != nil || ratio != nil, var ks = layer["ks"] as? JSON, var p = ks["p"] as? JSON else { return }
            func move(_ v: [Double], from origin: [Double]?) -> [Double] {
                var v = v
                if let absoluteX { v[0] = absoluteX } else { v[0] += dx }
                if let ratio, let origin, v.count > 1 { v[1] = origin[1] + (v[1] - origin[1]) * ratio }
                return v
            }
            if var keys = p["k"] as? [JSON], keys.first?["t"] != nil {
                let origin = keys.first?["s"] as? [Double]
                for i in keys.indices { if let s = keys[i]["s"] as? [Double] { keys[i]["s"] = move(s, from: origin) } }
                p["k"] = keys
            } else if let v = p["k"] as? [Double] {
                p["k"] = move(v, from: nil)
            }
            ks["p"] = p
            layer["ks"] = ks
        }

        /// Dropped layers leave dangling parents; reattach those children to the root.
        func fixIndices(_ layers: inout [JSON]) {
            let present = Set(layers.compactMap { ($0["ind"] as? NSNumber)?.intValue })
            for i in layers.indices {
                if let parent = (layers[i]["parent"] as? NSNumber)?.intValue, !present.contains(parent) {
                    layers[i].removeValue(forKey: "parent")
                }
            }
        }
    }
}
