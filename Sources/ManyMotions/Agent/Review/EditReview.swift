import CoreGraphics
import CoreImage
import CoreText
import Foundation
import Vision

/// Measures what a viewer sees in rendered frames of an edit: where each text layer lands, whether it reads,
/// what it covers (faces, salient subject), safe areas, and the cut rhythm. Pure analysis; no project access.
enum EditReview {
    /// Normalized rectangle, origin top-left.
    struct Box: Sendable, Equatable {
        var x: Double
        var y: Double
        var w: Double
        var h: Double

        var area: Double { max(0, w) * max(0, h) }
        var maxX: Double { x + w }
        var maxY: Double { y + h }

        func intersection(_ o: Box) -> Double {
            let iw = min(maxX, o.maxX) - max(x, o.x)
            let ih = min(maxY, o.maxY) - max(y, o.y)
            return iw > 0 && ih > 0 ? iw * ih : 0
        }

        var payload: [Double] { [x, y, w, h].map { ($0 * 1000).rounded() / 1000 } }
    }

    struct TextLayer: Sendable {
        let clip: Clip
        let isCaption: Bool
        /// A cutout of the footage sits above it, so it is meant to read behind the subject.
        let behindSubject: Bool
        /// Its entrance animation has finished, so legibility is judged here.
        let settled: Bool
        /// Keyframed position or scale: it travels on purpose (off-frame and behind the subject mid-move).
        var moving: Bool { clip.positionTrack != nil || clip.scaleTrack != nil }
    }

    struct FrameInput: Sendable {
        let frame: Int
        let composite: CGImage
        /// The same frame rendered without any text layer.
        let plate: CGImage
        let texts: [TextLayer]
    }

    struct TextMeasure: Sendable {
        let clipId: String
        let tag: String
        let text: String
        let isCaption: Bool
        let behindSubject: Bool
        let settled: Bool
        let moving: Bool
        let box: Box
        /// Best WCAG contrast the layer reaches against what is behind it (fill, outline, or its own box).
        let contrast: Double
        /// Share of the glyph area that actually changes the picture (low = hidden or washed out).
        let visible: Double
        /// Peak alpha of the layer (a title still fading in or left at low opacity reads as grey).
        let opacity: Double
        /// Mean attention saliency under the box (0-1; faces and the product score high).
        let saliency: Double
        /// Largest share of any face covered by the box.
        let faceCover: Double
        /// Largest share of a hand-and-held-object zone covered by the box (the product being shown or the action).
        let actionCover: Double
    }

    struct FrameReport: Sendable {
        let frame: Int
        let seconds: Double
        let texts: [TextMeasure]
        let faces: [Box]
        let hands: [Box]
        let subjects: [Box]
        let saliencyMap: SaliencyMap?
    }

    struct SaliencyMap: Sendable {
        let width: Int
        let height: Int
        let values: [Float]

        func mean(in box: Box) -> Double {
            let x0 = max(0, Int((box.x * Double(width)).rounded(.down)))
            let x1 = min(width, Int((box.maxX * Double(width)).rounded(.up)))
            let y0 = max(0, Int((box.y * Double(height)).rounded(.down)))
            let y1 = min(height, Int((box.maxY * Double(height)).rounded(.up)))
            guard x1 > x0, y1 > y0 else { return 0 }
            var sum: Float = 0
            for y in y0..<y1 { for x in x0..<x1 { sum += values[y * width + x] } }
            return Double(sum) / Double((x1 - x0) * (y1 - y0))
        }
    }

    struct Issue: Sendable {
        let kind: String
        let frame: Int?
        let clipId: String?
        let detail: String
        let fix: String

        var payload: [String: Any] {
            var out: [String: Any] = ["kind": kind, "detail": detail, "fix": fix]
            if let frame { out["frame"] = frame }
            if let clipId { out["clipId"] = clipId }
            return out
        }
    }

    struct Output: Sendable {
        let frames: [FrameReport]
        let issues: [Issue]
        let sheetJPEG: Data?
    }

    // MARK: - Thresholds

    static let minimumContrast = 3.0
    static let minimumVisible = 0.6
    static let minimumOpacity = 0.75
    static let maximumFaceCover = 0.12
    static let maximumSaliency = 0.5
    static let maximumActionCover = 0.3
    static let minimumCaptionLine = 0.03
    static let minimumTitleLine = 0.045
    static let minimumTextOverlap = 0.08

