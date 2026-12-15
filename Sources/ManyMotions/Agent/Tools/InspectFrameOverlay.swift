import CoreGraphics
import CoreText
import Foundation

/// A zoom rectangle in a picture's 0–1 coordinates (origin top-left).
struct InspectRegion: Sendable, Equatable {
    let x: Double, y: Double, width: Double, height: Double

    static let minimumSide = 0.01
    static let zoomLongEdge: CGFloat = 512

    static func parse(_ raw: Any?, path: String) throws -> InspectRegion? {
        guard let raw else { return nil }
        guard let dict = raw as? [String: Any] else { throw ToolError("\(path): expected {x, y, width, height}.") }
        try validateUnknownKeys(dict, allowed: ["x", "y", "width", "height"], path: path)
        func value(_ key: String) throws -> Double {
            guard let v = (dict[key] as? NSNumber)?.doubleValue, !isJSONBoolean(dict[key]!), v.isFinite else {
                throw ToolError("\(path).\(key): a number from 0 to 1 is required.")
            }
            return v
        }
        let region = InspectRegion(x: try value("x"), y: try value("y"), width: try value("width"), height: try value("height"))
        guard region.x >= 0, region.y >= 0, region.width >= minimumSide, region.height >= minimumSide,
              region.x + region.width <= 1 + 1e-9, region.y + region.height <= 1 + 1e-9 else {
            throw ToolError("\(path): the rectangle must lie inside the picture (x + width and y + height at most 1), each side at least \(minimumSide).")
        }
        return region
    }

    /// The region cut from a full-resolution image, scaled so its long edge is `zoomLongEdge`.
    func crop(_ image: CGImage) -> CGImage? {
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let rect = CGRect(x: x * w, y: y * h, width: width * w, height: height * h).integral
            .intersection(CGRect(x: 0, y: 0, width: w, height: h))
        guard let cropped = image.cropping(to: rect), cropped.width > 0, cropped.height > 0 else { return nil }
        let scale = Self.zoomLongEdge / CGFloat(max(cropped.width, cropped.height))
        let size = CGSize(width: max(1, (CGFloat(cropped.width) * scale).rounded()), height: max(1, (CGFloat(cropped.height) * scale).rounded()))
        guard let ctx = CGContext(
            data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(cropped, in: CGRect(origin: .zero, size: size))
        return ctx.makeImage()
    }

    var payload: [String: Double] { ["x": x, "y": y, "width": width, "height": height] }
}

enum InspectFrameOverlay: Sendable {
    static let metadataNote = "0-1, origin top-left"

    /// `region` labels the grid in whole-picture coordinates when the image is a zoomed crop.
    nonisolated static func apply(_ image: CGImage, caption: String? = nil, region: InspectRegion? = nil) -> CGImage {
        overlay(on: image, caption: caption, region: region) ?? image
    }

    nonisolated static func encode(_ image: CGImage, caption: String? = nil, region: InspectRegion? = nil) -> (data: Data, mime: String)? {
        let overlaid = apply(image, caption: caption, region: region)
        guard let output = ImageEncoder.encodeWithinBudget(overlaid, preferPNG: hasAlpha(image)) else { return nil }
        return (output.data, output.mime)
    }

    nonisolated static func hasAlpha(_ image: CGImage) -> Bool {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: false
        default: true
        }
    }

