import Foundation

/// A media asset backed by a local file URL.
public struct FileMediaAsset: MediaAsset {
    public let url: URL
    public let uniqueKey: String
    public let fallbackImage: MediaImage?
    private let maximumFileSize: Int

    public init(
        url: URL,
        uniqueKey: String? = nil,
        fallbackImage: MediaImage? = nil,
        maximumFileSize: Int = 50 * 1024 * 1024
    ) {
        self.url = url
        self.uniqueKey = uniqueKey ?? url.standardizedFileURL.absoluteString
        self.fallbackImage = fallbackImage
        self.maximumFileSize = max(0, maximumFileSize)
    }

    @concurrent
    public func loadData(using downloader: any AssetDataDownloader) async throws -> Data {
        guard url.isFileURL else {
            throw AssetDownloadError.unsupportedURLScheme(url.scheme)
        }
        if let fileSize = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
           fileSize > maximumFileSize {
            throw AssetDownloadError.exceedsMaximumSize(limit: maximumFileSize)
        }
        let data = try Data(contentsOf: url)
        guard data.count <= maximumFileSize else {
            throw AssetDownloadError.exceedsMaximumSize(limit: maximumFileSize)
        }
        return data
    }
}
