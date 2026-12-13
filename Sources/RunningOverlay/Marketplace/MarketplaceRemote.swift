import Foundation

/// The trusted distribution origin and its URL rules (ADR 0020 decision 7):
/// HTTPS only, one host, paths below the origin path, and no redirect that
/// leaves it.
enum MarketplaceOrigin {
    static let trusted = URL(string: "https://zijianwang90.github.io/running-overlay-marketplace/")!

    static let maximumIndexBytes = 8 * 1024 * 1024
    static let maximumCatalogFileBytes = 1024 * 1024

    /// Resolves an origin-relative catalog path. Every segment must be a safe
    /// file name, so `..`, empty segments, queries and absolute URLs fail.
    static func url(for path: String, origin: URL = trusted) throws -> URL {
        let segments = path.split(separator: "/", omittingEmptySubsequences: false)
        guard !segments.isEmpty, segments.count <= 6,
              segments.allSatisfy({ MarketplaceContract.matches(String($0), MarketplaceArtifactHasher.segmentPattern) }) else {
            throw MarketplaceInstallError.unsafePath(path)
        }
        let base = origin.absoluteString.hasSuffix("/") ? origin : origin.appendingPathComponent("")
        guard let url = URL(string: path, relativeTo: base)?.absoluteURL, isWithin(url, origin: origin) else {
            throw MarketplaceInstallError.unsafePath(path)
        }
        return url
    }

    /// True when `url` is an HTTPS URL on the origin's host and port, below
    /// the origin path, without credentials, query or fragment.
    static func isWithin(_ url: URL, origin: URL = trusted) -> Bool {
        guard url.scheme?.lowercased() == "https",
              origin.scheme?.lowercased() == "https",
              let host = url.host?.lowercased(), host == origin.host?.lowercased(),
              url.port == origin.port,
              url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil else {
            return false
        }
        let prefix = origin.path.hasSuffix("/") ? origin.path : origin.path + "/"
        let path = url.path(percentEncoded: true)
        return path.hasPrefix(prefix) && !path.split(separator: "/").contains("..")
    }
}

/// Fetches bytes from the distribution origin with a size bound.
protocol MarketplaceTransport: Sendable {
    func data(from url: URL, maximumBytes: Int) async throws -> Data
}

enum MarketplaceNetworkError: LocalizedError, Equatable {
    case offline
    case untrustedURL(String)
    case httpStatus(Int)
    case tooLarge(String)
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .offline:
            "The Marketplace cannot be reached. Check your internet connection."
        case .untrustedURL(let url):
            "The Marketplace refused to load \(url) because it is outside the trusted origin."
        case .httpStatus(let status):
            "The Marketplace server answered with HTTP status \(status)."
        case .tooLarge(let url):
            "\(url) exceeds the Marketplace size limits."
        case .failed(let message):
            "The Marketplace request failed: \(message)"
        }
    }
}

/// URLSession transport for the trusted origin: ephemeral session, no
/// cookies or credentials, no cross-origin redirects, streamed size bound.
final class MarketplaceURLSessionTransport: MarketplaceTransport {
    private final class RedirectGuard: NSObject, URLSessionTaskDelegate, Sendable {
        let origin: URL

        init(origin: URL) {
            self.origin = origin
        }

        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest
        ) async -> URLRequest? {
            guard let url = request.url, MarketplaceOrigin.isWithin(url, origin: origin) else { return nil }
            return request
        }
    }

    let origin: URL
    private let session: URLSession

    init(origin: URL = MarketplaceOrigin.trusted) {
        self.origin = origin
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 30
        session = URLSession(configuration: configuration, delegate: RedirectGuard(origin: origin), delegateQueue: nil)
    }

    func data(from url: URL, maximumBytes: Int) async throws -> Data {
        guard MarketplaceOrigin.isWithin(url, origin: origin) else {
            throw MarketplaceNetworkError.untrustedURL(url.absoluteString)
        }
        do {
            let (bytes, response) = try await session.bytes(from: url)
            guard let http = response as? HTTPURLResponse else {
                throw MarketplaceNetworkError.failed("no HTTP response")
            }
            guard let final = http.url, MarketplaceOrigin.isWithin(final, origin: origin) else {
                throw MarketplaceNetworkError.untrustedURL(http.url?.absoluteString ?? url.absoluteString)
            }
            guard http.statusCode == 200 else { throw MarketplaceNetworkError.httpStatus(http.statusCode) }
            if http.expectedContentLength > Int64(maximumBytes) {
                throw MarketplaceNetworkError.tooLarge(url.lastPathComponent)
            }
            var data = Data()
            data.reserveCapacity(min(maximumBytes, max(Int(http.expectedContentLength), 0)))
            for try await byte in bytes {
                data.append(byte)
                if data.count > maximumBytes {
                    throw MarketplaceNetworkError.tooLarge(url.lastPathComponent)
                }
            }
            return data
        } catch let error as MarketplaceNetworkError {
            throw error
        } catch let error as URLError {
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost,
                 .timedOut, .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff:
                throw MarketplaceNetworkError.offline
            default:
                throw MarketplaceNetworkError.failed(error.localizedDescription)
            }
        }
    }
}