    private nonisolated static func overlay(on image: CGImage, caption: String?, region: InspectRegion?) -> CGImage? {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0 else { return nil }
        guard let ctx = CGContext(
            data: nil, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        let w = CGFloat(width)
        let h = CGFloat(height)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        drawGrid(in: ctx, width: w, height: h, region: region)
        if let caption { drawCaption(caption, in: ctx, imageHeight: h) }
        return ctx.makeImage()
    }

    private nonisolated static func drawGrid(in ctx: CGContext, width w: CGFloat, height h: CGFloat, region: InspectRegion?) {
        let ticks = (0...20).map { Double($0) / 20 }
        func stroke(_ width: CGFloat, gray: CGFloat, alpha: CGFloat, major: Bool) {
            ctx.setLineWidth(width)
            ctx.setStrokeColor(CGColor(gray: gray, alpha: alpha))
            for (i, t) in ticks.enumerated() {
                if (i.isMultiple(of: 10)) != major { continue }
                let x = min(max(0.5, t * w), w - 0.5)
                ctx.move(to: CGPoint(x: x, y: 0))
                ctx.addLine(to: CGPoint(x: x, y: h))
                let y = min(max(0.5, (1 - t) * h), h - 0.5)
                ctx.move(to: CGPoint(x: 0, y: y))
                ctx.addLine(to: CGPoint(x: w, y: y))
            }
            ctx.strokePath()
        }
        stroke(2, gray: 0, alpha: 0.55, major: false)
        stroke(1, gray: 1, alpha: 0.75, major: false)
        stroke(2.5, gray: 0, alpha: 0.65, major: true)
        stroke(1.5, gray: 1, alpha: 0.95, major: true)
        drawTickLabels((0...10).map { Double($0) / 10 }, in: ctx, width: w, height: h, region: region)
    }

    private nonisolated static func drawTickLabels(
        _ ticks: [Double], in ctx: CGContext, width w: CGFloat, height h: CGFloat, region: InspectRegion?
    ) {
        func label(_ t: Double, horizontal: Bool) -> String {
            guard let region else { return t == 0 || t == 1 ? String(Int(t)) : String(format: "%.1f", t) }
            let value = horizontal ? region.x + t * region.width : region.y + t * region.height
            return String(format: "%.3f", value)
        }
        let fontSize: CGFloat = min(11, max(8, min(w, h) / 42))
        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, fontSize, nil)
        let attrs: [NSAttributedString.Key: Any] = [
            kCTFontAttributeName as NSAttributedString.Key: font,
            kCTForegroundColorAttributeName as NSAttributedString.Key: CGColor(gray: 1, alpha: 1),
        ]
        for t in ticks {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: label(t, horizontal: true), attributes: attrs))
            let textW = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
            let x = t * w
            let y = (1 - t) * h
            if t != 1 {
                fillChip(in: ctx, x: min(max(0, x - textW / 2), w - textW - 2), y: 2, width: textW + 4, height: fontSize + 3)
                ctx.textPosition = CGPoint(x: min(max(2, x - textW / 2), w - textW - 2) + 2, y: 4)
                CTLineDraw(line, ctx)
            }
            let yLine = region == nil ? line
                : CTLineCreateWithAttributedString(NSAttributedString(string: label(t, horizontal: false), attributes: attrs))
            let yTextW = CGFloat(CTLineGetTypographicBounds(yLine, nil, nil, nil))
            fillChip(in: ctx, x: w - yTextW - 6, y: min(max(2, y - fontSize / 2), h - fontSize - 4), width: yTextW + 4, height: fontSize + 3)
            ctx.textPosition = CGPoint(x: w - yTextW - 4, y: min(max(4, y - fontSize / 2 + 2), h - fontSize - 2))
            CTLineDraw(yLine, ctx)
        }
    }

    private nonisolated static func drawCaption(_ text: String, in ctx: CGContext, imageHeight: CGFloat) {
        let attrs: [NSAttributedString.Key: Any] = [
            kCTFontAttributeName as NSAttributedString.Key: CTFontCreateWithName("Helvetica-Bold" as CFString, 12, nil),
            kCTForegroundColorAttributeName as NSAttributedString.Key: CGColor(gray: 1, alpha: 1),
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
        let textWidth = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        let chipHeight: CGFloat = 16
        fillChip(in: ctx, x: 0, y: imageHeight - chipHeight, width: textWidth + 10, height: chipHeight)
        ctx.textPosition = CGPoint(x: 5, y: imageHeight - chipHeight + 4)
        CTLineDraw(line, ctx)
    }

    private nonisolated static func fillChip(
        in ctx: CGContext, x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat
    ) {
        ctx.setFillColor(CGColor(gray: 0, alpha: 0.65))
        ctx.fill(CGRect(x: x, y: y, width: width, height: height))
    }
}
