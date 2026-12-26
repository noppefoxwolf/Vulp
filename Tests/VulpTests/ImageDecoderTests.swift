import Foundation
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
