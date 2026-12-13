import Foundation

/// Reads files from a distribution origin by origin-relative path. M2 ships a
/// local directory source; an HTTPS source for the trusted origin arrives
/// with the in-app browser (ADR 0020 decision 7).
protocol MarketplaceReleaseSource {
    /// Returns at most `maximumBytes` bytes; larger files must fail.
    func data(at path: String, maximumBytes: Int) throws -> Data
}

/// A catalog checkout or built content directory on disk.
struct MarketplaceDirectorySource: MarketplaceReleaseSource {
    let root: URL

    func data(at path: String, maximumBytes: Int) throws -> Data {
        let segments = path.split(separator: "/", omittingEmptySubsequences: false)
        guard !segments.isEmpty,
              segments.allSatisfy({ MarketplaceContract.matches(String($0), MarketplaceArtifactHasher.segmentPattern) }) else {
            throw MarketplaceInstallError.unsafePath(path)
        }
        let url = root.appendingPathComponent(path)
        let values = try url.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey, .fileSizeKey])
        guard values.isSymbolicLink != true, values.isRegularFile == true else {
            throw MarketplaceInstallError.unsafePath(path)
        }
        guard (values.fileSize ?? .max) <= maximumBytes else {
            throw MarketplaceInstallError.tooLarge(path)
        }
        return try Data(contentsOf: url)
    }
}

/// Installs a listing and its marketplace dependencies into a
/// `MarketplaceLibrary` (Marketplace M2).
///
/// 1. `plan` checks the untrusted index entries and decides which releases
///    to fetch; nothing is written.
/// 2. `fetch` reads each declared file within its declared size and checks
///    sizes and hashes against the index.
/// 3. `commit` stages the files, re-runs the M1 release validator (file set,
///    images, licenses, credits, component identity, template
///    dependencies), then moves the releases into the library and writes
///    its state. Any failure leaves the previous library intact.
enum MarketplaceInstaller {
    static let maximumManifestBytes = 256 * 1024

    struct Plan: Equatable, Sendable {
        /// The listing the user asked for.
        var target: MarketplaceIndex.Listing
        /// Releases to download, components first, target last when needed.
        var fetch: [MarketplaceIndex.Listing]
        /// Marketplace dependencies already installed with the pinned hash.
        var reused: [String]
    }

    struct Result: Equatable, Sendable {
        var installed: [String]
        var reused: [String]
    }

    static func decodeIndex(_ data: Data) throws -> MarketplaceIndex {
        let index: MarketplaceIndex
        do {
            index = try JSONDecoder().decode(MarketplaceIndex.self, from: data)
        } catch {
            throw MarketplaceInstallError.indexInvalid(error.localizedDescription)
        }
        guard index.schema == MarketplaceContract.schema else {
            throw MarketplaceInstallError.indexInvalid("unsupported schema '\(index.schema)'")
        }
        return index
    }

    // MARK: - Plan

