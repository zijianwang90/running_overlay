import Foundation
import Testing
@testable import RunningOverlay

/// Marketplace M5b: Duplicate as Draft / Remix with AI copy an installed
/// component into the drafts folder and remember its origin for submission.
struct MarketplaceRemixTests {
    static let cardID = MarketplaceLibraryTests.cardID

    struct Fixture {
        var root: URL
        var catalog: URL
        var library: MarketplaceLibrary
        var drafts: ComponentDraftStore
        var registry: MarketplaceRemixRegistry
    }

    private func fixture() throws -> Fixture {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("marketplace-remix-tests-\(UUID().uuidString)")
        let catalog = directory.appendingPathComponent("catalog")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: MarketplaceCatalogTests.reference, to: catalog)
        let index = try MarketplaceInstaller.decodeIndex(
            Data(contentsOf: catalog.appendingPathComponent(MarketplaceCatalogBuilder.indexPath))
        )
        let library = MarketplaceLibrary(root: directory.appendingPathComponent("Marketplace"))
        try MarketplaceInstaller.install(
            id: Self.cardID, version: "1.0.0", index: index,
            source: MarketplaceDirectorySource(root: catalog), library: library
        )
        return Fixture(
            root: directory,
            catalog: catalog,
            library: library,
            drafts: ComponentDraftStore(directory: directory.appendingPathComponent("Drafts")),
            registry: MarketplaceRemixRegistry(library: library)
        )
    }

    private func duplicate(_ fixture: Fixture, name: String = "Card Copy") throws -> MarketplaceRemix.Result {
        let item = try #require(try fixture.library.item(id: Self.cardID, version: "1.0.0"))
        return try MarketplaceRemix.duplicate(
            item, name: name, library: fixture.library, drafts: fixture.drafts, registry: fixture.registry
        )
    }

    @Test func duplicateWritesALoadablePackageWithANewIDAndRecordsTheOrigin() throws {
        let fixture = try fixture()
        let result = try duplicate(fixture)

        #expect(result.componentID.hasPrefix("user."))
        #expect(result.draft.url.pathExtension == ComponentDraftStore.packageExtension)
        #expect(FileManager.default.fileExists(atPath: result.draft.url.appendingPathComponent("assets/badge.png").path))

        let reference = try OverlayComponentLoader.loadReference(at: result.draft.url)
        #expect(reference.id == result.componentID)
        #expect(reference.version == "1.0.0")
        #expect(fixture.drafts.drafts().map(\.id) == [result.draft.id])

        let origin = try #require(fixture.registry.origin(forComponentID: result.componentID))
        #expect(origin.reference == MarketplaceListingReference(id: Self.cardID, version: "1.0.0"))
        #expect(origin.license == "MIT")
        #expect(try fixture.library.item(id: Self.cardID, version: "1.0.0") != nil)
    }

    @Test func duplicateNeverReplacesAnExistingDraft() throws {
        let fixture = try fixture()
        _ = try duplicate(fixture)
        #expect(throws: ComponentDraftError.self) { try duplicate(fixture) }
        #expect(fixture.drafts.drafts().count == 1)
    }

    @Test func submissionFromADuplicatedDraftDeclaresTheRemix() throws {
        let fixture = try fixture()
        let result = try duplicate(fixture)
        let reference = try OverlayComponentLoader.loadReference(at: result.draft.url)
        var submission = MarketplaceSubmissionBuilder.draft(
            component: reference, creator: MarketplaceSubmissionTests.creator,
            library: fixture.library, appVersion: "1.2.0", registry: fixture.registry
        )
        #expect(submission.remixOf == MarketplaceListingReference(id: Self.cardID, version: "1.0.0"))
        #expect(submission.license == "MIT")
        #expect(submission.credits.map(\.asset) == ["assets/badge.png"])

        submission.slug = "my-remix"
        submission.thumbnail = try Data(contentsOf: fixture.catalog.appendingPathComponent("components/example/elapsed-card/1.0.0/thumbnail.png"))
        let activities = try Data(contentsOf: fixture.catalog.appendingPathComponent(MarketplaceCatalogBuilder.taxonomyPath))
        let package = try MarketplaceSubmissionBuilder.prepare(submission, library: fixture.library, activitiesData: activities)
        #expect(package.diagnostics == [])
    }

    @Test func draftWithoutARecordedOriginIsNotARemix() throws {
        let fixture = try fixture()
        let result = try duplicate(fixture)
        let reference = try OverlayComponentLoader.loadReference(at: result.draft.url)
        let submission = MarketplaceSubmissionBuilder.draft(
            component: reference, creator: MarketplaceSubmissionTests.creator,
            library: fixture.library, appVersion: "1.2.0",
            registry: MarketplaceRemixRegistry(library: MarketplaceLibrary(root: fixture.root.appendingPathComponent("Other")))
        )
        #expect(submission.remixOf == nil)
    }

    @Test func aiPromptNamesTheDraftAndAttribution() throws {
        let fixture = try fixture()
        let result = try duplicate(fixture, name: "Card Remix")
        let prompt = MarketplaceRemix.aiPrompt(for: result)
        #expect(prompt.contains("\"\(result.draft.id)\""))
        #expect(prompt.contains(result.componentID))
        #expect(prompt.contains(Self.cardID))
        #expect(prompt.contains("MIT"))
    }

    @Test func reportURLCarriesOnlyPublicListingIdentity() throws {
        let url = MarketplaceRemix.reportURL(id: Self.cardID, version: "1.0.0")
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.host == "github.com")
        #expect(components.path.hasSuffix("/running-overlay-marketplace/issues/new"))
        let query = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(query == [
            "template": "report.yml",
            "title": "Report: \(Self.cardID) 1.0.0",
            "listing": Self.cardID,
            "version": "1.0.0"
        ])
    }
}
