import Foundation
import Testing
@testable import RunningOverlay

/// Marketplace M5: submissions are built locally from the reference
/// catalog's installed releases and validated by the catalog builder.
struct MarketplaceSubmissionTests {
    static let cardID = MarketplaceLibraryTests.cardID
    static let templateID = MarketplaceLibraryTests.templateID
    static let creator = MarketplaceCreator(id: "tester", name: "Test Author")

    struct Fixture {
        var root: URL
        var library: MarketplaceLibrary
        var activities: Data
        var thumbnail: Data
    }

    private func fixture() throws -> Fixture {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("marketplace-submission-tests-\(UUID().uuidString)")
        let catalog = directory.appendingPathComponent("catalog")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: MarketplaceCatalogTests.reference, to: catalog)
        let index = try MarketplaceInstaller.decodeIndex(
            Data(contentsOf: catalog.appendingPathComponent(MarketplaceCatalogBuilder.indexPath))
        )
        let library = MarketplaceLibrary(root: directory.appendingPathComponent("Marketplace"))
        try MarketplaceInstaller.install(
            id: Self.templateID, version: "1.0.0", index: index,
            source: MarketplaceDirectorySource(root: catalog), library: library
        )
        return Fixture(
            root: directory,
            library: library,
            activities: try Data(contentsOf: catalog.appendingPathComponent(MarketplaceCatalogBuilder.taxonomyPath)),
            thumbnail: try Data(contentsOf: catalog.appendingPathComponent("components/example/elapsed-card/1.0.0/thumbnail.png"))
        )
    }

    private func componentSubmission(_ fixture: Fixture) throws -> MarketplaceSubmission {
        let reference = try fixture.library.componentReference(id: Self.cardID, version: "1.0.0")
        var submission = MarketplaceSubmissionBuilder.draft(
            component: reference, creator: Self.creator, library: fixture.library, appVersion: "1.2.0"
        )
        submission.slug = "my-card"
        submission.thumbnail = fixture.thumbnail
        return submission
    }

    @Test func componentRemixGetsANewIDAndKeepsAttribution() throws {
        let fixture = try fixture()
        let submission = try componentSubmission(fixture)
        #expect(submission.remixOf == MarketplaceListingReference(id: Self.cardID, version: "1.0.0"))
        #expect(submission.license == "MIT")
        #expect(submission.credits.map(\.asset) == ["assets/badge.png"])
        #expect(submission.minAppVersion == "1.2.0")
        #expect(submission.id == "community.tester.my-card")

        let package = try MarketplaceSubmissionBuilder.prepare(submission, library: fixture.library, activitiesData: fixture.activities)
        #expect(package.diagnostics == [])
        #expect(package.directory == "components/tester/my-card/1.0.0")
        #expect(Set(package.files.keys) == ["manifest.json", "LICENSE", "thumbnail.png", "component.json", "assets/badge.png"])

        let definition = try OverlayJSONValue.decode(try #require(package.files["component.json"]))
        guard case .object(let fields) = definition else { Issue.record("component.json is not an object"); return }
        #expect(fields["id"] == .string("community.tester.my-card"))
        #expect(fields["version"] == .string("1.0.0"))

        var reader = MarketplaceJSONReader(file: "manifest.json")
        let manifestData = try #require(package.files["manifest.json"])
        let manifest = try #require(MarketplaceManifestParser.parseListing(manifestData, reader: &reader))
        #expect(manifest.remixOf?.id == Self.cardID)
        #expect(manifest.prompt == nil)
    }

    @Test func validatorReportsMissingCreditsAndSignals() throws {
        let fixture = try fixture()
        var submission = try componentSubmission(fixture)
        submission.credits = []
        submission.requiredSignals = []
        submission.optionalSignals = []
        let package = try MarketplaceSubmissionBuilder.prepare(submission, library: fixture.library, activitiesData: fixture.activities)
        let codes = Set(package.diagnostics.map(\.code))
        #expect(codes.contains("credit-missing"))
        #expect(codes.contains("signal-undeclared"))
        #expect(!package.isValid)
        #expect(throws: MarketplaceSubmissionError.self) {
            try MarketplaceSubmissionBuilder.export(package, submission: submission, to: fixture.root)
        }
    }

    @Test func reusingAnInstalledReleaseKeyIsRejected() throws {
        let fixture = try fixture()
        var submission = try componentSubmission(fixture)
        submission.creator = MarketplaceCreator(id: "example", name: "Example Studio")
        submission.slug = "elapsed-card"
        let package = try MarketplaceSubmissionBuilder.prepare(submission, library: fixture.library, activitiesData: fixture.activities)
        #expect(package.diagnostics.map(\.code) == ["release-duplicate"])
    }

    @Test func templateSubmissionDerivesDependenciesAndValidates() throws {
        let fixture = try fixture()
        let template = try fixture.library.template(id: Self.templateID, version: "1.0.0")
        var submission = MarketplaceSubmissionBuilder.draft(template: template, creator: Self.creator, appVersion: nil)
        #expect(submission.slug == "open-water")
        #expect(submission.minAppVersion == "1.0.0")
        submission.description = "A remixed open-water layout."
        submission.activities = ["open-water-swimming"]
        submission.thumbnail = fixture.thumbnail

        let analysis = MarketplaceSubmissionBuilder.analyze(submission, library: fixture.library, activitiesData: fixture.activities)
        #expect(analysis.diagnostics == [])
        let sources = Dictionary(uniqueKeysWithValues: analysis.dependencies.map { ($0.id, $0.source) })
        #expect(sources == ["studio.numeric": .bundled, Self.cardID: .marketplace, "community.friend.distance-dot": .embedded])
        #expect(analysis.creditSlots.isEmpty)
        #expect(analysis.boundSignals.contains("activity.elapsed"))
        submission.requiredSignals = ["activity.elapsed"]
        submission.optionalSignals = analysis.boundSignals.filter { $0 != "activity.elapsed" }

        let package = try MarketplaceSubmissionBuilder.prepare(submission, library: fixture.library, activitiesData: fixture.activities)
        #expect(package.diagnostics == [])
        #expect(Set(package.files.keys) == ["manifest.json", "LICENSE", "thumbnail.png", "layout.rotemplate"])
        let layout = try JSONDecoder().decode(OverlayTemplate.self, from: try #require(package.files["layout.rotemplate"]))
        #expect(layout.elements.allSatisfy { $0.componentReference?.draft == nil })
    }

    @Test func promptIsPublishedOnlyWhenTheAuthorOptsIn() throws {
        let fixture = try fixture()
        var submission = try componentSubmission(fixture)
        let without = try MarketplaceSubmissionBuilder.payload(submission)
        #expect(without["prompt.md"] == nil)

        submission.prompt = .init(text: "A compact elapsed card.", notes: "Raised contrast.", license: "CC-BY-4.0", tool: "Claude")
        let package = try MarketplaceSubmissionBuilder.prepare(submission, library: fixture.library, activitiesData: fixture.activities)
        #expect(package.diagnostics == [])
        let prompt = String(decoding: try #require(package.files["prompt.md"]), as: UTF8.self)
        #expect(prompt.contains("A compact elapsed card."))
        #expect(prompt.contains("## Iteration notes"))
        var reader = MarketplaceJSONReader(file: "manifest.json")
        let manifestData = try #require(package.files["manifest.json"])
        let manifest = try #require(MarketplaceManifestParser.parseListing(manifestData, reader: &reader))
        #expect(manifest.prompt == MarketplacePrompt(license: "CC-BY-4.0", tool: "Claude"))
    }

    @Test func privacyReviewFlagsPathsContactsKeysCoordinatesAndImageMetadata() throws {
        let fixture = try fixture()
        var submission = try componentSubmission(fixture)
        let homePath = "/" + "Users" + "/alex/Movies/race.mov"
        submission.description = "Made from \(homePath) near 43.65321, -79.38321. Ask alex@example.com."
        submission.prompt = .init(text: "Use api_key=abcd1234efgh5678ijkl for weather.")
        submission.thumbnail = Self.pngWithTextChunk(fixture.thumbnail)

        let findings = MarketplaceSubmissionBuilder.review(submission, files: try MarketplaceSubmissionBuilder.payload(submission))
        let kinds = Set(findings.map(\.kind))
        #expect(kinds == [.localPath, .email, .coordinates, .secret, .imageMetadata])
        #expect(findings.contains { $0.location == "prompt.md" && $0.kind == .secret })
        #expect(findings.contains { $0.location == "thumbnail.png" && $0.excerpt == "PNG tEXt chunk" })

        let clean = try componentSubmission(fixture)
        #expect(MarketplaceSubmissionBuilder.review(clean, files: try MarketplaceSubmissionBuilder.payload(clean)) == [])
        #expect(MarketplaceSubmissionBuilder.imageMetadata(Data([0xFF, 0xD8, 0xFF, 0xE1, 0x00, 0x10] + Array("Exif\0\0".utf8) + Array(repeating: 0, count: 8))) == ["JPEG EXIF data"])
    }

    @Test func exportWritesTheReleaseTreeAndASummary() throws {
        let fixture = try fixture()
        let submission = try componentSubmission(fixture)
        let package = try MarketplaceSubmissionBuilder.prepare(submission, library: fixture.library, activitiesData: fixture.activities)
        let output = fixture.root.appendingPathComponent("Exports")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

        let first = try MarketplaceSubmissionBuilder.export(package, submission: submission, to: output)
        let second = try MarketplaceSubmissionBuilder.export(package, submission: submission, to: output)
        #expect(first.lastPathComponent == "community.tester.my-card-1.0.0")
        #expect(second.lastPathComponent == "community.tester.my-card-1.0.0 2")

        let release = first.appendingPathComponent(package.directory)
        var diagnostics: [MarketplaceDiagnostic] = []
        let written = MarketplaceArtifactHasher.readRelease(at: release, displayPath: package.directory, diagnostics: &diagnostics)
        #expect(diagnostics.isEmpty)
        #expect(written == package.files)
        let summary = try String(contentsOf: first.appendingPathComponent("SUBMISSION.md"), encoding: .utf8)
        #expect(summary.contains("Remix of: `\(Self.cardID)@1.0.0`"))
        #expect(summary.contains("`assets/badge.png`"))
    }

    /// Inserts a `tEXt` chunk after IHDR.
    static func pngWithTextChunk(_ png: Data) -> Data {
        var bytes = [UInt8](png)
        let ihdrEnd = 8 + 12 + 13
        let payload = Array("Comment\0private".utf8)
        var chunk = withUnsafeBytes(of: UInt32(payload.count).bigEndian, Array.init)
        chunk += Array("tEXt".utf8) + payload + [0, 0, 0, 0]
        bytes.insert(contentsOf: chunk, at: ihdrEnd)
        return Data(bytes)
    }
}
