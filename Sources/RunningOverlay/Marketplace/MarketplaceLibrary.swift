import Foundation

/// The cross-project library of installed Marketplace releases (ADR 0020,
/// Marketplace M2).
///
/// Releases are stored under `<root>/Library/` in the same
/// `<type>s/<creator>/<slug>/<version>/` layout as the catalog, so the M1
/// validator re-checks them unchanged. `<root>/library.json` records which
/// releases are installed, which the user asked for explicitly and which
/// marketplace components each template needs. Different versions of one
/// listing coexist. The library never edits an open project.
struct MarketplaceLibrary: Sendable {
    static let stateSchema = "ros.marketplace-library/1"
    static let stateFilename = "library.json"

    struct Item: Codable, Equatable, Sendable {
        var type: MarketplaceListingManifest.Kind
        var id: String
        var version: String
        /// Release artifact hash, as published in the catalog index.
        var sha256: String
        /// Origin-relative release directory, mirrored under `Library/`.
        var path: String
        /// True when the user installed this release; false when it is kept
        /// only because an installed template needs it.
        var explicit: Bool
        /// `id@version` keys of the marketplace components a template needs.
        var dependencies: [String]

        var key: String { "\(id)@\(version)" }
    }

    struct State: Codable, Equatable, Sendable {
        var schema: String
        var items: [Item]
    }

    let root: URL

    init(root: URL = MarketplaceLibrary.defaultRoot) {
        self.root = root
    }

