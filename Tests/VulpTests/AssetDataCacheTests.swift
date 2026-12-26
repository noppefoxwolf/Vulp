import Foundation
@testable import Vulp
import Testing

@Test func diskAssetDataCachePersistsDataAcrossInstances() async throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("VulpTests-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let data = TestImageData.png

    let firstCache = DiskAssetDataCache(directory: directory)
    let insertedURL = await firstCache.insert(data, forKey: "https://example.com/image.png")
    #expect(insertedURL?.isFileURL == true)

    let secondCache = DiskAssetDataCache(directory: directory)
    let cachedURL = await secondCache.fileURL(forKey: "https://example.com/image.png")
    #expect(cachedURL == insertedURL)
    #expect(try cachedURL.map { try Data(contentsOf: $0) } == data)
}

@Test func imageLoaderReadsAssetDataFromDiskCacheBeforeDownloading() async throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("VulpTests-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let dataCache = DiskAssetDataCache(directory: directory)
    let firstDownloader = CountingAssetDownloader()
    let asset = RemoteMediaAsset(
        url: URL(string: "https://example.com/disk-cached-source.png")!,
        uniqueKey: "disk-cached-source"
    )
    let request = try MediaImageRequest(asset: asset, targetSize: .zero)
    let firstLoader = DefaultMediaImageLoader(
        downloader: firstDownloader,
        decoders: [ImageIOImageDecoder()],
        processor: ResizeImageProcessor(),
        cache: InMemoryImageCache(),
        dataCache: dataCache
    )
    _ = try await firstLoader.load(request)

    let secondDownloader = CountingAssetDownloader()
    let secondLoader = DefaultMediaImageLoader(
        downloader: secondDownloader,
        decoders: [ImageIOImageDecoder()],
        processor: ResizeImageProcessor(),
        cache: InMemoryImageCache(),
        dataCache: DiskAssetDataCache(directory: directory)
    )
    _ = try await secondLoader.load(request)

    #expect(await firstDownloader.callCount == 1)
    #expect(await secondDownloader.callCount == 0)
}

@Test func diskAssetDataCacheSupportsCustomFileProtectionWritingOptions() async throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("VulpTests-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let data = TestImageData.png

    let cache = DiskAssetDataCache(
        directory: directory,
        writingOptions: [.completeFileProtectionUntilFirstUserAuthentication]
    )
    let insertedURL = await cache.insert(data, forKey: "https://example.com/protected.png")

    #expect(insertedURL?.isFileURL == true)
    #expect(try insertedURL.map { try Data(contentsOf: $0) } == data)
}

@Test func assetDataResultCacheEvictsOldestFailuresAndExpiresByTTL() async {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("VulpTests-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let cache = AssetDataResultCache(
        dataCache: DiskAssetDataCache(directory: directory),
        maxFailureCount: 2,
        failureMaxAge: 60
    )
    let start = Date(timeIntervalSince1970: 1_000)

    await cache.insertFailure(AssetDownloadError.invalidResponse, forKey: "k1", now: start)
    await cache.insertFailure(AssetDownloadError.invalidResponse, forKey: "k2", now: start.addingTimeInterval(1))
    await cache.insertFailure(AssetDownloadError.invalidResponse, forKey: "k3", now: start.addingTimeInterval(2))

    #expect(await cache.failure(forKey: "k1", now: start.addingTimeInterval(3)) == nil)
    #expect(await cache.failure(forKey: "k2", now: start.addingTimeInterval(3)) != nil)
    #expect(await cache.failure(forKey: "k3", now: start.addingTimeInterval(3)) != nil)
    #expect(await cache.failure(forKey: "k2", now: start.addingTimeInterval(62)) == nil)
}