    static func plan(id: String, version: String, index: MarketplaceIndex, library: MarketplaceLibrary) throws -> Plan {
        guard let target = index.listings.first(where: { $0.id == id && $0.version == version }) else {
            throw MarketplaceInstallError.listingNotFound("\(id)@\(version)")
        }
        try checkEntry(target)
        let installed = Dictionary(
            try library.items().map { ($0.key, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var fetch: [MarketplaceIndex.Listing] = []
        var reused: [String] = []

        if target.type == .template {
            for dependency in target.dependencies ?? [] where dependency.source == .marketplace {
                guard let pinned = dependency.sha256,
                      let release = index.listings.first(where: {
                          $0.type == .component && $0.id == dependency.id && $0.version == dependency.version
                      }),
                      release.artifact.sha256 == pinned else {
                    throw MarketplaceInstallError.dependencyUnresolved(dependency.key)
                }
                try checkEntry(release)
                if let existing = installed[dependency.key] {
                    guard existing.sha256 == pinned else { throw MarketplaceInstallError.releaseConflict(dependency.key) }
                    reused.append(dependency.key)
                } else {
                    fetch.append(release)
                }
            }
        } else if target.dependencies?.isEmpty == false {
            throw MarketplaceInstallError.indexInvalid("component \(target.id) declares dependencies")
        }

        let key = "\(target.id)@\(target.version)"
        if let existing = installed[key] {
            guard existing.sha256 == target.artifact.sha256 else { throw MarketplaceInstallError.releaseConflict(key) }
        } else {
            fetch.append(target)
        }
        return Plan(target: target, fetch: fetch, reused: reused)
    }

    /// Index entries are untrusted: the release path must follow from the
    /// listing identity, and every declared file must be a safe relative
    /// path within the release limits whose hashes add up to the release hash.
    static func checkEntry(_ listing: MarketplaceIndex.Listing) throws {
        let key = "\(listing.id)@\(listing.version)"
        guard MarketplaceContract.matches(listing.id, MarketplaceContract.listingIDPattern),
              MarketplaceContract.matches(listing.version, MarketplaceContract.versionPattern) else {
            throw MarketplaceInstallError.indexInvalid("\(key) has an invalid identity")
        }
        let parts = listing.id.split(separator: ".")
        let expected = "\(listing.type.rawValue)s/\(parts[1])/\(parts[2])/\(listing.version)"
        guard listing.path == expected, listing.manifest.path == "\(expected)/manifest.json" else {
            throw MarketplaceInstallError.unsafePath(listing.path)
        }
        let files = listing.artifact.files
        var seen: Set<String> = []
        for file in files {
            guard MarketplaceArtifactHasher.isSafeRelativePath(file.path),
                  file.path != MarketplaceArtifactHasher.manifestName,
                  seen.insert(file.path).inserted else {
                throw MarketplaceInstallError.unsafePath(file.path)
            }
            guard file.size >= 0, MarketplaceContract.matches(file.sha256, MarketplaceContract.hashPattern) else {
                throw MarketplaceInstallError.indexInvalid("\(key) declares an invalid file entry")
            }
        }
        let total = files.reduce(0) { $0 + $1.size }
        guard files.count <= MarketplaceArtifactHasher.maximumFileCount,
              total <= MarketplaceCatalogBuilder.maximumReleaseBytes else {
            throw MarketplaceInstallError.tooLarge(key)
        }
        guard total == listing.artifact.size,
              MarketplaceArtifactHasher.aggregate(files) == listing.artifact.sha256 else {
            throw MarketplaceInstallError.artifactMismatch(key)
        }
    }

    // MARK: - Fetch

    /// Release files keyed by listing key, then by release-relative path
    /// (including `manifest.json`).
    typealias Fetched = [String: [String: Data]]

    static func fetch(_ plan: Plan, from source: MarketplaceReleaseSource) throws -> Fetched {
        var result: Fetched = [:]
        for listing in plan.fetch {
            let key = "\(listing.id)@\(listing.version)"
            var files: [String: Data] = [:]
            let manifest = try source.data(at: listing.manifest.path, maximumBytes: maximumManifestBytes)
            guard MarketplaceArtifactHasher.sha256(manifest) == listing.manifest.sha256 else {
                throw MarketplaceInstallError.artifactMismatch(key)
            }
            files[MarketplaceArtifactHasher.manifestName] = manifest
            for file in listing.artifact.files {
                let data = try source.data(at: "\(listing.path)/\(file.path)", maximumBytes: file.size)
                guard data.count == file.size, MarketplaceArtifactHasher.sha256(data) == file.sha256 else {
                    throw MarketplaceInstallError.artifactMismatch(key)
                }
                files[file.path] = data
            }
            result[key] = files
        }
        return result
    }

    // MARK: - Commit

    @discardableResult
    static func commit(_ plan: Plan, files: Fetched, library: MarketplaceLibrary) throws -> Result {
        let manager = FileManager.default
        let staging = library.stagingRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer {
            try? manager.removeItem(at: staging)
            library.removeEmptyDirectories(upTo: library.root, from: library.stagingRoot)
        }

        var state = try library.state()
        var loaded: [String: MarketplaceCatalogBuilder.LoadedListing] = [:]
        for listing in plan.fetch {
            let key = "\(listing.id)@\(listing.version)"
            guard let release = files[key] else { throw MarketplaceInstallError.listingNotFound(key) }
            let directory = staging.appendingPathComponent(listing.path, isDirectory: true)
            try manager.createDirectory(at: directory, withIntermediateDirectories: true)
            for (path, data) in release {
                let url = directory.appendingPathComponent(path)
                try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: url, options: .withoutOverwriting)
            }
            loaded[key] = try validate(listing, stagingRoot: staging)
        }

        let target = plan.target
        let targetKey = "\(target.id)@\(target.version)"
        if target.type == .template {
            var catalog: [String: MarketplaceCatalogBuilder.CatalogComponent] = [:]
            for key in plan.reused {
                guard let item = state.items.first(where: { $0.key == key }) else {
                    throw MarketplaceInstallError.dependencyUnresolved(key)
                }
                catalog[key] = try catalogComponent(library.loadRelease(item))
            }
            for (key, listing) in loaded where listing.manifest.kind == .component {
                catalog[key] = try catalogComponent(listing)
            }
            if var listing = loaded[targetKey] {
                var diagnostics: [MarketplaceDiagnostic] = []
                MarketplaceCatalogBuilder.checkDependencies(&listing, catalog: catalog, diagnostics: &diagnostics)
                guard diagnostics.isEmpty else { throw MarketplaceInstallError.invalid(diagnostics) }
                guard Set(listing.manifest.dependencies) == Set(target.dependencies ?? []) else {
                    throw MarketplaceInstallError.indexInvalid("\(targetKey) dependencies differ from its manifest")
                }
            }
        }

        var moved: [URL] = []
        do {
            for listing in plan.fetch {
                let destination = library.releasesRoot.appendingPathComponent(listing.path, isDirectory: true)
                if manager.fileExists(atPath: destination.path) {
                    try manager.removeItem(at: destination)
                }
                try manager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                try manager.moveItem(at: staging.appendingPathComponent(listing.path, isDirectory: true), to: destination)
                moved.append(destination)
            }
            let marketplaceDependencies = (target.dependencies ?? [])
                .filter { $0.source == .marketplace }
                .map(\.key)
                .sorted()
            for listing in plan.fetch {
                let key = "\(listing.id)@\(listing.version)"
                state.items.append(MarketplaceLibrary.Item(
                    type: listing.type,
                    id: listing.id,
                    version: listing.version,
                    sha256: listing.artifact.sha256,
                    path: listing.path,
                    explicit: key == targetKey,
                    dependencies: key == targetKey ? marketplaceDependencies : []
                ))
            }
            if let index = state.items.firstIndex(where: { $0.key == targetKey }) {
                state.items[index].explicit = true
                state.items[index].dependencies = marketplaceDependencies
            }
            try library.write(state)
        } catch {
            for url in moved {
                try? manager.removeItem(at: url)
            }
            throw error
        }
        return Result(installed: plan.fetch.map { "\($0.id)@\($0.version)" }, reused: plan.reused)
    }

    /// Plans, fetches and commits in one call.
    @discardableResult
    static func install(
        id: String,
        version: String,
        index: MarketplaceIndex,
        source: MarketplaceReleaseSource,
        library: MarketplaceLibrary
    ) throws -> Result {
        let plan = try plan(id: id, version: version, index: index, library: library)
        return try commit(plan, files: fetch(plan, from: source), library: library)
    }

    private static func validate(
        _ listing: MarketplaceIndex.Listing,
        stagingRoot: URL
    ) throws -> MarketplaceCatalogBuilder.LoadedListing {
        let segments = listing.path.split(separator: "/").map(String.init)
        var diagnostics: [MarketplaceDiagnostic] = []
        let loaded = MarketplaceCatalogBuilder.loadRelease(
            root: stagingRoot,
            directory: listing.path,
            kind: listing.type,
            creator: segments[1],
            slug: segments[2],
            version: segments[3],
            diagnostics: &diagnostics
        )
        guard diagnostics.isEmpty, let loaded else { throw MarketplaceInstallError.invalid(diagnostics) }
        guard loaded.artifact.sha256 == listing.artifact.sha256 else {
            throw MarketplaceInstallError.artifactMismatch("\(listing.id)@\(listing.version)")
        }
        return loaded
    }

    private static func catalogComponent(
        _ listing: MarketplaceCatalogBuilder.LoadedListing
    ) throws -> MarketplaceCatalogBuilder.CatalogComponent {
        guard let package = listing.component else { throw MarketplaceInstallError.dependencyUnresolved(listing.key) }
        return MarketplaceCatalogBuilder.CatalogComponent(
            digest: package.digest,
            assetHashes: package.assetData.mapValues(MarketplaceArtifactHasher.sha256),
            artifactSHA256: listing.artifact.sha256
        )
    }
}

enum MarketplaceInstallError: LocalizedError, Equatable {
    case indexInvalid(String)
    case listingNotFound(String)
    case dependencyUnresolved(String)
    case releaseConflict(String)
    case unsafePath(String)
    case tooLarge(String)
    case artifactMismatch(String)
    case invalid([MarketplaceDiagnostic])

    var errorDescription: String? {
        switch self {
        case .indexInvalid(let message):
            "The Marketplace index is invalid: \(message)."
        case .listingNotFound(let key):
            "\(key) is not in the Marketplace catalog."
        case .dependencyUnresolved(let key):
            "Dependency \(key) is not available with its pinned hash."
        case .releaseConflict(let key):
            "\(key) is already installed with different bytes."
        case .unsafePath(let path):
            "'\(path)' is not a safe Marketplace path."
        case .tooLarge(let item):
            "\(item) exceeds the Marketplace size limits."
        case .artifactMismatch(let key):
            "Downloaded files for \(key) do not match the catalog hashes."
        case .invalid(let diagnostics):
            diagnostics.map(\.description).joined(separator: "\n")
        }
    }
}