/// A verified catalog: the index plus the taxonomy and featured files whose
/// hashes it records. Built the same way from the network and the cache.
struct MarketplaceCatalogSnapshot: Sendable {
    var indexData: Data
    var activitiesData: Data
    var featuredData: Data?
    var index: MarketplaceIndex
    var taxonomy: MarketplaceActivityTaxonomy
    var featured: [MarketplaceCollection]

    init(indexData: Data, activitiesData: Data, featuredData: Data?) throws {
        let index = try MarketplaceInstaller.decodeIndex(indexData)
        guard MarketplaceArtifactHasher.sha256(activitiesData) == index.activities.sha256 else {
            throw MarketplaceInstallError.indexInvalid("the activity taxonomy does not match the index")
        }
        var reader = MarketplaceJSONReader(file: index.activities.path)
        guard let taxonomy = MarketplaceManifestParser.parseTaxonomy(activitiesData, reader: &reader) else {
            throw MarketplaceInstallError.invalid(reader.diagnostics)
        }
        var featured: [MarketplaceCollection] = []
        switch (index.featured, featuredData) {
        case (let reference?, let data?):
            guard MarketplaceArtifactHasher.sha256(data) == reference.sha256 else {
                throw MarketplaceInstallError.indexInvalid("the featured collections do not match the index")
            }
            var featuredReader = MarketplaceJSONReader(file: reference.path)
            guard let collections = MarketplaceManifestParser.parseFeatured(data, reader: &featuredReader) else {
                throw MarketplaceInstallError.invalid(featuredReader.diagnostics)
            }
            featured = collections
        case (_?, nil):
            throw MarketplaceInstallError.indexInvalid("the featured collections are missing")
        case (nil, _):
            break
        }
        self.indexData = indexData
        self.activitiesData = activitiesData
        self.featuredData = index.featured == nil ? nil : featuredData
        self.index = index
        self.taxonomy = taxonomy
        self.featured = featured
    }
}

/// Reads the catalog and release files from the trusted origin. Every file
/// is bounded by its declared size and checked against its declared hash
/// before anything uses it.
struct MarketplaceRemote: Sendable {
    var origin: URL
    var transport: any MarketplaceTransport

    init(origin: URL = MarketplaceOrigin.trusted, transport: (any MarketplaceTransport)? = nil) {
        self.origin = origin
        self.transport = transport ?? MarketplaceURLSessionTransport(origin: origin)
    }

    func data(at path: String, maximumBytes: Int) async throws -> Data {
        try await transport.data(from: MarketplaceOrigin.url(for: path, origin: origin), maximumBytes: maximumBytes)
    }

    func fetchCatalog() async throws -> MarketplaceCatalogSnapshot {
        let indexData = try await data(at: MarketplaceCatalogBuilder.indexPath, maximumBytes: MarketplaceOrigin.maximumIndexBytes)
        let index = try MarketplaceInstaller.decodeIndex(indexData)
        let activities = try await data(at: index.activities.path, maximumBytes: MarketplaceOrigin.maximumCatalogFileBytes)
        var featured: Data?
        if let reference = index.featured {
            featured = try await data(at: reference.path, maximumBytes: MarketplaceOrigin.maximumCatalogFileBytes)
        }
        return try MarketplaceCatalogSnapshot(indexData: indexData, activitiesData: activities, featuredData: featured)
    }

