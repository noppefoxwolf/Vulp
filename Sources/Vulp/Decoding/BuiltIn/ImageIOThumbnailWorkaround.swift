import CoreGraphics
import Foundation
import ImageIO

/// Wraps `CGImageSourceCreateThumbnailAtIndex` with a workaround for an ImageIO bug
/// where 16-bit Gray + Alpha thumbnails with padded row strides (`bytesPerRow > width * 4`)
/// only populate the first row of pixel data.
enum ImageIOThumbnailWorkaround {
    static func createThumbnail(
        from source: CGImageSource,
        at index: Int,
        maxPixelSize: Int
    ) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary) else {
            return nil
        }
        guard hasTruncated16BitGrayAlphaRows(thumbnail) else {
            return thumbnail
        }
        return decodeFallback(from: source, at: index, maxPixelSize: maxPixelSize) ?? thumbnail
    }

    private static func hasTruncated16BitGrayAlphaRows(_ image: CGImage) -> Bool {
        image.height > 1
            && image.colorSpace?.model == .monochrome
            && image.bitsPerComponent == 16
            && image.bitsPerPixel == 32
            && image.bytesPerRow > image.width * 4
    }

    private static func decodeFallback(
        from source: CGImageSource,
        at index: Int,
        maxPixelSize: Int
    ) -> CGImage? {
        guard let fullImage = CGImageSourceCreateImageAtIndex(source, index, nil) else {
            return nil
        }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        let rawOrientation = (properties?[kCGImagePropertyOrientation] as? NSNumber)?.uint32Value
        let orientation = rawOrientation.flatMap(CGImagePropertyOrientation.init(rawValue:)) ?? .up

        let longestSide = max(fullImage.width, fullImage.height)
        if orientation == .up && longestSide <= maxPixelSize {
            return fullImage
        }

        let orientedSize = orientedDimensions(
            width: fullImage.width,
            height: fullImage.height,
            orientation: orientation
        )
        let scale = min(1.0, Double(maxPixelSize) / Double(max(1, max(orientedSize.width, orientedSize.height))))
        let targetWidth = max(1, Int((Double(orientedSize.width) * scale).rounded()))
        let targetHeight = max(1, Int((Double(orientedSize.height) * scale).rounded()))

        guard let context = CGContext(
            data: nil,
            width: targetWidth,
            height: targetHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return fullImage
        }

        context.interpolationQuality = .high
        applyOrientationTransform(
            orientation,
            to: context,
            targetWidth: CGFloat(targetWidth),
            targetHeight: CGFloat(targetHeight)
        )
        let drawWidth = swapsAxes(orientation) ? CGFloat(targetHeight) : CGFloat(targetWidth)
        let drawHeight = swapsAxes(orientation) ? CGFloat(targetWidth) : CGFloat(targetHeight)
        context.draw(fullImage, in: CGRect(x: 0, y: 0, width: drawWidth, height: drawHeight))
        return context.makeImage()
    }

    private static func swapsAxes(_ orientation: CGImagePropertyOrientation) -> Bool {
        switch orientation {
        case .left, .leftMirrored, .right, .rightMirrored:
            return true
        case .up, .upMirrored, .down, .downMirrored:
            return false
        @unknown default:
            return false
        }
    }

    private static func orientedDimensions(
        width: Int,
        height: Int,
        orientation: CGImagePropertyOrientation
    ) -> (width: Int, height: Int) {
        swapsAxes(orientation) ? (height, width) : (width, height)
    }

    private static func applyOrientationTransform(
        _ orientation: CGImagePropertyOrientation,
        to context: CGContext,
        targetWidth: CGFloat,
        targetHeight: CGFloat
    ) {
        switch orientation {
        case .up:
            break
        case .upMirrored:
            context.translateBy(x: targetWidth, y: 0)
            context.scaleBy(x: -1, y: 1)
        case .down:
            context.translateBy(x: targetWidth, y: targetHeight)
            context.rotate(by: .pi)
        case .downMirrored:
            context.translateBy(x: 0, y: targetHeight)
            context.scaleBy(x: 1, y: -1)
        case .leftMirrored:
            context.translateBy(x: targetWidth, y: targetHeight)
            context.rotate(by: -.pi / 2)
            context.scaleBy(x: -1, y: 1)
        case .right:
            context.translateBy(x: 0, y: targetHeight)
            context.rotate(by: -.pi / 2)
        case .rightMirrored:
            context.rotate(by: .pi / 2)
            context.scaleBy(x: -1, y: 1)
        case .left:
            context.translateBy(x: targetWidth, y: 0)
            context.rotate(by: .pi / 2)
        @unknown default:
            break
        }
    }
}
