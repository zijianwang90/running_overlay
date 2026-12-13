import Foundation
import Testing
@testable import RunningOverlay

/// Marketplace M3 and M4: the trusted-origin client, catalog cache, browsing
/// logic, template inventories and application, and the window's store. A
/// fake transport serves a temporary copy of the reference catalog, so
/// nothing touches the network.
struct MarketplaceBrowserTests {
    static let origin = MarketplaceOrigin.trusted
    static let cardID = MarketplaceLibraryTests.cardID
    static let templateID = MarketplaceLibraryTests.templateID

    /// Serves files below `origin` from a local catalog directory, with
    /// optional replacement bytes per origin-relative path.
    struct DirectoryTransport: MarketplaceTransport {
        var root: URL
        var overrides: [String: Data] = [:]
        var offline = false

        func data(from url: URL, maximumBytes: Int) async throws -> Data {
            if offline { throw MarketplaceNetworkError.offline }
            guard MarketplaceOrigin.isWithin(url, origin: MarketplaceBrowserTests.origin) else {
                throw MarketplaceNetworkError.untrustedURL(url.absoluteString)
            }
            let prefix = MarketplaceBrowserTests.origin.path(percentEncoded: true)
            let path = String(url.path(percentEncoded: true).dropFirst(prefix.count))
            let data = try overrides[path] ?? Data(contentsOf: root.appendingPathComponent(path))
            guard data.count <= maximumBytes else { throw MarketplaceNetworkError.tooLarge(path) }
            return data
        }
    }

    struct Fixture {
        var catalog: URL
        var library: MarketplaceLibrary

        func remote(overrides: [String: Data] = [:], offline: Bool = false) -> MarketplaceRemote {
            MarketplaceRemote(origin: MarketplaceBrowserTests.origin, transport: DirectoryTransport(root: catalog, overrides: overrides, offline: offline))
        }

        var cache: MarketplaceCatalogCache {
            MarketplaceCatalogCache(root: library.root.appendingPathComponent("Cache"))
        }
    }