    /// One release file by its release-relative path, verified.
    func releaseFile(_ path: String, of listing: MarketplaceIndex.Listing) async throws -> Data {
        try MarketplaceInstaller.checkEntry(listing)
        guard let file = listing.artifact.files.first(where: { $0.path == path }) else {
            throw MarketplaceInstallError.listingNotFound("\(listing.id)@\(listing.version)/\(path)")
        }
        let data = try await data(at: "\(listing.path)/\(file.path)", maximumBytes: file.size)
        guard data.count == file.size, MarketplaceArtifactHasher.sha256(data) == file.sha256 else {
            throw MarketplaceInstallError.artifactMismatch("\(listing.id)@\(listing.version)")
        }
        return data
    }

    /// Downloads every release the plan needs into `directory` in the
    /// catalog layout, for `MarketplaceDirectorySource`. The installer then
    /// verifies the same bytes again and stages them.
    func download(_ plan: MarketplaceInstaller.Plan, into directory: URL) async throws {
        let manager = FileManager.default
        for listing in plan.fetch {
            try MarketplaceInstaller.checkEntry(listing)
            let release = directory.appendingPathComponent(listing.path, isDirectory: true)
            try manager.createDirectory(at: release, withIntermediateDirectories: true)
            let manifest = try await data(at: listing.manifest.path, maximumBytes: MarketplaceInstaller.maximumManifestBytes)
            guard MarketplaceArtifactHasher.sha256(manifest) == listing.manifest.sha256 else {
                throw MarketplaceInstallError.artifactMismatch("\(listing.id)@\(listing.version)")
            }
            try manifest.write(to: release.appendingPathComponent(MarketplaceArtifactHasher.manifestName), options: .withoutOverwriting)
            for file in listing.artifact.files {
                let data = try await releaseFile(file.path, of: listing)
                let url = release.appendingPathComponent(file.path)
                try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: url, options: .withoutOverwriting)
            }
        }
    }
}

/// The last verified catalog and fetched images, kept under the library
/// root so the Marketplace can be browsed offline.
struct MarketplaceCatalogCache: Sendable {
    let root: URL

    init(root: URL) {
        self.root = root
    }

    private struct Metadata: Codable {
        var fetchedAt: Date
        var origin: String
    }

    var indexURL: URL { root.appendingPathComponent("index.json") }
    var activitiesURL: URL { root.appendingPathComponent("activities.json") }
    var featuredURL: URL { root.appendingPathComponent("featured.json") }
    var metadataURL: URL { root.appendingPathComponent("metadata.json") }
    var imagesRoot: URL { root.appendingPathComponent("images", isDirectory: true) }

    func save(_ snapshot: MarketplaceCatalogSnapshot, origin: URL, fetchedAt: Date = Date()) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try snapshot.activitiesData.write(to: activitiesURL, options: .atomic)
        if let featured = snapshot.featuredData {
            try featured.write(to: featuredURL, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: featuredURL)
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(Metadata(fetchedAt: fetchedAt, origin: origin.absoluteString)).write(to: metadataURL, options: .atomic)
        try snapshot.indexData.write(to: indexURL, options: .atomic)
    }

    /// The cached catalog, re-verified, or nil when there is none, it came
    /// from another origin, or it no longer verifies.
    func load(origin: URL) -> (snapshot: MarketplaceCatalogSnapshot, fetchedAt: Date)? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let metadataData = try? Data(contentsOf: metadataURL),
              let metadata = try? decoder.decode(Metadata.self, from: metadataData),
              metadata.origin == origin.absoluteString,
              let index = try? Data(contentsOf: indexURL),
              let activities = try? Data(contentsOf: activitiesURL),
              let snapshot = try? MarketplaceCatalogSnapshot(
                  indexData: index,
                  activitiesData: activities,
                  featuredData: try? Data(contentsOf: featuredURL)
              ) else {
            return nil
        }
        return (snapshot, metadata.fetchedAt)
    }

    /// Image bytes stored by content hash; returned only if they still match.
    func image(sha256: String) -> Data? {
        guard let url = imageURL(sha256: sha256), let data = try? Data(contentsOf: url),
              MarketplaceArtifactHasher.sha256(data) == sha256 else {
            return nil
        }
        return data
    }

    func storeImage(_ data: Data, sha256: String) {
        guard MarketplaceArtifactHasher.sha256(data) == sha256, let url = imageURL(sha256: sha256) else { return }
        try? FileManager.default.createDirectory(at: imagesRoot, withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    private func imageURL(sha256: String) -> URL? {
        guard MarketplaceContract.matches(sha256, MarketplaceContract.hashPattern) else { return nil }
        return imagesRoot.appendingPathComponent(String(sha256.dropFirst("sha256:".count)))
    }
}
