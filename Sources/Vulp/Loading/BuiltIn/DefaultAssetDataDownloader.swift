import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct DefaultAssetDataDownloader: AssetDataDownloader {
    private static let defaultSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()

    private let session: URLSession
    private let maximumDownloadSize: Int
    private let allowedSchemes: Set<String>

    /// Creates a downloader that rejects disallowed URL schemes and response bodies larger than the given size.
    ///
    /// The default limit is 5 MiB. A zero limit permits only empty responses.
    public init(
        session: URLSession? = nil,
        maximumDownloadSize: Int = 5 * 1024 * 1024,
        allowedSchemes: Set<String> = ["https", "http"]
    ) {
        self.session = session ?? Self.defaultSession
        self.maximumDownloadSize = max(0, maximumDownloadSize)
        self.allowedSchemes = Set(allowedSchemes.map { $0.lowercased() })
    }

    @concurrent
    public func download(from url: URL) async throws -> Data {
        guard let scheme = url.scheme?.lowercased(), allowedSchemes.contains(scheme) else {
            throw AssetDownloadError.unsupportedURLScheme(url.scheme)
        }

        let (bytes, response) = try await session.bytes(from: url)
        guard let response = response as? HTTPURLResponse else {
            throw AssetDownloadError.invalidResponse
        }

        guard (200..<300).contains(response.statusCode) else {
            throw AssetDownloadError.unacceptableStatusCode(response.statusCode)
        }

        if response.expectedContentLength > Int64(maximumDownloadSize) {
            throw AssetDownloadError.exceedsMaximumSize(limit: maximumDownloadSize)
        }

        var data = Data()
        if response.expectedContentLength > 0 {
            data.reserveCapacity(min(Int(response.expectedContentLength), maximumDownloadSize))
        }

        for try await byte in bytes {
            guard data.count < maximumDownloadSize else {
                throw AssetDownloadError.exceedsMaximumSize(limit: maximumDownloadSize)
            }
            data.append(byte)
        }
        return data
    }
}
