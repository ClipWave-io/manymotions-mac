import AVFoundation
import CoreImage
import CoreVideo

/// Applies a clip's masks in source-pixel space on the compositor queue.
enum MaskCompositor {
    /// `image` is unpremultiplied with the source buffer's extent (before crop).
    static func apply(
        _ image: CIImage,
        clip: Clip,
        frame: Int,
        layer: LayerPlan,
        sourceExtent: CGRect,
        maskBuffer: (CMPersistentTrackID) -> CVPixelBuffer?
    ) -> CIImage {
        guard let masks = clip.masks, !masks.isEmpty, !sourceExtent.isEmpty else { return image }
        let offset = frame - clip.startFrame
        let displayToSource = displayToSourceTransform(layer: layer, sourceHeight: sourceExtent.height)
        var result = image
        var cutouts: [CIImage] = []
        for mask in masks where mask.enabled {
            guard mask.mode == .cutout || !mask.effects.isEmpty else { continue }
            let coverage = self.coverage(mask, offset: offset, layer: layer, sourceExtent: sourceExtent,
                                         displayToSource: displayToSource, maskBuffer: maskBuffer)
            if mask.mode == .cutout { cutouts.append(coverage) }
            if !mask.effects.isEmpty {
                var graded = result
                for effect in mask.effects where effect.enabled {
                    guard let descriptor = EffectRegistry.descriptor(id: effect.type) else { continue }
                    graded = descriptor.render(graded, effect: effect, atOffset: offset)
                }
                result = graded.applyingFilter("CIBlendWithMask", parameters: [
                    kCIInputBackgroundImageKey: result,
                    kCIInputMaskImageKey: coverage,
                ]).cropped(to: result.extent)
            }
        }
        guard let first = cutouts.first else { return result }
        let union = cutouts.dropFirst().reduce(first) {
            $1.applyingFilter("CIMaximumCompositing", parameters: [kCIInputBackgroundImageKey: $0])
        }
        // Mask premultiplied color so edges fade instead of darkening.
        return result.premultiplyingAlpha()
            .applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: CIImage.clear,
                kCIInputMaskImageKey: union,
            ])
            .cropped(to: result.extent)
            .unpremultiplyingAlpha()
    }

    /// Gray coverage (white = inside) in source CI space, cropped to the source extent.
    static func coverage(
        _ mask: ClipMask,
        offset: Int,
        layer: LayerPlan,
        sourceExtent: CGRect,
        displayToSource: CGAffineTransform,
        maskBuffer: (CMPersistentTrackID) -> CVPixelBuffer?
    ) -> CIImage {
        let display = CGSize(width: max(1, layer.natSize.width), height: max(1, layer.natSize.height))
        let featherPixels = min(ClipMask.featherRange.upperBound, max(0, mask.feather)) * min(display.width, display.height)
        var image: CIImage
        switch mask.kind {
        case .subject:
            if let version = mask.subject?.version, let id = layer.maskTracks[version], let buffer = maskBuffer(id) {
                let raw = CIImage(cvPixelBuffer: buffer)
                image = raw.transformed(by: CGAffineTransform(
                    scaleX: sourceExtent.width / max(1, raw.extent.width),
                    y: sourceExtent.height / max(1, raw.extent.height)
                ).concatenating(CGAffineTransform(translationX: sourceExtent.minX, y: sourceExtent.minY)))
                if featherPixels > 0.5 {
                    image = image.clampedToExtent()
                        .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: featherPixels / 2])
                }
            } else {
                image = CIImage(color: .black)
            }
        case .ellipse, .rectangle, .linear:
            image = shapeImage(mask.kind, shape: mask.shapeAt(offset: offset), feather: featherPixels, display: display)
                .transformed(by: displayToSource)
        }
        let expansion = min(ClipMask.expansionRange.upperBound, max(ClipMask.expansionRange.lowerBound, mask.expansion))
        if abs(expansion) >= 0.5 {
            let radius = abs(expansion) * min(display.width, display.height) / 1080
            image = image.clampedToExtent().applyingFilter(
                expansion > 0 ? "CIMorphologyMaximum" : "CIMorphologyMinimum",
                parameters: [kCIInputRadiusKey: radius]
            )
        }
        if mask.inverted {
            image = image.applyingFilter("CIColorInvert")
        }
        let opacity = min(1, max(0, mask.opacity))
        if opacity < 1 {
            image = image.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: opacity, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: opacity, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: opacity, w: 0),
            ])
        }
        return image.cropped(to: sourceExtent)
    }

    /// Shape coverage in display CI space (y up, origin bottom-left, `display` points).
    static func shapeImage(_ kind: ClipMask.Kind, shape: MaskShape, feather: CGFloat, display: CGSize) -> CIImage {
        let center = CGPoint(x: shape.centerX * display.width, y: (1 - shape.centerY) * display.height)
        let place = CGAffineTransform(rotationAngle: -shape.rotation * .pi / 180)
            .concatenating(CGAffineTransform(translationX: center.x, y: center.y))
        let black = CIImage(color: .black)
        switch kind {
        case .ellipse:
            let a = max(1, shape.width * display.width / 2), b = max(1, shape.height * display.height / 2)
            let unit: CGFloat = 1000
            let soft = feather / (2 * min(a, b))
            let gradient = CIFilter(name: "CIRadialGradient", parameters: [
                "inputCenter": CIVector(x: 0, y: 0),
                "inputRadius0": unit * max(0, 1 - soft),
                "inputRadius1": unit * (1 + soft) + 0.5,
                "inputColor0": CIColor.white,
                "inputColor1": CIColor.black,
            ])?.outputImage ?? black
            return gradient.transformed(by: CGAffineTransform(scaleX: a / unit, y: b / unit).concatenating(place))
        case .rectangle:
            let w = max(1, shape.width * display.width), h = max(1, shape.height * display.height)
            var rect = CIImage(color: .white).cropped(to: CGRect(x: -w / 2, y: -h / 2, width: w, height: h)).composited(over: black)
            if feather > 0.5 {
                rect = rect.applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: feather / 2])
            }
            return rect.transformed(by: place)
        case .linear:
            let band = max(1, shape.width * min(display.width, display.height) + feather)
            return (CIFilter(name: "CILinearGradient", parameters: [
                "inputPoint0": CIVector(x: 0, y: band / 2),
                "inputPoint1": CIVector(x: 0, y: -band / 2),
                "inputColor0": CIColor.white,
                "inputColor1": CIColor.black,
            ])?.outputImage ?? black).transformed(by: place)
        case .subject:
            return black
        }
    }

    /// Display CI space (natSize, y up) → source buffer CI space through the inverse preferred transform.
    static func displayToSourceTransform(layer: LayerPlan, sourceHeight: CGFloat) -> CGAffineTransform {
        flipY(layer.natSize.height)
            .concatenating(layer.preferredTransform.inverted())
            .concatenating(flipY(sourceHeight))
    }

    private static func flipY(_ height: CGFloat) -> CGAffineTransform {
        CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: height)
    }
}