    static var defaultRoot: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("RunningOverlay", isDirectory: true)
            .appendingPathComponent("Marketplace", isDirectory: true)
    }

    var releasesRoot: URL { root.appendingPathComponent("Library", isDirectory: true) }
    var stagingRoot: URL { root.appendingPathComponent(".staging", isDirectory: true) }
    var stateURL: URL { root.appendingPathComponent(Self.stateFilename) }

    // MARK: - State

    func state() throws -> State {
        guard FileManager.default.fileExists(atPath: stateURL.path) else {
            return State(schema: Self.stateSchema, items: [])
        }
        let state = try JSONDecoder().decode(State.self, from: Data(contentsOf: stateURL))
        guard state.schema == Self.stateSchema else {
            throw MarketplaceLibraryError.unsupportedState(state.schema)
        }
        return state
    }

    func items() throws -> [Item] {
        try state().items
    }

    func item(id: String, version: String) throws -> Item? {
        try items().first { $0.id == id && $0.version == version }
    }

    func write(_ state: State) throws {
        var sorted = state
        sorted.items.sort { lhs, rhs in
            if lhs.type != rhs.type { return lhs.type == .component }
            if lhs.id != rhs.id { return lhs.id < rhs.id }
            return MarketplaceContract.versionPrecedes(lhs.version, rhs.version)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try encoder.encode(sorted).write(to: stateURL, options: .atomic)
    }

    func directory(for item: Item) -> URL {
        releasesRoot.appendingPathComponent(item.path, isDirectory: true)
    }

    // MARK: - Installed content

    /// Re-validates an installed release with the M1 rules and returns it.
    func loadRelease(_ item: Item) throws -> MarketplaceCatalogBuilder.LoadedListing {
        let segments = item.path.split(separator: "/").map(String.init)
        guard segments.count == 4 else { throw MarketplaceLibraryError.corrupt(item.key) }
        var diagnostics: [MarketplaceDiagnostic] = []
        let listing = MarketplaceCatalogBuilder.loadRelease(
            root: releasesRoot,
            directory: item.path,
            kind: item.type,
            creator: segments[1],
            slug: segments[2],
            version: segments[3],
            diagnostics: &diagnostics
        )
        guard diagnostics.isEmpty, let listing, listing.artifact.sha256 == item.sha256 else {
            throw MarketplaceLibraryError.corrupt(item.key)
        }
        return listing
    }

    /// An installed component as a project reference: the definition and
    /// assets are embedded like an import, with Marketplace provenance.
    func componentReference(id: String, version: String) throws -> OverlayComponentReference {
        guard let item = try item(id: id, version: version), item.type == .component else {
            throw MarketplaceLibraryError.notInstalled("\(id)@\(version)")
        }
        let listing = try loadRelease(item)
        guard let data = listing.files["component.json"] else { throw MarketplaceLibraryError.corrupt(item.key) }
        var reference = try OverlayComponentReference(
            definitionData: data,
            source: .imported,
            assets: listing.files.filter { $0.key.hasPrefix("assets/") }
        )
        reference.distribution = OverlayComponentDistribution(listingId: id, version: version, sha256: item.sha256)
        return reference
    }

    /// An installed template, materialized locally. Instances of its
    /// marketplace dependencies gain provenance; nothing is fetched.
    func template(id: String, version: String) throws -> OverlayTemplate {
        guard let item = try item(id: id, version: version), item.type == .template else {
            throw MarketplaceLibraryError.notInstalled("\(id)@\(version)")
        }
        let listing = try loadRelease(item)
        guard var template = listing.template else { throw MarketplaceLibraryError.corrupt(item.key) }
        let pinned = Dictionary(
            listing.manifest.dependencies.filter { $0.source == .marketplace }.map { ($0.key, $0.sha256 ?? "") },
            uniquingKeysWith: { first, _ in first }
        )
        for index in template.elements.indices {
            guard let reference = template.elements[index].componentReference,
                  let sha256 = pinned["\(reference.id)@\(reference.version)"] else { continue }
            template.elements[index].componentReference?.distribution = OverlayComponentDistribution(
                listingId: reference.id,
                version: reference.version,
                sha256: sha256
            )
        }
        return template
    }

    // MARK: - Updates and removal

    struct Update: Equatable, Sendable {
        var id: String
        var installedVersion: String
        var availableVersion: String
    }

    /// Explicitly installed listings with a newer version in the index. An
    /// update is an explicit install of that version beside the old one.
    func updates(in index: MarketplaceIndex) throws -> [Update] {
        let explicit = try items().filter(\.explicit)
        var newest: [String: String] = [:]
        for item in explicit {
            if let current = newest[item.id], !MarketplaceContract.versionPrecedes(current, item.version) { continue }
            newest[item.id] = item.version
        }
        return newest.keys.sorted().compactMap { id in
            guard let installed = newest[id] else { return nil }
            let available = index.listings
                .filter { $0.id == id && MarketplaceContract.versionPrecedes(installed, $0.version) }
                .map(\.version)
                .max { MarketplaceContract.versionPrecedes($0, $1) }
            return available.map { Update(id: id, installedVersion: installed, availableVersion: $0) }
        }
    }

    /// Uninstalls a release the user installed. Components that an installed
    /// template still needs stay as dependencies; templates release their
    /// dependencies. Returns the keys whose files were removed.
    @discardableResult
    func uninstall(id: String, version: String) throws -> [String] {
        var state = try state()
        guard let index = state.items.firstIndex(where: { $0.id == id && $0.version == version && $0.explicit }) else {
            throw MarketplaceLibraryError.notInstalled("\(id)@\(version)")
        }
        state.items[index].explicit = false
        let retained = Self.retainedKeys(state.items)
        let removed = state.items.filter { !retained.contains($0.key) }
        state.items.removeAll { !retained.contains($0.key) }
        try write(state)
        for item in removed {
            let directory = directory(for: item)
            try? FileManager.default.removeItem(at: directory)
            removeEmptyDirectories(upTo: releasesRoot, from: directory.deletingLastPathComponent())
        }
        return removed.map(\.key)
    }

    /// Removes `directory` and its empty ancestors, stopping below `limit`.
    func removeEmptyDirectories(upTo limit: URL, from directory: URL) {
        var current = directory.standardizedFileURL
        let stop = limit.standardizedFileURL.path
        while current.path.hasPrefix(stop + "/"),
              (try? FileManager.default.contentsOfDirectory(atPath: current.path))?.isEmpty == true {
            try? FileManager.default.removeItem(at: current)
            current = current.deletingLastPathComponent()
        }
    }

    /// Explicit releases plus the components their templates need.
    static func retainedKeys(_ items: [Item]) -> Set<String> {
        var keys = Set(items.filter(\.explicit).map(\.key))
        for item in items where item.explicit {
            keys.formUnion(item.dependencies)
        }
        return keys
    }
}

enum MarketplaceLibraryError: LocalizedError, Equatable {
    case unsupportedState(String)
    case notInstalled(String)
    case corrupt(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedState(let schema):
            "The Marketplace library uses unsupported schema '\(schema)'."
        case .notInstalled(let key):
            "\(key) is not installed."
        case .corrupt(let key):
            "The installed copy of \(key) failed validation; reinstall it."
        }
    }
}
