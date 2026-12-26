import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vulp
import Testing

@Test func imageDecoderDecodesPNGFile() async throws {
    let url = try TestImageData.fileURL(for: TestImageData.png)
    defer { try? FileManager.default.removeItem(at: url) }
    let image = try await ImageIOImageDecoder().decode(
        from: url,
        options: .firstFrame,
        maximumPixelDimension: nil
    )

    #expect(image.width == 1)
    #expect(image.height == 1)
}

@Test func imageIODecoderRecognizesLocalImageFileURL() async throws {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("VulpTests-\(UUID().uuidString)", isDirectory: false)
    defer { try? FileManager.default.removeItem(at: url) }
    try TestImageData.png.write(to: url)

    let canDecode = await ImageIOImageDecoder().canDecode(url: url)
    #expect(canDecode)
}

@Test func imageDecoderRejectsInvalidFile() async throws {
    let url = try TestImageData.fileURL(for: Data("not an image".utf8))
    defer { try? FileManager.default.removeItem(at: url) }
    do {
        _ = try await ImageIOImageDecoder().decode(
            from: url,
            options: .firstFrame,
            maximumPixelDimension: nil
        )
        Issue.record("Expected invalid image data to be rejected")
    } catch let error as MediaImageDecodingError {
        #expect(error == .unsupportedSource)
    } catch {
        Issue.record("Unexpected error: \(error)")
    }
}

@Test func imageDecoderRejectsSequencesExceedingMaximumFrameCount() async throws {
    let fixtureURL = try #require(
        Bundle.module.url(forResource: "two-frame", withExtension: "apng", subdirectory: "Fixtures")
            ?? Bundle.module.url(forResource: "two-frame", withExtension: "apng")
    )
    let data = try Data(contentsOf: fixtureURL)
    let decoder = ImageIOImageDecoder(maximumFrameCount: 1)

    do {
        _ = try await decoder.frameDurations(in: data)
        Issue.record("Expected sequence exceeding maximumFrameCount to fail")
    } catch let error as ImageDecodingError {
        #expect(error == .exceedsMaximumFrameCount(limit: 1))
    } catch {
        Issue.record("Unexpected error: \(error)")
    }
}

@Test func imageDecoderCapsUnboundedDecodeToDefaultMaximumPixelDimension() async throws {
    let pngData = try makePNGData(width: 8, height: 4)
    let url = try TestImageData.fileURL(for: pngData)
    defer { try? FileManager.default.removeItem(at: url) }

    let decoder = ImageIOImageDecoder(defaultMaximumPixelDimension: 4)
    let image = try await decoder.decode(
        from: url,
        options: .firstFrame,
        maximumPixelDimension: nil
    )

    #expect(max(image.width, image.height) <= 4)
    #expect(image.width == 4)
    #expect(image.height == 2)
}

private func makePNGData(width: Int, height: Int) throws -> Data {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let context = try #require(CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    let cgImage = try #require(context.makeImage())
    let data = NSMutableData()
    let destination = try #require(CGImageDestinationCreateWithData(
        data,
        UTType.png.identifier as CFString,
        1,
        nil
    ))
    CGImageDestinationAddImage(destination, cgImage, nil)
    #expect(CGImageDestinationFinalize(destination))
    return data as Data
}