    /// Areas where a 9:16 feed's own UI (caption, buttons, header) covers the picture.
    static func safeArea(aspect: Double) -> Box {
        aspect < 0.8
            ? Box(x: 0.06, y: 0.08, w: 0.80, h: 0.72)
            : Box(x: 0.05, y: 0.05, w: 0.90, h: 0.90)
    }

    // MARK: - Frame analysis

    @concurrent
    static func analyze(_ inputs: [FrameInput], fps: Int, aspect: Double) async -> [FrameReport] {
        let context = CIContext(options: [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB) as Any,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB) as Any,
        ])
        var reports: [FrameReport] = []
        var tagIndex = 0
        var tags: [String: String] = [:]
        for input in inputs {
            if Task.isCancelled { break }
            let width = input.plate.width
            let height = input.plate.height
            guard width > 0, height > 0,
                  let plate = Pixels(input.plate, width: width, height: height),
                  let composite = Pixels(input.composite, width: width, height: height) else { continue }
            let vision = visionPass(input.plate)
            var measures: [TextMeasure] = []
            for layer in input.texts {
                guard let image = FrameRenderer.textLayerImage(
                    clip: layer.clip, frame: input.frame, renderSize: CGSize(width: width, height: height)
                ),
                    let cg = context.createCGImage(image, from: CGRect(x: 0, y: 0, width: width, height: height)),
                    let mask = Pixels(cg, width: width, height: height) else { continue }
                let key = layer.clip.captionGroupId ?? layer.clip.id
                if tags[key] == nil {
                    tagIndex += 1
                    tags[key] = "T\(tagIndex)"
                }
                guard let measure = measureText(
                    layer, tag: tags[key]!, mask: mask, composite: composite, plate: plate,
                    faces: vision.faces, hands: vision.hands, saliency: vision.saliency
                ) else { continue }
                measures.append(measure)
            }
            reports.append(FrameReport(
                frame: input.frame,
                seconds: Double(input.frame) / Double(max(1, fps)),
                texts: measures,
                faces: vision.faces,
                hands: vision.hands,
                subjects: vision.subjects,
                saliencyMap: vision.saliency
            ))
        }
        return reports
    }

    private static func measureText(
        _ layer: TextLayer,
        tag: String,
        mask: Pixels,
        composite: Pixels,
        plate: Pixels,
        faces: [Box],
        hands: [Box],
        saliency: SaliencyMap?
    ) -> TextMeasure? {
        let width = mask.width
        let height = mask.height
        var peakAlpha: UInt8 = 0
        for i in stride(from: 3, to: mask.data.count, by: 4) where mask.data[i] > peakAlpha { peakAlpha = mask.data[i] }
        guard peakAlpha > 12 else { return nil }
        // Thresholds follow the layer's own peak, so a half-faded title is still measured (and caught).
        let edgeAlpha = max(6, peakAlpha / 10)
        let glyphAlpha = max(10, peakAlpha / 2)
        var minX = width, minY = height, maxX = -1, maxY = -1
        var glyphLum: [Double] = []
        var glyphCount = 0
        var visibleCount = 0
        for y in 0..<height {
            for x in 0..<width {
                let i = (y * width + x) * 4
                let alpha = mask.data[i + 3]
                guard alpha > edgeAlpha else { continue }
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
                guard alpha > glyphAlpha else { continue }
                glyphCount += 1
                let diff = max(
                    abs(Int(composite.data[i]) - Int(plate.data[i])),
                    abs(Int(composite.data[i + 1]) - Int(plate.data[i + 1])),
                    abs(Int(composite.data[i + 2]) - Int(plate.data[i + 2]))
                )
                guard diff > 20 else { continue }
                visibleCount += 1
                glyphLum.append(composite.luminance(at: i))
            }
        }
        guard maxX >= minX, maxY >= minY, glyphCount > 0 else { return nil }
        let box = Box(
            x: Double(minX) / Double(width), y: Double(minY) / Double(height),
            w: Double(maxX - minX + 1) / Double(width), h: Double(maxY - minY + 1) / Double(height)
        )

        // What surrounds the glyphs: the plate in a margin around the box, outside any glyph.
        let padX = max(2, (maxX - minX) / 8)
        let padY = max(2, (maxY - minY) / 4)
        var ring: [Double] = []
        for y in max(0, minY - padY)...min(height - 1, maxY + padY) {
            for x in max(0, minX - padX)...min(width - 1, maxX + padX) {
                let i = (y * width + x) * 4
                guard mask.data[i + 3] < 10 else { continue }
                ring.append(plate.luminance(at: i))
            }
        }
        var contrast = 1.0
        if !glyphLum.isEmpty {
            glyphLum.sort()
            let p10 = percentile(glyphLum, 0.1), p20 = percentile(glyphLum, 0.2)
            let p80 = percentile(glyphLum, 0.8), p90 = percentile(glyphLum, 0.9)
            ring.sort()
            let background = ring.isEmpty ? percentile(glyphLum, 0.5) : percentile(ring, 0.5)
            contrast = max(ratio(p20, background), ratio(p80, background), ratio(p10, p90))
        }
        let faceCover = faces.map { $0.area > 0 ? box.intersection($0) / $0.area : 0 }.max() ?? 0
        let actionCover = hands.map { $0.area > 0 ? box.intersection($0) / $0.area : 0 }.max() ?? 0
        let opacity = Double(peakAlpha) / 255
        return TextMeasure(
            clipId: layer.clip.id,
            tag: tag,
            text: String((layer.clip.textContent ?? "").prefix(60)),
            isCaption: layer.isCaption,
            behindSubject: layer.behindSubject,
            settled: layer.settled,
            moving: layer.moving,
            box: box,
            contrast: contrast,
            visible: Double(visibleCount) / Double(glyphCount),
            opacity: opacity,
            saliency: saliency?.mean(in: box) ?? 0,
            faceCover: faceCover,
            actionCover: actionCover
        )
    }

    // MARK: - Vision

    private struct VisionPass {
        var faces: [Box] = []
        var hands: [Box] = []
        var subjects: [Box] = []
        var saliency: SaliencyMap?
    }

    private static func visionPass(_ image: CGImage) -> VisionPass {
        let faces = VNDetectFaceRectanglesRequest()
        let attention = VNGenerateAttentionBasedSaliencyImageRequest()
        let objectness = VNGenerateObjectnessBasedSaliencyImageRequest()
        let hands = VNDetectHumanHandPoseRequest()
        hands.maximumHandCount = 4
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try? handler.perform([faces, attention, objectness, hands])
        var out = VisionPass()
        out.faces = (faces.results ?? []).map { topLeft($0.boundingBox) }
        out.hands = (hands.results ?? []).compactMap(actionBox)
        let attentionMap = attention.results?.first.flatMap { saliencyMap($0.pixelBuffer) }
        let objectMap = objectness.results?.first.flatMap { saliencyMap($0.pixelBuffer) }
        out.subjects = (objectness.results?.first?.salientObjects ?? []).map { topLeft($0.boundingBox) }
        // Faces draw attention, objects draw objectness; the subject is wherever either peaks.
        if let a = attentionMap, let o = objectMap, a.width == o.width, a.height == o.height {
            out.saliency = SaliencyMap(width: a.width, height: a.height, values: zip(a.values, o.values).map { max($0, $1) })
        } else {
            out.saliency = attentionMap ?? objectMap
        }
        return out
    }

    /// The hand plus what it holds or works on: the keypoints' box grown to twice its size.
    private static func actionBox(_ hand: VNHumanHandPoseObservation) -> Box? {
        guard let points = try? hand.recognizedPoints(.all).values.filter({ $0.confidence > 0.3 }), points.count >= 4 else { return nil }
        let xs = points.map(\.location.x), ys = points.map(\.location.y)
        guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else { return nil }
        let w = max(0.06, (maxX - minX) * 2), h = max(0.06, (maxY - minY) * 2)
        let cx = (minX + maxX) / 2, cy = (minY + maxY) / 2
        return Box(x: max(0, cx - w / 2), y: max(0, 1 - cy - h / 2), w: min(1, w), h: min(1, h))
    }

    private static func topLeft(_ r: CGRect) -> Box {
        Box(x: r.minX, y: 1 - r.maxY, w: r.width, h: r.height)
    }

    /// Float heat map, rows flipped to top-left origin and scaled so its peak is 1.
    private static func saliencyMap(_ buffer: CVPixelBuffer) -> SaliencyMap? {
        guard CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_OneComponent32Float else { return nil }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let width = CVPixelBufferGetWidth(buffer)
        let height = CVPixelBufferGetHeight(buffer)
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        var values = [Float](repeating: 0, count: width * height)
        for y in 0..<height {
            let row = base.advanced(by: y * rowBytes).assumingMemoryBound(to: Float.self)
            for x in 0..<width { values[y * width + x] = row[x] }
        }
        let peak = values.max() ?? 0
        guard peak > 0 else { return SaliencyMap(width: width, height: height, values: values) }
        return SaliencyMap(width: width, height: height, values: values.map { $0 / peak })
    }

    // MARK: - Issues

    static func frameIssues(_ reports: [FrameReport], aspect: Double) -> [Issue] {
        let safe = safeArea(aspect: aspect)
        var issues: [Issue] = []
        var seen = Set<String>()
        func add(_ issue: Issue) {
            let key = "\(issue.kind)|\(issue.clipId ?? "")"
            guard seen.insert(key).inserted else { return }
            issues.append(issue)
        }
        // A title moving through the subject is meant to disappear mid-pass; it only has to read somewhere.
        var bestVisible: [String: Double] = [:]
        for report in reports {
            for m in report.texts where m.behindSubject && m.settled && m.contrast >= minimumContrast {
                bestVisible[m.clipId] = max(bestVisible[m.clipId] ?? 0, m.visible)
            }
        }
        for report in reports {
            let t = String(format: "%.2fs", report.seconds)
            for m in report.texts {
                let name = "\(m.tag) \(m.isCaption ? "caption" : "text") \"\(m.text)\""
                if m.settled, m.behindSubject, (bestVisible[m.clipId] ?? 0) < minimumVisible {
                    add(Issue(
                        kind: "hidden_behind_subject", frame: report.frame, clipId: m.clipId,
                        detail: "\(name): never more than \(Int((bestVisible[m.clipId] ?? 0) * 100))% of the letters show at a readable contrast (here \(Int(m.visible * 100))%, \(String(format: "%.1f", m.contrast)):1 at \(t)).",
                        fix: "Make it bigger and bolder so most letters clear the subject, use a fill that contrasts with the background (white or a bright brand color, opacity 1), or place it in front of the subject."
                    ))
                } else if m.settled, m.contrast < minimumContrast || m.visible < minimumVisible || m.opacity < minimumOpacity {
                    add(Issue(
                        kind: "low_contrast", frame: report.frame, clipId: m.clipId,
                        detail: "\(name) at \(t): contrast \(String(format: "%.1f", m.contrast)):1, \(Int(m.visible * 100))% visible, opacity \(String(format: "%.2f", m.opacity)).",
                        fix: "Add an outline or shadow, a background box, or change the fill so it stands apart (target ≥ 4.5:1); keep opacity 1."
                    ))
                }
                let lines = max(1, m.text.split(separator: "\n").count)
                if m.settled, m.box.h / Double(lines) < (m.isCaption ? minimumCaptionLine : minimumTitleLine) {
                    add(Issue(
                        kind: "small_text", frame: report.frame, clipId: m.clipId,
                        detail: "\(name) at \(t): each line is \(Int(m.box.h / Double(lines) * 1000) / 10)% of the frame height — small on a phone.",
                        fix: m.isCaption ? "Caption lines about 4–6% of the frame height." : "Titles 8–14% of the frame height per line; kinetic words larger still."
                    ))
                }
                if !m.behindSubject, m.faceCover > maximumFaceCover {
                    add(Issue(
                        kind: "text_over_face", frame: report.frame, clipId: m.clipId,
                        detail: "\(name) at \(t) covers \(Int(m.faceCover * 100))% of a face.",
                        fix: "Move it to a clear band (see clearBands) or shrink it."
                    ))
                } else if !m.behindSubject, m.actionCover > maximumActionCover {
                    add(Issue(
                        kind: "text_over_action", frame: report.frame, clipId: m.clipId,
                        detail: "\(name) at \(t) covers \(Int(m.actionCover * 100))% of the hands and what they hold — the product or the action.",
                        fix: "Move it to a clear band (see clearBands) so the product and the hands stay visible."
                    ))
                } else if !m.behindSubject, m.saliency > maximumSaliency {
                    add(Issue(
                        kind: "text_over_subject", frame: report.frame, clipId: m.clipId,
                        detail: "\(name) at \(t) sits on the most watched part of the picture (saliency \(String(format: "%.2f", m.saliency))) — likely the product or the action.",
                        fix: "Move it to a clear band (see clearBands) so the subject stays visible."
                    ))
                }
                if !m.moving, m.box.x < safe.x - 0.005 || m.box.maxX > safe.maxX + 0.005
                    || m.box.y < safe.y - 0.005 || m.box.maxY > safe.maxY + 0.005 {
                    add(Issue(
                        kind: "outside_safe_area", frame: report.frame, clipId: m.clipId,
                        detail: "\(name) at \(t) spans \(m.box.payload) outside the safe area \(safe.payload).",
                        fix: aspect < 0.8
                            ? "Keep text inside x 0.06–0.86, y 0.08–0.80: feed buttons sit on the right and the caption/username at the bottom."
                            : "Keep text inside the 5% title-safe margin."
                    ))
                }
            }
            for (i, a) in report.texts.enumerated() {
                for b in report.texts[(i + 1)...] {
                    let overlap = a.box.intersection(b.box) / max(0.0001, min(a.box.area, b.box.area))
                    guard overlap > minimumTextOverlap else { continue }
                    if a.isCaption && b.isCaption { continue }
                    add(Issue(
                        kind: "text_overlap", frame: report.frame, clipId: a.isCaption ? b.clipId : a.clipId,
                        detail: "\(a.tag) \"\(a.text)\" and \(b.tag) \"\(b.text)\" overlap at \(t) (\(Int(overlap * 100))% of the smaller).",
                        fix: "Give titles and captions separate bands, or don't show both at once."
                    ))
                }
            }
        }
        return issues
    }

    /// Vertical bands where text of a typical height would cover the least face and saliency across all frames.
    static func clearBands(_ reports: [FrameReport], aspect: Double, bandHeight: Double = 0.1) -> [[String: Any]] {
        let safe = safeArea(aspect: aspect)
        var scored: [(y: Double, score: Double)] = []
        var y = safe.y
        while y + bandHeight <= safe.maxY + 0.0001 {
            let band = Box(x: safe.x, y: y, w: safe.w, h: bandHeight)
            var score = 0.0
            for r in reports {
                score += r.saliencyMap?.mean(in: band) ?? 0
                score += 2 * (r.faces.map { $0.area > 0 ? band.intersection($0) / $0.area : 0 }.max() ?? 0)
                score += r.hands.map { $0.area > 0 ? band.intersection($0) / $0.area : 0 }.max() ?? 0
            }
            scored.append((y + bandHeight / 2, score / Double(max(1, reports.count))))
            y += 0.02
        }
        return scored.sorted { $0.score < $1.score }.prefix(3).map {
            ["centerY": ($0.y * 100).rounded() / 100, "load": ($0.score * 100).rounded() / 100]
        }
    }

    /// Frames of a timeline with no picture clips: its text layers over black, bottom track first.
    @concurrent
    static func textOverBlack(_ timeline: Timeline, frames: [Int], size: CGSize) async -> [(frame: Int, composite: CGImage, plate: CGImage)] {
        let context = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB) as Any])
        let rect = CGRect(origin: .zero, size: size)
        let black = CIImage(color: .black).cropped(to: rect)
        guard let plate = context.createCGImage(black, from: rect) else { return [] }
        var out: [(Int, CGImage, CGImage)] = []
        for frame in frames {
            var image = black
            for track in timeline.tracks.reversed() where track.type == .video && !track.hidden {
                for clip in track.clips where clip.mediaType == .text && clip.startFrame <= frame && frame < clip.endFrame {
                    if let layer = FrameRenderer.textLayerImage(clip: clip, frame: frame, renderSize: size) {
                        image = layer.composited(over: image)
                    }
                }
            }
            if let composite = context.createCGImage(image.cropped(to: rect), from: rect) { out.append((frame, composite, plate)) }
        }
        return out
    }

    // MARK: - Contact sheet

    @concurrent
    static func contactSheet(_ inputs: [FrameInput], reports: [FrameReport], fps: Int, aspect: Double) async -> Data? {
        guard !inputs.isEmpty else { return nil }
        let vertical = aspect < 1
        let thumbH: CGFloat = vertical ? 384 : 216
        let thumbW = (thumbH * CGFloat(aspect)).rounded()
        let columns = vertical ? min(6, inputs.count) : min(4, inputs.count)
        let rows = Int((Double(inputs.count) / Double(columns)).rounded(.up))
        let gap: CGFloat = 4
        let width = Int(CGFloat(columns) * thumbW + CGFloat(columns + 1) * gap)
        let height = Int(CGFloat(rows) * thumbH + CGFloat(rows + 1) * gap)
        guard let ctx = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.setFillColor(CGColor(gray: 0.12, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let safe = safeArea(aspect: aspect)
        for (index, input) in inputs.enumerated() {
            let col = index % columns
            let row = index / columns
            let origin = CGPoint(
                x: gap + CGFloat(col) * (thumbW + gap),
                y: CGFloat(height) - gap - CGFloat(row + 1) * thumbH - CGFloat(row) * gap
            )
            let cell = CGRect(origin: origin, size: CGSize(width: thumbW, height: thumbH))
            ctx.draw(input.composite, in: cell)
            func rect(_ b: Box) -> CGRect {
                CGRect(x: cell.minX + b.x * cell.width, y: cell.maxY - b.maxY * cell.height,
                       width: b.w * cell.width, height: b.h * cell.height)
            }
            ctx.setLineWidth(1)
            ctx.setLineDash(phase: 0, lengths: [4, 3])
            ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.6))
            ctx.stroke(rect(safe))
            ctx.setLineDash(phase: 0, lengths: [])
            guard let report = reports.first(where: { $0.frame == input.frame }) else { continue }
            ctx.setLineWidth(2)
            ctx.setStrokeColor(CGColor(red: 1, green: 0.2, blue: 0.2, alpha: 0.9))
            for face in report.faces { ctx.stroke(rect(face)) }
            ctx.setStrokeColor(CGColor(red: 0.2, green: 0.9, blue: 1, alpha: 0.8))
            for subject in report.subjects { ctx.stroke(rect(subject)) }
            ctx.setStrokeColor(CGColor(red: 1, green: 0.3, blue: 1, alpha: 0.9))
            for hand in report.hands { ctx.stroke(rect(hand)) }
            for text in report.texts {
                let color = text.isCaption
                    ? CGColor(red: 0.3, green: 1, blue: 0.3, alpha: 0.95)
                    : CGColor(red: 1, green: 0.85, blue: 0.1, alpha: 0.95)
                ctx.setStrokeColor(color)
                let r = rect(text.box)
                ctx.stroke(r)
                label(text.tag, at: CGPoint(x: r.minX, y: r.maxY + 1), in: ctx, color: color)
            }
            label(String(format: "f%d %.2fs", input.frame, Double(input.frame) / Double(max(1, fps))),
                  at: CGPoint(x: cell.minX + 3, y: cell.maxY - 15), in: ctx, color: CGColor(gray: 1, alpha: 1))
        }
        guard let image = ctx.makeImage() else { return nil }
        return ImageEncoder.encodeJPEG(image, quality: 0.72)
    }

    private static func label(_ text: String, at point: CGPoint, in ctx: CGContext, color: CGColor) {
        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 12, nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
            kCTFontAttributeName as NSAttributedString.Key: font,
            kCTForegroundColorAttributeName as NSAttributedString.Key: color,
        ]))
        let w = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        ctx.setFillColor(CGColor(gray: 0, alpha: 0.7))
        ctx.fill(CGRect(x: point.x, y: point.y, width: w + 4, height: 14))
        ctx.textPosition = CGPoint(x: point.x + 2, y: point.y + 3)
        CTLineDraw(line, ctx)
    }

    // MARK: - Pixels

    struct Pixels {
        let width: Int
        let height: Int
        let data: [UInt8]

        /// RGBA8, row 0 = top of the picture.
        init?(_ image: CGImage, width: Int, height: Int) {
            var buffer = [UInt8](repeating: 0, count: width * height * 4)
            let drawn: Bool = buffer.withUnsafeMutableBytes { raw in
                guard let ctx = CGContext(
                    data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                ) else { return false }
                ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                return true
            }
            guard drawn else { return nil }
            self.width = width
            self.height = height
            self.data = buffer
        }

        func luminance(at i: Int) -> Double {
            0.2126 * Pixels.linear[Int(data[i])] + 0.7152 * Pixels.linear[Int(data[i + 1])] + 0.0722 * Pixels.linear[Int(data[i + 2])]
        }

        static let linear: [Double] = (0..<256).map {
            let c = Double($0) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
    }

    static func ratio(_ a: Double, _ b: Double) -> Double {
        (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    private static func percentile(_ sorted: [Double], _ p: Double) -> Double {
        sorted[min(sorted.count - 1, max(0, Int(Double(sorted.count - 1) * p)))]
    }
}
