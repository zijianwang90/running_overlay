import AppKit
import Foundation

/// State behind the in-app Marketplace window (M3–M5). Nothing touches the
/// network until the window opens: `open()` shows the last verified catalog
/// from the cache and then refreshes it from the trusted origin. Installs
/// download into a temporary directory, then the M2 installer re-verifies,
/// stages and commits them. Installing never edits the open project;
/// adding or applying is a separate, explicit step.
@MainActor
final class MarketplaceStore: ObservableObject {
    struct Notice: Identifiable, Equatable {
        let id = UUID()
        var title: String
        var message: String
    }

    @Published private(set) var snapshot: MarketplaceCatalogSnapshot?
    /// When the shown catalog was fetched from the origin.
    @Published private(set) var catalogDate: Date?
    /// True once the shown catalog came from the origin in this session.
    @Published private(set) var isLive = false
    @Published private(set) var isRefreshing = false
    /// Why the last refresh failed; downloads are unavailable meanwhile.
    @Published private(set) var refreshError: String?
    @Published private(set) var installedItems: [MarketplaceLibrary.Item] = []
    @Published private(set) var installingKey: String?
    @Published private(set) var images: [String: Data] = [:]
    @Published var notice: Notice?

    let library: MarketplaceLibrary
    let cache: MarketplaceCatalogCache
    let remote: MarketplaceRemote
    private var requestedImages: Set<String> = []

    init(
        library: MarketplaceLibrary = MarketplaceLibrary(),
        remote: MarketplaceRemote = MarketplaceRemote(),
        cache: MarketplaceCatalogCache? = nil
    ) {
        self.library = library
        self.remote = remote
        self.cache = cache ?? MarketplaceCatalogCache(root: library.root.appendingPathComponent("Cache", isDirectory: true))
    }

    // MARK: - Catalog

