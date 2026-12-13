import Foundation
import Testing
@testable import RunningOverlay

/// Marketplace M2: the local library and installer. Installs from a
/// temporary copy of the synthetic reference catalog through the directory
/// source; nothing touches the network.
struct MarketplaceLibraryTests {
    static let reference = MarketplaceCatalogTests.reference
    static let cardID = "community.example.elapsed-card"
    static let templateID = "community.example.open-water"
    static let cardKey = "\(cardID)@1.0.0"
    static let templateKey = "\(templateID)@1.0.0"

    struct Fixture {
        var catalog: URL
        var library: MarketplaceLibrary
        var index: MarketplaceIndex

        var source: MarketplaceDirectorySource { MarketplaceDirectorySource(root: catalog) }

        @discardableResult
        func install(_ id: String, _ version: String = "1.0.0") throws -> MarketplaceInstaller.Result {
            try MarketplaceInstaller.install(id: id, version: version, index: index, source: source, library: library)
        }

        func installedReleaseDirectories() -> [String] {
            let root = library.releasesRoot
            guard let enumerator = FileManager.default.enumerator(atPath: root.path) else { return [] }
            return enumerator.compactMap { $0 as? String }
                .filter { $0.split(separator: "/").count == 4 }
                .sorted()
        }
    }