    private func fixture() throws -> Fixture {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("marketplace-browser-\(UUID().uuidString)")
        let catalog = directory.appendingPathComponent("catalog")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: MarketplaceCatalogTests.reference, to: catalog)
        return Fixture(catalog: catalog, library: MarketplaceLibrary(root: directory.appendingPathComponent("Marketplace")))
    }

    // MARK: - Trusted origin

    @Test func originAcceptsOnlyHTTPSPathsBelowTheTrustedOrigin() throws {
        let index = try MarketplaceOrigin.url(for: "catalog/index.json")
        #expect(index.absoluteString == "https://zijianwang90.github.io/running-overlay-marketplace/catalog/index.json")
        for path in ["../catalog/index.json", "catalog//index.json", "/catalog/index.json", "catalog/index.json?x=1",
                     "https://example.com/index.json", ".hidden", ""] {
            #expect(throws: MarketplaceInstallError.self, "\(path)") { try MarketplaceOrigin.url(for: path) }
        }
        let outside = [
            "http://zijianwang90.github.io/running-overlay-marketplace/catalog/index.json",
            "https://example.github.io/running-overlay-marketplace/catalog/index.json",
            "https://zijianwang90.github.io/other/catalog/index.json",
            "https://zijianwang90.github.io/running-overlay-marketplace-evil/index.json",
            "https://zijianwang90.github.io:8443/running-overlay-marketplace/index.json",
            "https://user@zijianwang90.github.io/running-overlay-marketplace/index.json",
            "https://zijianwang90.github.io/running-overlay-marketplace/catalog/index.json?redirect=1"
        ]
        for string in outside {
            #expect(!MarketplaceOrigin.isWithin(try #require(URL(string: string))), "\(string)")
        }
    }

    @Test func sessionTransportRefusesURLsOutsideTheOriginWithoutRequesting() async throws {
        let transport = MarketplaceURLSessionTransport()
        let outside = try #require(URL(string: "https://example.com/running-overlay-marketplace/catalog/index.json"))
        await #expect(throws: MarketplaceNetworkError.untrustedURL(outside.absoluteString)) {
            try await transport.data(from: outside, maximumBytes: 1024)
        }
    }

    // MARK: - Catalog and cache

    @Test func fetchedCatalogIsVerifiedAgainstTheIndex() async throws {
        let fixture = try fixture()
        let snapshot = try await fixture.remote().fetchCatalog()
        #expect(snapshot.index.listings.count == 2)
        #expect(snapshot.taxonomy.activity("running") != nil)
        #expect(snapshot.featured.map(\.id) == ["getting-started"])

        await #expect(throws: MarketplaceInstallError.self) {
            try await fixture.remote(overrides: ["catalog/activities.json": Data("{}".utf8)]).fetchCatalog()
        }
        await #expect(throws: MarketplaceNetworkError.self) {
            try await fixture.remote(overrides: ["catalog/index.json": Data(count: MarketplaceOrigin.maximumIndexBytes + 1)]).fetchCatalog()
        }
    }

    @Test func cacheRoundTripsAndRejectsTamperingOrAnotherOrigin() async throws {
        let fixture = try fixture()
        let snapshot = try await fixture.remote().fetchCatalog()
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        try fixture.cache.save(snapshot, origin: Self.origin, fetchedAt: date)

        let loaded = try #require(fixture.cache.load(origin: Self.origin))
        #expect(loaded.fetchedAt == date)
        #expect(loaded.snapshot.indexData == snapshot.indexData)
        #expect(fixture.cache.load(origin: try #require(URL(string: "https://example.com/catalog/"))) == nil)

        try Data("tampered".utf8).write(to: fixture.cache.activitiesURL)
        #expect(fixture.cache.load(origin: Self.origin) == nil)

        let image = Data("png bytes".utf8)
        let hash = MarketplaceArtifactHasher.sha256(image)
        fixture.cache.storeImage(image, sha256: hash)
        #expect(fixture.cache.image(sha256: hash) == image)
        fixture.cache.storeImage(image, sha256: "sha256:" + String(repeating: "0", count: 64))
        #expect(fixture.cache.image(sha256: "sha256:" + String(repeating: "0", count: 64)) == nil)
    }

    // MARK: - Install over the transport

    @Test func installDownloadsVerifiesAndCommitsThroughTheInstaller() async throws {
        let fixture = try fixture()
        let remote = fixture.remote()
        let snapshot = try await remote.fetchCatalog()
        let result = try await MarketplaceStore.performInstall(
            id: Self.templateID, version: "1.0.0", index: snapshot.index, library: fixture.library, remote: remote
        )
        #expect(result.installed == [MarketplaceLibraryTests.cardKey, MarketplaceLibraryTests.templateKey])
        let reference = try fixture.library.componentReference(id: Self.cardID, version: "1.0.0")
        #expect(reference.distribution?.listingId == Self.cardID)
        #expect(!FileManager.default.fileExists(atPath: fixture.library.root.appendingPathComponent(".downloads").path))
    }

    @Test func tamperedDownloadLeavesTheLibraryUntouched() async throws {
        let fixture = try fixture()
        let snapshot = try await fixture.remote().fetchCatalog()
        let card = try #require(snapshot.index.listings.first { $0.id == Self.cardID })
        let remote = fixture.remote(overrides: ["\(card.path)/component.json": Data("{}".utf8)])
        await #expect(throws: MarketplaceInstallError.self) {
            try await MarketplaceStore.performInstall(
                id: Self.cardID, version: "1.0.0", index: snapshot.index, library: fixture.library, remote: remote
            )
        }
        #expect(try fixture.library.items().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: fixture.library.root.appendingPathComponent(".downloads").path))
    }

    // MARK: - Browsing

    @Test func browserFiltersLocallyAndListsVersionsNewestFirst() async throws {
        let fixture = try fixture()
        var snapshot = try await fixture.remote().fetchCatalog()
        var older = try #require(snapshot.index.listings.first { $0.id == Self.cardID })
        older.version = "0.9.0"
        snapshot.index.listings.append(older)

        let latest = MarketplaceBrowser.latestListings(snapshot.index)
        #expect(latest.map(\.id) == [Self.cardID, Self.templateID])
        #expect(latest.first?.version == "1.0.0")
        #expect(MarketplaceBrowser.versions(of: Self.cardID, in: snapshot.index).map(\.version) == ["1.0.0", "0.9.0"])

        let taxonomy = snapshot.taxonomy
        func ids(_ query: MarketplaceBrowser.Query) -> [String] {
            MarketplaceBrowser.filter(latest, query: query, taxonomy: taxonomy).map(\.id)
        }
        #expect(ids(.init(text: "elapsed")) == [Self.cardID, Self.templateID])
        #expect(ids(.init(text: "optional heart-rate")) == [Self.cardID])
        #expect(ids(.init(text: "OWS")).contains(Self.templateID))
        #expect(ids(.init(type: .component)) == [Self.cardID])
        #expect(ids(.init(tag: "landscape")) == [Self.templateID])
        #expect(ids(.init(text: "no such thing")).isEmpty)
        #expect(MarketplaceBrowser.activities(in: latest, taxonomy: taxonomy).contains { $0.id == "running" && $0.name == "Running" })

        let discover = MarketplaceBrowser.discover(snapshot)
        #expect(discover.map(\.id) == ["getting-started"])
        #expect(discover.first?.listings.map(\.id) == [Self.templateID, Self.cardID])
    }

    @Test func availabilityExplainsNewerApps() async throws {
        let fixture = try fixture()
        let snapshot = try await fixture.remote().fetchCatalog()
        var card = try #require(snapshot.index.listings.first { $0.id == Self.cardID })
        let template = try #require(snapshot.index.listings.first { $0.id == Self.templateID })
        #expect(MarketplaceBrowser.availability(of: card, appVersion: "1.0.0") == .available)
        #expect(MarketplaceBrowser.availability(of: card, appVersion: nil) == .available)
        card.compatibility.minAppVersion = "2.1.0"
        #expect(MarketplaceBrowser.availability(of: card, appVersion: "1.4.0") == .requiresApp("2.1.0"))
        #expect(MarketplaceBrowser.availability(of: template, appVersion: "9.0.0") == .available)
    }

    // MARK: - Templates (M4)

    @Test func templateInventoryShowsSourcesAndOnlyMissingDownloads() async throws {
        let fixture = try fixture()
        let remote = fixture.remote()
        let index = try await remote.fetchCatalog().index
        let template = try #require(index.listings.first { $0.id == Self.templateID })
        let card = try #require(index.listings.first { $0.id == Self.cardID })

        func status(_ inventory: MarketplaceBrowser.TemplateInventory, _ id: String) -> MarketplaceBrowser.TemplateInventory.Status? {
            inventory.entries.first { $0.dependency.id == id }?.status
        }
        let fresh = MarketplaceBrowser.inventory(of: template, index: index, installed: [])
        #expect(status(fresh, "studio.numeric") == .bundled)
        #expect(status(fresh, "community.friend.distance-dot") == .embedded)
        #expect(status(fresh, Self.cardID) == .download(card.artifact.size))
        #expect(fresh.entries.first { $0.dependency.id == Self.cardID }?.name == card.name)
        #expect(fresh.downloads.map(\.dependency.id) == [Self.cardID])
        #expect(fresh.totalDownloadBytes == card.artifact.size + template.artifact.size)
        #expect(fresh.isComplete)

        try await MarketplaceStore.performInstall(id: Self.cardID, version: "1.0.0", index: index, library: fixture.library, remote: remote)
        let withCard = MarketplaceBrowser.inventory(of: template, index: index, installed: try fixture.library.items())
        #expect(status(withCard, Self.cardID) == .installed)
        #expect(withCard.downloads.isEmpty)
        #expect(withCard.totalDownloadBytes == template.artifact.size)

        try await MarketplaceStore.performInstall(id: Self.templateID, version: "1.0.0", index: index, library: fixture.library, remote: remote)
        #expect(MarketplaceBrowser.inventory(of: template, index: index, installed: try fixture.library.items()).totalDownloadBytes == 0)

        var delisted = index
        delisted.listings.removeAll { $0.id == Self.cardID }
        let missing = MarketplaceBrowser.inventory(of: template, index: delisted, installed: [])
        #expect(status(missing, Self.cardID) == .unavailable)
        #expect(!missing.isComplete)
    }

    @MainActor
    @Test func appliedTemplateIsOneUndoPointAndKeepsWorkingAfterUninstall() async throws {
        let fixture = try fixture()
        let store = MarketplaceStore(library: fixture.library, remote: fixture.remote(), cache: fixture.cache)
        await store.refresh()
        try await MarketplaceStore.performInstall(
            id: Self.templateID, version: "1.0.0", index: try #require(store.snapshot?.index), library: fixture.library, remote: store.remote
        )
        store.reloadLibrary()
        let item = try #require(store.installedItem(id: Self.templateID, version: "1.0.0"))
        let expected = try fixture.library.template(id: Self.templateID, version: "1.0.0")

        let templatesURL = fixture.library.root.deletingLastPathComponent().appendingPathComponent("OverlayTemplates.json")
        let project = ProjectDocument(overlayTemplateStore: OverlayTemplateStore(fileURL: templatesURL))
        project.addOverlayElement(.elevationChart)
        let before = project.overlayLayout

        store.applyTemplate(item, project: project)
        #expect(store.notice == nil)
        #expect(project.overlayLayout.elements.count == expected.elements.count)
        let marketplaceReferences = project.overlayLayout.elements.compactMap { $0.component?.reference }.filter { $0.distribution != nil }
        #expect(!marketplaceReferences.isEmpty)
        #expect(Set(marketplaceReferences.map(\.distribution?.listingId)) == [Self.cardID])
        #expect(project.overlayTemplates.map(\.name) == [expected.name])

        project.undo()
        #expect(project.overlayLayout == before)

        store.applyTemplate(item, project: project)
        store.addTemplateToMyTemplates(item, project: project)
        #expect(project.overlayTemplates.count == 1)

        store.uninstall(item)
        #expect(try fixture.library.items().isEmpty)

        let reopened = ProjectDocument(overlayTemplateStore: OverlayTemplateStore(fileURL: templatesURL))
        let saved = try #require(reopened.overlayTemplates.first)
        reopened.applyOverlayTemplate(saved.id)
        #expect(reopened.overlayLayout.elements.count == expected.elements.count)
        let offlineReference = try #require(
            reopened.overlayLayout.elements.compactMap { $0.component?.reference }.first { $0.distribution != nil }
        )
        #expect(offlineReference.distribution?.listingId == Self.cardID)
        #expect(offlineReference.source == .imported)
    }

    @MainActor
    @Test func marketplaceTemplateKeepsLocalNameAndIdentityConflictRules() async throws {
        let fixture = try fixture()
        let remote = fixture.remote()
        try await MarketplaceStore.performInstall(
            id: Self.templateID, version: "1.0.0", index: try await remote.fetchCatalog().index, library: fixture.library, remote: remote
        )
        let template = try fixture.library.template(id: Self.templateID, version: "1.0.0")
        let templatesURL = fixture.library.root.deletingLastPathComponent().appendingPathComponent("OverlayTemplates.json")
        let project = ProjectDocument(overlayTemplateStore: OverlayTemplateStore(fileURL: templatesURL))
        project.addOverlayElement(.elevationChart)
        project.saveOverlayTemplate(named: template.name)
        var clash = try #require(project.overlayTemplates.first)
        clash.id = template.id
        project.overlayTemplates[0] = clash

        let added = project.addMarketplaceOverlayTemplate(template)
        #expect(added.name == "\(template.name) Copy")
        #expect(added.id != template.id)
        #expect(project.overlayTemplates.count == 2)
    }

    // MARK: - Store

    @MainActor
    @Test func storeShowsTheCachedCatalogAndExplainsWhenOffline() async throws {
        let fixture = try fixture()
        let snapshot = try await fixture.remote().fetchCatalog()
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        try fixture.cache.save(snapshot, origin: Self.origin, fetchedAt: date)

        let store = MarketplaceStore(library: fixture.library, remote: fixture.remote(offline: true), cache: fixture.cache)
        store.open()
        #expect(store.snapshot?.index == snapshot.index)
        #expect(store.catalogDate == date)
        await store.refresh()
        #expect(!store.isLive)
        #expect(store.refreshError == MarketplaceNetworkError.offline.errorDescription)
        #expect(store.snapshot?.index == snapshot.index)
    }

    @MainActor
    @Test func storeRefreshCachesTheCatalogAndAddsInstalledComponentsToProjects() async throws {
        let fixture = try fixture()
        let store = MarketplaceStore(library: fixture.library, remote: fixture.remote(), cache: fixture.cache)
        await store.refresh()
        #expect(store.isLive)
        #expect(store.refreshError == nil)
        #expect(fixture.cache.load(origin: Self.origin) != nil)

        let card = try #require(store.listing(id: Self.cardID))
        await store.loadImage("thumbnail.png", of: card)
        let thumbnail = try #require(store.image("thumbnail.png", of: card))
        #expect(fixture.cache.image(sha256: MarketplaceArtifactHasher.sha256(thumbnail)) == thumbnail)

        try await MarketplaceStore.performInstall(
            id: Self.cardID, version: "1.0.0", index: try #require(store.snapshot?.index), library: fixture.library, remote: store.remote
        )
        store.reloadLibrary()
        let item = try #require(store.installedItem(id: Self.cardID, version: "1.0.0"))
        let project = ProjectDocument()
        store.addToProject(item, project: project)
        let reference = try #require(project.overlayLayout.elements.first?.component?.reference)
        #expect(reference.distribution?.version == "1.0.0")
        #expect(reference.source == .imported)
        project.undo()
        #expect(project.overlayLayout.elements.isEmpty)
    }
}