    /// Shows the cached catalog at once, then refreshes from the origin.
    func open() {
        reloadLibrary()
        if snapshot == nil, let cached = cache.load(origin: remote.origin) {
            snapshot = cached.snapshot
            catalogDate = cached.fetchedAt
        }
        Task { await refresh() }
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            let fetched = try await remote.fetchCatalog()
            let now = Date()
            try? cache.save(fetched, origin: remote.origin, fetchedAt: now)
            snapshot = fetched
            catalogDate = now
            isLive = true
            refreshError = nil
        } catch {
            isLive = false
            refreshError = Self.explain(error)
        }
    }

    var latestListings: [MarketplaceIndex.Listing] {
        snapshot.map { MarketplaceBrowser.latestListings($0.index) } ?? []
    }

    func listing(id: String, version: String? = nil) -> MarketplaceIndex.Listing? {
        guard let index = snapshot?.index else { return nil }
        if let version {
            return index.listings.first { $0.id == id && $0.version == version }
        }
        return MarketplaceBrowser.versions(of: id, in: index).first
    }

    func activityName(_ id: String) -> String {
        snapshot?.taxonomy.displayName(for: id) ?? MarketplaceActivityTaxonomy.readableFallback(for: id)
    }

    // MARK: - Library

    func reloadLibrary() {
        do {
            installedItems = try library.items()
        } catch {
            installedItems = []
            notice = Notice(title: "Marketplace Library Unavailable", message: Self.explain(error))
        }
    }

    func installedItem(id: String, version: String) -> MarketplaceLibrary.Item? {
        installedItems.first { $0.id == id && $0.version == version }
    }

    var updates: [MarketplaceLibrary.Update] {
        guard let index = snapshot?.index else { return [] }
        return (try? library.updates(in: index)) ?? []
    }

    /// What installing a template needs, against the current library.
    func inventory(of template: MarketplaceIndex.Listing) -> MarketplaceBrowser.TemplateInventory? {
        guard template.type == .template, let index = snapshot?.index else { return nil }
        return MarketplaceBrowser.inventory(of: template, index: index, installed: installedItems)
    }

    func install(_ listing: MarketplaceIndex.Listing) {
        guard installingKey == nil, let index = snapshot?.index else { return }
        installingKey = "\(listing.id)@\(listing.version)"
        let library = library
        let remote = remote
        Task {
            defer {
                installingKey = nil
                reloadLibrary()
            }
            do {
                try await Self.performInstall(id: listing.id, version: listing.version, index: index, library: library, remote: remote)
            } catch {
                notice = Notice(title: "Could Not Install \(listing.name)", message: Self.explain(error))
            }
        }
    }

    /// Plans against the library, downloads what the plan needs into a
    /// temporary directory, then lets the installer verify and commit it.
    @discardableResult
    nonisolated static func performInstall(
        id: String,
        version: String,
        index: MarketplaceIndex,
        library: MarketplaceLibrary,
        remote: MarketplaceRemote
    ) async throws -> MarketplaceInstaller.Result {
        let plan = try MarketplaceInstaller.plan(id: id, version: version, index: index, library: library)
        let downloads = library.root
            .appendingPathComponent(".downloads", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer {
            try? FileManager.default.removeItem(at: downloads)
            library.removeEmptyDirectories(upTo: library.root, from: downloads.deletingLastPathComponent())
        }
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        try await remote.download(plan, into: downloads)
        let files = try MarketplaceInstaller.fetch(plan, from: MarketplaceDirectorySource(root: downloads))
        return try MarketplaceInstaller.commit(plan, files: files, library: library)
    }

    func uninstall(_ item: MarketplaceLibrary.Item) {
        do {
            try library.uninstall(id: item.id, version: item.version)
        } catch {
            notice = Notice(title: "Could Not Uninstall", message: Self.explain(error))
        }
        reloadLibrary()
    }

    /// Adds an installed component to the project as one undoable edit. The
    /// definition and assets are embedded, so the project never needs the
    /// library or the network again.
    func addToProject(_ item: MarketplaceLibrary.Item, project: ProjectDocument) {
        do {
            let reference = try library.componentReference(id: item.id, version: item.version)
            project.addComponentElement(reference: reference)
            project.statusMessage = "Added \(item.id) \(item.version) from the Marketplace."
        } catch {
            notice = Notice(title: "Could Not Add Component", message: Self.explain(error))
        }
    }

    /// Materializes an installed template into the user's templates. The
    /// saved copy embeds every definition, so it works without the library.
    func addTemplateToMyTemplates(_ item: MarketplaceLibrary.Item, project: ProjectDocument) {
        do {
            let template = try library.template(id: item.id, version: item.version)
            let saved = project.addMarketplaceOverlayTemplate(template)
            project.statusMessage = "Saved \(saved.name) to My Templates."
        } catch {
            notice = Notice(title: "Could Not Add Template", message: Self.explain(error))
        }
    }

    /// Materializes an installed template and applies it to the project as
    /// one undoable edit.
    func applyTemplate(_ item: MarketplaceLibrary.Item, project: ProjectDocument) {
        do {
            let template = try library.template(id: item.id, version: item.version)
            project.applyMarketplaceOverlayTemplate(template)
        } catch {
            notice = Notice(title: "Could Not Apply Template", message: Self.explain(error))
        }
    }

    // MARK: - Files, remixes and reports (M5)

    /// A verified release file: from the library when installed, else from
    /// the origin with its index hash checked.
    func releaseFile(_ path: String, of listing: MarketplaceIndex.Listing) async throws -> Data {
        if let item = installedItem(id: listing.id, version: listing.version),
           let data = try? library.loadRelease(item).files[path] {
            return data
        }
        return try await remote.releaseFile(path, of: listing)
    }

    /// Copies an installed component into the drafts folder under a free
    /// name. With `withAI`, also copies a starter prompt for the author's AI
    /// client and opens AI Component Studio.
    @discardableResult
    func duplicate(_ item: MarketplaceLibrary.Item, drafts: ComponentDraftLibrary, withAI: Bool) -> MarketplaceRemix.Result? {
        let base = "\(listing(id: item.id, version: item.version)?.name ?? item.id) \(withAI ? "Remix" : "Copy")"
        let existing = Set(drafts.store.drafts().map(\.id))
        var name = base
        var counter = 2
        while existing.contains(ComponentDraftStore.slug(name)) {
            name = "\(base) \(counter)"
            counter += 1
        }
        do {
            let result = try MarketplaceRemix.duplicate(item, name: name, library: library, drafts: drafts.store)
            drafts.refresh()
            if withAI {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(MarketplaceRemix.aiPrompt(for: result), forType: .string)
                drafts.showingAIStudio = true
            }
            notice = Notice(
                title: withAI ? "Remix Draft Ready" : "Draft Created",
                message: withAI
                    ? "“\(name)” is in Overlay Pool › Components › Drafts. A starter prompt is on the clipboard; paste it into your AI client and describe the change."
                    : "“\(name)” is in Overlay Pool › Components › Drafts with a new ID. Submitting it later records it as a remix of \(item.id) \(item.version)."
            )
            return result
        } catch {
            notice = Notice(title: "Could Not Duplicate", message: Self.explain(error))
            return nil
        }
    }

    func report(id: String, version: String) {
        NSWorkspace.shared.open(MarketplaceRemix.reportURL(id: id, version: version))
    }

    // MARK: - Images

    func image(_ path: String, of listing: MarketplaceIndex.Listing) -> Data? {
        guard let file = listing.artifact.files.first(where: { $0.path == path }) else { return nil }
        return images[file.sha256]
    }

    /// Loads a thumbnail or preview from the cache, else from the origin.
    func loadImage(_ path: String, of listing: MarketplaceIndex.Listing) async {
        guard let file = listing.artifact.files.first(where: { $0.path == path }),
              images[file.sha256] == nil,
              requestedImages.insert(file.sha256).inserted else {
            return
        }
        if let cached = cache.image(sha256: file.sha256) {
            images[file.sha256] = cached
            return
        }
        do {
            let data = try await remote.releaseFile(path, of: listing)
            cache.storeImage(data, sha256: file.sha256)
            images[file.sha256] = data
        } catch {
            requestedImages.remove(file.sha256)
        }
    }

    nonisolated static func explain(_ error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}