    private func fixture() throws -> Fixture {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("marketplace-library-\(UUID().uuidString)")
        let catalog = directory.appendingPathComponent("catalog")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: Self.reference, to: catalog)
        let index = try MarketplaceInstaller.decodeIndex(
            Data(contentsOf: catalog.appendingPathComponent(MarketplaceCatalogBuilder.indexPath))
        )
        return Fixture(
            catalog: catalog,
            library: MarketplaceLibrary(root: directory.appendingPathComponent("Marketplace")),
            index: index
        )
    }

    private func listing(_ index: MarketplaceIndex, _ id: String) throws -> MarketplaceIndex.Listing {
        try #require(index.listings.first { $0.id == id })
    }

    /// Replaces a release file and updates the index entry so its hashes stay
    /// self-consistent; only the M1 release validator can catch the change.
    private func replace(_ path: String, in listingID: String, with data: Data, fixture: inout Fixture) throws {
        let position = try #require(fixture.index.listings.firstIndex { $0.id == listingID })
        var listing = fixture.index.listings[position]
        try data.write(to: fixture.catalog.appendingPathComponent(listing.path).appendingPathComponent(path))
        var files = listing.artifact.files
        let file = try #require(files.firstIndex { $0.path == path })
        files[file] = MarketplaceArtifactFile(path: path, size: data.count, sha256: MarketplaceArtifactHasher.sha256(data))
        listing.artifact = MarketplaceIndex.Artifact(
            sha256: MarketplaceArtifactHasher.aggregate(files),
            size: files.reduce(0) { $0 + $1.size },
            files: files
        )
        fixture.index.listings[position] = listing
    }

    // MARK: - Install

    @Test func templateInstallPullsPinnedComponentAndMaterializesOffline() throws {
        let fixture = try fixture()
        let result = try fixture.install(Self.templateID)
        #expect(result.installed == [Self.cardKey, Self.templateKey])
        #expect(result.reused.isEmpty)

        let items = try fixture.library.items()
        #expect(items.map(\.key) == [Self.cardKey, Self.templateKey])
        #expect(items.map(\.explicit) == [false, true])
        #expect(items.last?.dependencies == [Self.cardKey])
        #expect(fixture.installedReleaseDirectories() == [
            "components/example/elapsed-card/1.0.0",
            "templates/example/open-water/1.0.0"
        ])

        let cardListing = try listing(fixture.index, Self.cardID)
        let reference = try fixture.library.componentReference(id: Self.cardID, version: "1.0.0")
        #expect(reference.source == .imported)
        #expect(reference.definition != nil)
        #expect(reference.assets?.keys.sorted() == ["assets/badge.png"])
        #expect(reference.distribution == OverlayComponentDistribution(
            listingId: Self.cardID, version: "1.0.0", sha256: cardListing.artifact.sha256
        ))
        #expect(OverlayComponentRegistry.definition(for: reference) != nil)

        let template = try fixture.library.template(id: Self.templateID, version: "1.0.0")
        let cards = template.elements.compactMap(\.componentReference).filter { $0.id == Self.cardID }
        #expect(!cards.isEmpty)
        #expect(cards.allSatisfy { $0.distribution?.sha256 == cardListing.artifact.sha256 })
        let others = template.elements.compactMap(\.componentReference).filter { $0.id != Self.cardID }
        #expect(others.allSatisfy { $0.distribution == nil })
        #expect((try? FileManager.default.contentsOfDirectory(atPath: fixture.library.stagingRoot.path))?.isEmpty ?? true)
    }

    @Test func installedDependenciesAreReusedAndReinstallIsIdempotent() throws {
        let fixture = try fixture()
        try fixture.install(Self.cardID)
        let plan = try MarketplaceInstaller.plan(
            id: Self.templateID, version: "1.0.0", index: fixture.index, library: fixture.library
        )
        #expect(plan.fetch.map(\.id) == [Self.templateID])
        #expect(plan.reused == [Self.cardKey])
        try MarketplaceInstaller.commit(plan, files: MarketplaceInstaller.fetch(plan, from: fixture.source), library: fixture.library)
        #expect(try fixture.library.items().map(\.explicit) == [true, true])

        let again = try fixture.install(Self.templateID)
        #expect(again.installed.isEmpty)
        #expect(try fixture.library.items().count == 2)
    }

    // MARK: - Integrity and atomicity

    @Test func tamperedBytesFailBeforeAnyLibraryWrite() throws {
        let fixture = try fixture()
        let card = try listing(fixture.index, Self.cardID)
        let thumbnail = fixture.catalog.appendingPathComponent(card.path).appendingPathComponent("thumbnail.png")
        var bytes = try Data(contentsOf: thumbnail)
        bytes[bytes.count - 1] ^= 0xFF
        try bytes.write(to: thumbnail)

        #expect(throws: MarketplaceInstallError.artifactMismatch(Self.cardKey)) {
            try fixture.install(Self.templateID)
        }
        #expect(try fixture.library.items().isEmpty)
        #expect(fixture.installedReleaseDirectories().isEmpty)
        #expect((try? FileManager.default.contentsOfDirectory(atPath: fixture.library.releasesRoot.path))?.isEmpty ?? true)
    }

    @Test func releaseValidatorRunsEvenWhenIndexHashesAreConsistent() throws {
        var fixture = try fixture()
        try fixture.install(Self.cardID)
        let before = try fixture.library.state()
        try replace("thumbnail.png", in: Self.templateID, with: Data("not an image".utf8), fixture: &fixture)

        #expect {
            try fixture.install(Self.templateID)
        } throws: { error in
            guard case MarketplaceInstallError.invalid(let diagnostics) = error else { return false }
            return diagnostics.contains { $0.code == "image-invalid" }
        }
        #expect(try fixture.library.state() == before)
        #expect(fixture.installedReleaseDirectories() == ["components/example/elapsed-card/1.0.0"])
        #expect((try? FileManager.default.contentsOfDirectory(atPath: fixture.library.stagingRoot.path))?.isEmpty ?? true)
    }

    @Test func untrustedIndexEntriesAreRejected() throws {
        let fixture = try fixture()
        let card = try listing(fixture.index, Self.cardID)

        var traversal = card
        traversal.path = "components/example/../../escape/1.0.0"
        #expect(throws: MarketplaceInstallError.unsafePath(traversal.path)) { try MarketplaceInstaller.checkEntry(traversal) }

        var unsafeFile = card
        unsafeFile.artifact.files[0].path = "../LICENSE"
        #expect(throws: MarketplaceInstallError.unsafePath("../LICENSE")) { try MarketplaceInstaller.checkEntry(unsafeFile) }

        var wrongHash = card
        wrongHash.artifact.sha256 = "sha256:" + String(repeating: "0", count: 64)
        #expect(throws: MarketplaceInstallError.artifactMismatch(Self.cardKey)) { try MarketplaceInstaller.checkEntry(wrongHash) }

        var oversized = card
        oversized.artifact.files = (0...MarketplaceArtifactHasher.maximumFileCount).map {
            MarketplaceArtifactFile(path: "file\($0).txt", size: 1, sha256: card.artifact.files[0].sha256)
        }
        #expect(throws: MarketplaceInstallError.tooLarge(Self.cardKey)) { try MarketplaceInstaller.checkEntry(oversized) }

        var mispinned = fixture.index
        let templatePosition = try #require(mispinned.listings.firstIndex { $0.id == Self.templateID })
        let dependency = try #require(mispinned.listings[templatePosition].dependencies?.firstIndex { $0.source == .marketplace })
        mispinned.listings[templatePosition].dependencies?[dependency].sha256 = "sha256:" + String(repeating: "1", count: 64)
        #expect(throws: MarketplaceInstallError.dependencyUnresolved(Self.cardKey)) {
            try MarketplaceInstaller.plan(id: Self.templateID, version: "1.0.0", index: mispinned, library: fixture.library)
        }
    }

    @Test func directorySourceRejectsUnsafePathsAndOversizedFiles() throws {
        let fixture = try fixture()
        #expect(throws: MarketplaceInstallError.unsafePath("../catalog/catalog/index.json")) {
            try fixture.source.data(at: "../catalog/catalog/index.json", maximumBytes: 1_000_000)
        }
        #expect(throws: MarketplaceInstallError.tooLarge("catalog/index.json")) {
            try fixture.source.data(at: "catalog/index.json", maximumBytes: 10)
        }
    }

    // MARK: - Uninstall and updates

    @Test func uninstallKeepsComponentsThatInstalledTemplatesNeed() throws {
        let fixture = try fixture()
        try fixture.install(Self.templateID)
        #expect(throws: MarketplaceLibraryError.notInstalled(Self.cardKey)) {
            try fixture.library.uninstall(id: Self.cardID, version: "1.0.0")
        }

        try fixture.install(Self.cardID)
        #expect(try fixture.library.uninstall(id: Self.templateID, version: "1.0.0") == [Self.templateKey])
        #expect(fixture.installedReleaseDirectories() == ["components/example/elapsed-card/1.0.0"])

        try fixture.install(Self.templateID)
        #expect(try fixture.library.uninstall(id: Self.cardID, version: "1.0.0").isEmpty)
        #expect(try fixture.library.items().first { $0.id == Self.cardID }?.explicit == false)
        #expect(try fixture.library.uninstall(id: Self.templateID, version: "1.0.0") == [Self.cardKey, Self.templateKey])
        #expect(try fixture.library.items().isEmpty)
        #expect(fixture.installedReleaseDirectories().isEmpty)
    }

    @Test func updatesListNewerVersionsOfExplicitInstallsOnly() throws {
        let fixture = try fixture()
        try fixture.install(Self.templateID)
        var index = fixture.index
        for id in [Self.cardID, Self.templateID] {
            var newer = try listing(index, id)
            newer.version = "1.1.0"
            index.listings.append(newer)
        }
        #expect(try fixture.library.updates(in: index) == [
            MarketplaceLibrary.Update(id: Self.templateID, installedVersion: "1.0.0", availableVersion: "1.1.0")
        ])
    }

    // MARK: - CLI

    @Test func cliParsesLibraryCommands() throws {
        let install = try MarketplaceCLICommand.parse(arguments: [
            "RunningOverlay", "--marketplace-install", "\(Self.templateKey)",
            "--marketplace-catalog", "/tmp/catalog", "--marketplace-library", "/tmp/library"
        ])
        #expect(install == .install(
            id: Self.templateID, version: "1.0.0",
            catalog: URL(fileURLWithPath: "/tmp/catalog"), library: URL(fileURLWithPath: "/tmp/library")
        ))
        #expect(try MarketplaceCLICommand.parse(arguments: ["RunningOverlay", "--marketplace-list"]) == .list(library: nil))
        #expect(throws: ComponentCLIError.self) {
            try MarketplaceCLICommand.parse(arguments: ["RunningOverlay", "--marketplace-install", Self.templateKey])
        }
    }
}
