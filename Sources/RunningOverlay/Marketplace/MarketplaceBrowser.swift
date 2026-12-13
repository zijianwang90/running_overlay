import Foundation

/// Pure browsing logic for the in-app Marketplace (M3, M4): latest versions,
/// local search and filters, featured collections, app compatibility and
/// template dependency inventories.
/// Everything works on a verified catalog snapshot, online or cached.
enum MarketplaceBrowser {
    struct Query: Equatable {
        var text = ""
        var type: MarketplaceListingManifest.Kind?
        var activity: String?
        var tag: String?
    }

    struct Collection: Identifiable, Equatable {
        var id: String
        var name: String
        var description: String?
        var listings: [MarketplaceIndex.Listing]
    }

    /// The newest version of every listing, ordered by name.
    static func latestListings(_ index: MarketplaceIndex) -> [MarketplaceIndex.Listing] {
        var newest: [String: MarketplaceIndex.Listing] = [:]
        for listing in index.listings {
            if let current = newest[listing.id], !MarketplaceContract.versionPrecedes(current.version, listing.version) {
                continue
            }
            newest[listing.id] = listing
        }
        return newest.values.sorted { lhs, rhs in
            let order = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
            return order == .orderedSame ? lhs.id < rhs.id : order == .orderedAscending
        }
    }

    /// Every version of one listing, newest first.
    static func versions(of id: String, in index: MarketplaceIndex) -> [MarketplaceIndex.Listing] {
        index.listings
            .filter { $0.id == id }
            .sorted { MarketplaceContract.versionPrecedes($1.version, $0.version) }
    }

    static func filter(
        _ listings: [MarketplaceIndex.Listing],
        query: Query,
        taxonomy: MarketplaceActivityTaxonomy
    ) -> [MarketplaceIndex.Listing] {
        let terms = query.text.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        return listings.filter { listing in
            if let type = query.type, listing.type != type { return false }
            if let activity = query.activity, !listing.activities.contains(activity) { return false }
            if let tag = query.tag, !listing.tags.contains(tag) { return false }
            guard !terms.isEmpty else { return true }
            let haystack = searchText(listing, taxonomy: taxonomy)
            return terms.allSatisfy { haystack.contains($0) }
        }
    }

    private static func searchText(_ listing: MarketplaceIndex.Listing, taxonomy: MarketplaceActivityTaxonomy) -> String {
        var parts = [listing.id, listing.name, listing.description, listing.creator.name, listing.creator.id]
        parts += listing.tags
        for id in listing.activities {
            parts.append(id)
            parts.append(taxonomy.displayName(for: id))
            parts += taxonomy.activity(id)?.aliases ?? []
        }
        return parts.joined(separator: " ").lowercased()
    }

    /// Activities used by at least one listing, labelled from the taxonomy.
    static func activities(
        in listings: [MarketplaceIndex.Listing],
        taxonomy: MarketplaceActivityTaxonomy
    ) -> [(id: String, name: String)] {
        Set(listings.flatMap(\.activities))
            .map { (id: $0, name: taxonomy.displayName(for: $0)) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func tags(in listings: [MarketplaceIndex.Listing]) -> [String] {
        Set(listings.flatMap(\.tags)).sorted()
    }

    /// Featured collections with the newest version of each item, in the
    /// curated order. Items missing from the index are skipped.
    static func discover(_ snapshot: MarketplaceCatalogSnapshot) -> [Collection] {
        let latest = Dictionary(latestListings(snapshot.index).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return snapshot.featured.compactMap { collection in
            let listings = collection.items.compactMap { latest[$0] }
            guard !listings.isEmpty else { return nil }
            return Collection(id: collection.id, name: collection.name, description: collection.description, listings: listings)
        }
    }

    // MARK: - Compatibility

    enum Availability: Equatable {
        case available
        /// The listing needs a newer app build.
        case requiresApp(String)
    }

    static var hostAppVersion: String? {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }

    /// Whether this app build can install the listing. A development build
    /// without a version string is treated as current.
    static func availability(
        of listing: MarketplaceIndex.Listing,
        appVersion: String? = hostAppVersion
    ) -> Availability {
        let required = listing.compatibility.minAppVersion
        if let appVersion,
           MarketplaceContract.matches(appVersion, MarketplaceContract.versionPattern),
           MarketplaceContract.matches(required, MarketplaceContract.versionPattern),
           MarketplaceContract.versionPrecedes(appVersion, required) {
            return .requiresApp(required)
        }
        if let spec = listing.compatibility.componentSpec, spec != MarketplaceContract.componentSpec {
            return .requiresApp(required)
        }
        return .available
    }

    // MARK: - Template inventory

    /// What installing a template involves (M4): every dependency with where
    /// it comes from, and what still has to be downloaded.
    struct TemplateInventory: Equatable {
        enum Status: Equatable {
            /// Ships with the app.
            case bundled
            /// Carried inside the template itself.
            case embedded
            /// Already in the library with the pinned hash.
            case installed
            /// Downloaded on install, with its size in bytes.
            case download(Int)
            /// Pinned to a release the catalog does not offer.
            case unavailable
        }

        struct Entry: Equatable, Identifiable {
            var dependency: MarketplaceDependency
            var name: String
            var status: Status
            var id: String { "\(dependency.source.rawValue):\(dependency.key)" }
        }

        var entries: [Entry]
        /// Size of the template release itself; zero when installed.
        var templateBytes: Int

        var downloads: [Entry] {
            entries.filter { if case .download = $0.status { true } else { false } }
        }

        var totalDownloadBytes: Int {
            templateBytes + entries.reduce(0) { total, entry in
                if case .download(let size) = entry.status { total + size } else { total }
            }
        }

        var isComplete: Bool {
            !entries.contains { $0.status == .unavailable }
        }
    }

    static func inventory(
        of template: MarketplaceIndex.Listing,
        index: MarketplaceIndex,
        installed: [MarketplaceLibrary.Item]
    ) -> TemplateInventory {
        let installedHashes = Dictionary(installed.map { ($0.key, $0.sha256) }, uniquingKeysWith: { first, _ in first })
        let entries = (template.dependencies ?? []).map { dependency in
            switch dependency.source {
            case .bundled:
                return TemplateInventory.Entry(dependency: dependency, name: dependency.id, status: .bundled)
            case .embedded:
                return TemplateInventory.Entry(dependency: dependency, name: dependency.id, status: .embedded)
            case .marketplace:
                let release = index.listings.first {
                    $0.type == .component && $0.id == dependency.id && $0.version == dependency.version
                        && $0.artifact.sha256 == dependency.sha256
                }
                let name = release?.name ?? dependency.id
                if let pinned = dependency.sha256, installedHashes[dependency.key] == pinned {
                    return TemplateInventory.Entry(dependency: dependency, name: name, status: .installed)
                }
                guard let release else {
                    return TemplateInventory.Entry(dependency: dependency, name: name, status: .unavailable)
                }
                return TemplateInventory.Entry(dependency: dependency, name: name, status: .download(release.artifact.size))
            }
        }
        let templateInstalled = installedHashes["\(template.id)@\(template.version)"] == template.artifact.sha256
        return TemplateInventory(entries: entries, templateBytes: templateInstalled ? 0 : template.artifact.size)
    }
}
