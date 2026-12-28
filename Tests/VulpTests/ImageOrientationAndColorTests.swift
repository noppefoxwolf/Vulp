import CoreGraphics
import Foundation
import ImageIO
import Vulp
import Testing

@Test(arguments: [Optional<Int>.none, 16])
func decoderAppliesEXIFOrientation(maximumPixelDimension: Int?) async throws {
    let context = try #require(CGContext(data: nil, width: 8, height: 4, bitsPerComponent: 8,
        bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    let image = try #require(context.makeImage())
    let data = NSMutableData()
    let destination = try #require(CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, [kCGImagePropertyOrientation: 6] as CFDictionary)
    #expect(CGImageDestinationFinalize(destination))

    let url = try TestImageData.fileURL(for: data as Data)
    defer { try? FileManager.default.removeItem(at: url) }
    let result = try await ImageIOImageDecoder().decode(from: url, options: .firstFrame,
        maximumPixelDimension: maximumPixelDimension)
    #expect(result.height == result.width * 2)
}

@Test(arguments: [false, true])
func resizeConvertsNonRGBImages(cmyk: Bool) async throws {
    let colorSpace = cmyk ? CGColorSpaceCreateDeviceCMYK() : CGColorSpaceCreateDeviceGray()
    let components = cmyk ? 4 : 1
    let provider = try #require(CGDataProvider(data: Data(repeating: 128, count: 8 * 4 * components) as CFData))
    let source = try #require(CGImage(width: 8, height: 4, bitsPerComponent: 8,
        bitsPerPixel: 8 * components, bytesPerRow: 8 * components, space: colorSpace,
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue), provider: provider,
        decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    let data = NSMutableData()
    let destination = try #require(CGImageDestinationCreateWithData(data, "public.tiff" as CFString, 1, nil))
    CGImageDestinationAddImage(destination, source, nil)
    #expect(CGImageDestinationFinalize(destination))
    let url = try TestImageData.fileURL(for: data as Data)
    defer { try? FileManager.default.removeItem(at: url) }
    let image = try await ImageIOImageDecoder().decode(
        from: url,
        options: .firstFrame,
        maximumPixelDimension: nil
    )
    let asset = await DataMediaAsset(data: data as Data)
    let request = try MediaImageRequest(asset: asset,
        targetSize: CGSize(width: 16, height: 16))
    let result = try await ResizeImageProcessor().process(image, for: request)
    #expect(result.width == 8)
    #expect(result.height == 4)
    #expect(result.colorSpace?.model == .rgb)
}

@Test(arguments: [Optional<Int>.none, 9])
func decoderPreservesAllRowsFor16BitGrayAlphaPNG(maximumPixelDimension: Int?) async throws {
    let width = 10
    let height = 10
    let gray = try #require(CGColorSpace(name: CGColorSpace.genericGrayGamma2_2))
    let raw = Data(repeating: 0xFF, count: width * height * 4)
    let provider = try #require(CGDataProvider(data: raw as CFData))
    let bitmapInfo = CGBitmapInfo(
        rawValue: CGImageAlphaInfo.last.rawValue | CGBitmapInfo.byteOrder16Big.rawValue
    )
    let source = try #require(CGImage(
        width: width,
        height: height,
        bitsPerComponent: 16,
        bitsPerPixel: 32,
        bytesPerRow: width * 4,
        space: gray,
        bitmapInfo: bitmapInfo,
        provider: provider,
        decode: nil,
        shouldInterpolate: false,
        intent: .defaultIntent
    ))
    let data = NSMutableData()
    let destination = try #require(CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil))
    CGImageDestinationAddImage(destination, source, nil)
    #expect(CGImageDestinationFinalize(destination))

    let url = try TestImageData.fileURL(for: data as Data)
    defer { try? FileManager.default.removeItem(at: url) }

    let decoded = try await ImageIOImageDecoder().decode(
        from: url,
        options: .firstFrame,
        maximumPixelDimension: maximumPixelDimension
    )
    let expectedSide = maximumPixelDimension ?? width
    #expect(decoded.width == expectedSide)
    #expect(decoded.height == expectedSide)

    let context = try #require(CGContext(
        data: nil,
        width: decoded.width,
        height: decoded.height,
        bitsPerComponent: 8,
        bytesPerRow: decoded.width * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    context.draw(decoded, in: CGRect(x: 0, y: 0, width: decoded.width, height: decoded.height))
    let pixels = try #require(context.data).assumingMemoryBound(to: UInt8.self)
    let pixelCount = decoded.width * decoded.height
    var opaquePixels = 0
    for index in 0..<pixelCount where pixels[index * 4 + 3] == 255 {
        opaquePixels += 1
    }
    #expect(opaquePixels == pixelCount)
}
