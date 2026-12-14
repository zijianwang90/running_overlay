import Foundation
import Testing
@testable import RunningOverlay

/// Marketplace M1: the offline `ros.marketplace/1` catalog contract. Every
/// test works on a temporary copy of the synthetic reference catalog in
/// `docs/marketplace/reference-catalog/`; nothing touches the network.
struct MarketplaceCatalogTests {
    static let repositoryRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
    static let reference = repositoryRoot.appendingPathComponent("docs/marketplace/reference-catalog")
    static let cardPath = "components/example/elapsed-card/1.0.0"
    static let templatePath = "templates/example/open-water/1.0.0"
    static let cardKey = "community.example.elapsed-card@1.0.0"

    // MARK: Helpers

    private func copyReference() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("marketplace-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let root = directory.appendingPathComponent("catalog-root")
        try FileManager.default.copyItem(at: Self.reference, to: root)
        return root
    }

    private func editJSON(_ url: URL, _ edit: (inout [String: Any]) -> Void) throws {
        var object = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        edit(&object)
        let data = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try data.write(to: url)
    }

    private func manifest(_ root: URL, _ release: String) -> URL {
        root.appendingPathComponent(release).appendingPathComponent("manifest.json")
    }

    /// Recomputes a release's artifact block, as `marketplace-catalog.sh seal`
    /// does, so a test isolates the problem it introduces.
    private func reseal(_ root: URL, _ release: String) throws {
        var ignored: [MarketplaceDiagnostic] = []
        let files = MarketplaceArtifactHasher.readRelease(
            at: root.appendingPathComponent(release), displayPath: release, diagnostics: &ignored
        )
        let artifact = MarketplaceArtifactHasher.artifact(for: files)
        try editJSON(manifest(root, release)) { object in
            object["artifact"] = [
                "files": artifact.files.map { ["path": $0.path, "size": $0.size, "sha256": $0.sha256] },
                "sha256": artifact.sha256
            ]
        }
    }

    private func cardArtifactSHA(_ root: URL) throws -> String {
        var ignored: [MarketplaceDiagnostic] = []
        let files = MarketplaceArtifactHasher.readRelease(
            at: root.appendingPathComponent(Self.cardPath), displayPath: "", diagnostics: &ignored
        )
        return MarketplaceArtifactHasher.artifact(for: files).sha256
    }

    /// After a card release changes, the template's pinned hash follows it.
    private func repinCard(_ root: URL) throws {
        let hash = try cardArtifactSHA(root)
        try editJSON(manifest(root, Self.templatePath)) { object in
            object["dependencies"] = (object["dependencies"] as? [[String: Any]] ?? []).map { dependency in
                var dependency = dependency
                if dependency["source"] as? String == "marketplace" { dependency["sha256"] = hash }
                return dependency
            }
        }
    }

    private func build(_ root: URL, previous: Data? = nil) -> MarketplaceCatalogBuilder.Result {
        MarketplaceCatalogBuilder.build(root: root, previousIndex: previous)
    }

    private func codes(_ result: MarketplaceCatalogBuilder.Result) -> Set<String> {
        Set(result.diagnostics.map(\.code))
    }

    private func diagnostic(
        _ result: MarketplaceCatalogBuilder.Result,
        code: String
    ) -> MarketplaceDiagnostic? {
        result.diagnostics.first { $0.code == code }
    }

    // MARK: Reference catalog and determinism

    @Test func referenceCatalogMatchesItsCommittedIndex() throws {
        let result = build(Self.reference)
        #expect(result.diagnostics.isEmpty, "\(result.diagnostics)")
        let committed = try Data(contentsOf: Self.reference.appendingPathComponent(MarketplaceCatalogBuilder.indexPath))
        #expect(result.indexData == committed)
    }

    @Test func buildIsByteIdenticalAcrossDirectoryOrderAndLocation() throws {
        let first = try copyReference()
        let second = FileManager.default.temporaryDirectory
            .appendingPathComponent("marketplace-reversed-\(UUID().uuidString)")
        // Recreate every directory and file in reverse order.
        let enumerator = try #require(FileManager.default.enumerator(at: Self.reference, includingPropertiesForKeys: [.isDirectoryKey]))
        let items = (enumerator.allObjects as? [URL] ?? []).reversed()
        let prefix = Self.reference.standardizedFileURL.path
        for item in items {
            let relative = String(item.standardizedFileURL.path.dropFirst(prefix.count + 1))
            let target = second.appendingPathComponent(relative)
            if (try item.resourceValues(forKeys: [.isDirectoryKey])).isDirectory == true {
                try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
            } else {
                try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data(contentsOf: item).write(to: target)
            }
        }
        let one = try #require(build(first).indexData)
        let two = try #require(build(second).indexData)
        #expect(one == two)
        let text = try #require(String(data: one, encoding: .utf8))
        #expect(!text.contains(first.path))
        #expect(!text.contains(second.path))
        #expect(!text.contains("/Users/"))
    }

    @Test func artifactHashIgnoresOrderAndCoversEveryByte() {
        let files = ["b.png": Data([1, 2]), "a.json": Data([3]), "manifest.json": Data([9])]
        let artifact = MarketplaceArtifactHasher.artifact(for: files)
        #expect(artifact.files.map(\.path) == ["a.json", "b.png"])
        let reordered = MarketplaceArtifactHasher.aggregate(artifact.files.reversed())
        #expect(reordered == artifact.sha256)
        let lines = "a.json\t1\t\(MarketplaceArtifactHasher.sha256(Data([3])))\nb.png\t2\t\(MarketplaceArtifactHasher.sha256(Data([1, 2])))\n"
        #expect(artifact.sha256 == MarketplaceArtifactHasher.sha256(Data(lines.utf8)))
        let changed = MarketplaceArtifactHasher.artifact(for: ["b.png": Data([1, 3]), "a.json": Data([3])])
        #expect(changed.sha256 != artifact.sha256)
    }

    @Test func referenceCoversAssetsPromptsAndAllDependencySources() throws {
        let index = try #require(build(Self.reference).index)
        let card = try #require(index.listings.first { $0.id == "community.example.elapsed-card" })
        let template = try #require(index.listings.first { $0.id == "community.example.open-water" })
        #expect(card.artifact.files.contains { $0.path == "assets/badge.png" })
        #expect(card.prompt?.path == "\(Self.cardPath)/prompt.md")
        #expect(template.prompt == nil)
        #expect(Set(template.dependencies?.map(\.source) ?? []) == [.bundled, .marketplace, .embedded])
        #expect(template.template?.aspectRatio == "16:9")
        #expect(index.listings.map(\.type) == [.component, .template])
    }

    @Test func inventoryMatchesTemplateInstancesAndReconstructsLosslessly() throws {
        let data = try Data(contentsOf: Self.reference.appendingPathComponent(Self.templatePath).appendingPathComponent("layout.rotemplate"))
        let template = try JSONDecoder().decode(OverlayTemplate.self, from: data)
        var diagnostics: [MarketplaceDiagnostic] = []
        let catalog = MarketplaceCatalogBuilder.scan(root: Self.reference).catalogComponents
        let inventory = MarketplaceCatalogBuilder.inventory(of: template, catalog: catalog, file: "layout", diagnostics: &diagnostics)
        #expect(diagnostics.isEmpty)
        #expect(inventory.instances[Self.cardKey] == [0, 1])
        let covered = inventory.instances.values.flatMap { $0 }.sorted()
        let componentIndices = template.elements.indices.filter { template.elements[$0].componentReference != nil }
        #expect(covered == componentIndices)

        for dependency in inventory.dependencies {
            for index in inventory.instances[dependency.key] ?? [] {
                let reference = try #require(template.elements[index].componentReference)
                #expect(reference.id == dependency.id && reference.version == dependency.version)
                switch dependency.source {
                case .bundled: #expect(reference.source == .bundled)
                case .marketplace: #expect(catalog[dependency.key]?.digest == reference.digest)
                case .embedded: #expect(dependency.digest == reference.digest)
                }
            }
        }
        // Repeated instances keep their own parameters and placement.
        #expect(template.elements[1].componentParameters["showHeartRate"] == .boolean(false))
        #expect(template.elements[0].positionY != template.elements[1].positionY)
        // The distributed layout is itself a complete local template.
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let roundTrip = try JSONDecoder().decode(OverlayTemplate.self, from: encoder.encode(template))
        #expect(roundTrip == template)
        #expect(template.layout.elements.compactMap(\.component).count == 4)
    }

    // MARK: Activities

    @Test func newActivityNeedsOnlyTaxonomyData() throws {
        let root = try copyReference()
        try editJSON(root.appendingPathComponent(MarketplaceCatalogBuilder.taxonomyPath)) { object in
            var activities = object["activities"] as? [[String: Any]] ?? []
            activities.append(["id": "rowing", "name": "Rowing", "groups": ["water"]])
            object["activities"] = activities
        }
        try editJSON(manifest(root, Self.cardPath)) { object in
            object["activities"] = (object["activities"] as? [String] ?? []) + ["rowing"]
        }
        let result = build(root)
        #expect(result.diagnostics.isEmpty, "\(result.diagnostics)")
        let card = try #require(result.index?.listings.first { $0.id == "community.example.elapsed-card" })
        #expect(card.activities.contains("rowing"))
        #expect(card.activities.contains("open-water-swimming"))
        let swims = result.index?.listings.filter { $0.activities.contains("open-water-swimming") }
        #expect(swims?.count == 2)
    }

    @Test func activityTyposAreCaughtWithASuggestion() throws {
        let root = try copyReference()
        try editJSON(manifest(root, Self.templatePath)) { object in
            object["activities"] = ["open-water-swiming", "triathlon"]
        }
        let found = try #require(diagnostic(build(root), code: "activity-unknown"))
        #expect(found.file == "\(Self.templatePath)/manifest.json")
        #expect(found.field == "$.activities[0]")
        #expect(found.message.contains("did you mean 'open-water-swimming'"))
    }

    @Test func clientFallsBackToAReadableNameForUnknownActivities() throws {
        var reader = MarketplaceJSONReader(file: "activities.json")
        let data = try Data(contentsOf: Self.reference.appendingPathComponent(MarketplaceCatalogBuilder.taxonomyPath))
        let taxonomy = try #require(MarketplaceManifestParser.parseTaxonomy(data, reader: &reader))
        #expect(reader.diagnostics.isEmpty)
        #expect(taxonomy.displayName(for: "open-water-swimming") == "Open-water swimming")
        #expect(taxonomy.displayName(for: "ice-yachting") == "Ice Yachting")
        #expect(taxonomy.resolve("swim")?.id == "open-water-swimming")
        #expect(taxonomy.resolve("OWS")?.id == "open-water-swimming")
    }

    // MARK: Rejections

    @Test func malformedAndUnsupportedManifestsAreRejected() throws {
        let root = try copyReference()
        try Data("{ not json".utf8).write(to: manifest(root, Self.cardPath))
        try editJSON(manifest(root, Self.templatePath)) { object in
            object["schema"] = "ros.marketplace/2"
        }
        let result = build(root)
        #expect(diagnostic(result, code: "json-invalid")?.file == "\(Self.cardPath)/manifest.json")
        #expect(diagnostic(result, code: "schema-unsupported")?.field == "$.schema")
        #expect(result.indexData == nil)
    }

    @Test func unknownAndMissingFieldsAreLocated() throws {
        let root = try copyReference()
        try editJSON(manifest(root, Self.cardPath)) { object in
            object["licence"] = "MIT"
            object.removeValue(forKey: "license")
            object.removeValue(forKey: "description")
        }
        let result = build(root)
        #expect(diagnostic(result, code: "field-unknown")?.field == "$.licence")
        #expect(diagnostic(result, code: "field-missing")?.field == "$.description")
        #expect(diagnostic(result, code: "license-missing")?.field == "$.license")
    }

    @Test func reservedAndMisplacedIDsAreRejected() throws {
        let root = try copyReference()
        try editJSON(manifest(root, Self.cardPath)) { object in
            object["id"] = "studio.elapsed-card"
        }
        try editJSON(manifest(root, Self.templatePath)) { object in
            object["version"] = "1.0.1"
        }
        let result = build(root)
        #expect(diagnostic(result, code: "id-reserved")?.field == "$.id")
        #expect(diagnostic(result, code: "id-path-mismatch")?.field == "$.version")
    }

    @Test func duplicateReleasesAreRejected() throws {
        let root = try copyReference()
        let duplicate = root.appendingPathComponent("templates/example/elapsed-card/1.0.0")
        try FileManager.default.createDirectory(at: duplicate.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: root.appendingPathComponent(Self.cardPath), to: duplicate)
        let result = build(root)
        #expect(codes(result).contains("release-duplicate"))
        #expect(diagnostic(result, code: "release-duplicate")?.file == "templates/example/elapsed-card/1.0.0/manifest.json")
    }

    @Test func unsafePathsAndLinksAreRejected() throws {
        let root = try copyReference()
        try editJSON(manifest(root, Self.cardPath)) { object in
            var artifact = object["artifact"] as? [String: Any] ?? [:]
            var files = artifact["files"] as? [[String: Any]] ?? []
            files[0]["path"] = "../LICENSE"
            artifact["files"] = files
            object["artifact"] = artifact
        }
        let release = root.appendingPathComponent(Self.templatePath)
        try FileManager.default.createSymbolicLink(
            at: release.appendingPathComponent("preview.png"),
            withDestinationURL: release.appendingPathComponent("thumbnail.png")
        )
        try Data().write(to: release.appendingPathComponent(".DS_Store"))
        let result = build(root)
        let unsafe = result.diagnostics.filter { $0.code == "file-unsafe" }
        #expect(unsafe.contains { $0.field == "$.artifact.files[0].path" })
        #expect(unsafe.contains { $0.file == "\(Self.templatePath)/preview.png" })
        #expect(unsafe.contains { $0.file == "\(Self.templatePath)/.DS_Store" })
    }

    @Test func missingResourcesAndLicensesAreRejected() throws {
        let root = try copyReference()
        try FileManager.default.removeItem(at: root.appendingPathComponent(Self.cardPath).appendingPathComponent("thumbnail.png"))
        try FileManager.default.removeItem(at: root.appendingPathComponent(Self.templatePath).appendingPathComponent("LICENSE"))
        try reseal(root, Self.cardPath)
        try reseal(root, Self.templatePath)
        try repinCard(root)
        let result = build(root)
        #expect(result.diagnostics.contains { $0.code == "file-missing" && $0.file == "\(Self.cardPath)/thumbnail.png" })
        #expect(result.diagnostics.contains { $0.code == "license-missing" && $0.file == "\(Self.templatePath)/LICENSE" })
    }

    @Test func mismatchedSizesAndHashesAreRejected() throws {
        let root = try copyReference()
        let license = root.appendingPathComponent(Self.cardPath).appendingPathComponent("LICENSE")
        try (Data(contentsOf: license) + Data("extra\n".utf8)).write(to: license)
        let result = build(root)
        let mismatches = result.diagnostics.filter { $0.code == "artifact-mismatch" }
        #expect(mismatches.contains { $0.field == "$.artifact.files[0].size" })
        #expect(mismatches.contains { $0.field == "$.artifact.files[0].sha256" })
        #expect(mismatches.contains { $0.field == "$.artifact.sha256" })
    }

    @Test func promptsArePublicOnlyWhenDeclared() throws {
        let root = try copyReference()
        try editJSON(manifest(root, Self.cardPath)) { object in
            object.removeValue(forKey: "prompt")
        }
        #expect(diagnostic(build(root), code: "prompt-undeclared")?.file == "\(Self.cardPath)/prompt.md")
    }

    @Test func everyAssetNeedsACredit() throws {
        let root = try copyReference()
        try editJSON(manifest(root, Self.cardPath)) { object in
            object["credits"] = []
        }
        try editJSON(manifest(root, Self.templatePath)) { object in
            object["credits"] = [["asset": "assets/missing.png", "component": "community.friend.distance-dot", "author": "A", "license": "MIT"]]
        }
        let result = build(root)
        #expect(diagnostic(result, code: "credit-missing")?.message.contains("assets/badge.png") == true)
        #expect(diagnostic(result, code: "credit-unknown")?.file == "\(Self.templatePath)/manifest.json")
    }

    @Test func dataRequirementsCoverBoundSignals() throws {
        let root = try copyReference()
        try editJSON(manifest(root, Self.templatePath)) { object in
            object["dataRequirements"] = ["required": ["activity.elapsed"], "optional": ["activity.windAngle", "clock.realTime"]]
        }
        let result = build(root)
        let undeclared = result.diagnostics.filter { $0.code == "signal-undeclared" }.map(\.message)
        #expect(undeclared.contains { $0.contains("zone.heartRate") })
        #expect(undeclared.contains { $0.contains("activity.distance") })
        let unknown = result.diagnostics.filter { $0.code == "signal-unknown" }.map(\.field)
        #expect(unknown == ["$.dataRequirements.optional[0]", "$.dataRequirements.optional[1]"])
    }

    // MARK: Immutable releases

    @Test func changedReleaseUnderTheSameVersionIsRejected() throws {
        let root = try copyReference()
        let previous = try Data(contentsOf: Self.reference.appendingPathComponent(MarketplaceCatalogBuilder.indexPath))
        let thumbnail = root.appendingPathComponent(Self.cardPath).appendingPathComponent("thumbnail.png")
        var bytes = try Data(contentsOf: thumbnail)
        bytes[bytes.count - 13] ^= 0x01
        try bytes.write(to: thumbnail)
        try reseal(root, Self.cardPath)
        try repinCard(root)
        #expect(build(root).diagnostics.isEmpty)
        let result = build(root, previous: previous)
        let changed = try #require(diagnostic(result, code: "release-changed"))
        #expect(changed.file == "\(Self.cardPath)/manifest.json")
        #expect(changed.field == "$.artifact.sha256")
    }

    @Test func newVersionMayBeReleasedBesideItsPredecessor() throws {
        let root = try copyReference()
        let previous = try Data(contentsOf: Self.reference.appendingPathComponent(MarketplaceCatalogBuilder.indexPath))
        let next = "components/example/elapsed-card/1.1.0"
        try FileManager.default.copyItem(at: root.appendingPathComponent(Self.cardPath), to: root.appendingPathComponent(next))
        try editJSON(root.appendingPathComponent(next).appendingPathComponent("component.json")) { $0["version"] = "1.1.0" }
        try editJSON(manifest(root, next)) { $0["version"] = "1.1.0" }
        try reseal(root, next)
        let result = build(root, previous: previous)
        #expect(result.diagnostics.isEmpty, "\(result.diagnostics)")
        #expect(result.changes.added == ["community.example.elapsed-card@1.1.0"])
        #expect(result.changes.unchanged.count == 2)
        #expect(result.index?.listings.map(\.version) == ["1.0.0", "1.1.0", "1.0.0"])
    }

    // MARK: Template dependencies

    @Test func missingExtraAndConflictingDependenciesAreRejected() throws {
        let root = try copyReference()
        try editJSON(manifest(root, Self.templatePath)) { object in
            var dependencies = object["dependencies"] as? [[String: Any]] ?? []
            dependencies.removeAll { $0["id"] as? String == "studio.numeric" }
            dependencies.append(["source": "bundled", "id": "studio.decor-text", "version": "1.0.0"])
            for index in dependencies.indices where dependencies[index]["source"] as? String == "marketplace" {
                dependencies[index]["sha256"] = "sha256:" + String(repeating: "0", count: 64)
            }
            object["dependencies"] = dependencies
        }
        let result = build(root)
        #expect(diagnostic(result, code: "dependency-missing")?.message.contains("studio.numeric@1.0.0") == true)
        #expect(diagnostic(result, code: "dependency-extra")?.message.contains("studio.decor-text@1.0.0") == true)
        #expect(diagnostic(result, code: "dependency-conflict")?.message.contains(Self.cardKey) == true)
    }

    @Test func publishedComponentsCannotBeDeclaredAsEmbedded() throws {
        let root = try copyReference()
        try editJSON(manifest(root, Self.templatePath)) { object in
            object["dependencies"] = (object["dependencies"] as? [[String: Any]] ?? []).map { dependency in
                guard dependency["source"] as? String == "marketplace" else { return dependency }
                return ["source": "embedded", "id": dependency["id"] ?? "", "version": "1.0.0",
                        "digest": "sha256:" + String(repeating: "1", count: 64), "license": "MIT"]
            }
        }
        #expect(codes(build(root)).contains("dependency-conflict"))
    }

    @Test func layoutThatDisagreesWithTheCatalogIsRejected() throws {
        let root = try copyReference()
        let layout = root.appendingPathComponent(Self.templatePath).appendingPathComponent("layout.rotemplate")
        try editJSON(layout) { object in
            var elements = object["elements"] as? [[String: Any]] ?? []
            // Element 0: the card's image bytes differ from the release.
            var first = elements[0]["component"] as? [String: Any] ?? [:]
            first["assets"] = ["assets/badge.png": Data([0x89, 0x50, 0x4E, 0x47]).base64EncodedString()]
            elements[0]["component"] = first
            // Element 2: a bundled digest this host never shipped.
            var bundled = elements[2]["component"] as? [String: Any] ?? [:]
            bundled["digest"] = "sha256:" + String(repeating: "2", count: 64)
            elements[2]["component"] = bundled
            // Element 3: the recorded digest no longer matches the definition.
            var embedded = elements[3]["component"] as? [String: Any] ?? [:]
            embedded["digest"] = "sha256:" + String(repeating: "3", count: 64)
            elements[3]["component"] = embedded
            object["elements"] = elements
        }
        try reseal(root, Self.templatePath)
        let result = build(root)
        #expect(result.diagnostics.contains { $0.code == "dependency-conflict" && $0.field == "$.elements[0].component" })
        #expect(result.diagnostics.contains { $0.code == "dependency-unresolved" && $0.field == "$.elements[2].component" })
        #expect(result.diagnostics.contains { $0.code == "component-identity-mismatch" && $0.field == "$.elements[3].component" })
    }

    @Test func sameComponentVersionWithDifferentDefinitionsIsAmbiguous() throws {
        let root = try copyReference()
        let layout = root.appendingPathComponent(Self.templatePath).appendingPathComponent("layout.rotemplate")
        try editJSON(layout) { object in
            var elements = object["elements"] as? [[String: Any]] ?? []
            var component = elements[3]["component"] as? [String: Any] ?? [:]
            var definition = component["definition"] as? [String: Any] ?? [:]
            definition["author"] = "Someone Else"
            component["definition"] = definition
            if let data = try? JSONSerialization.data(withJSONObject: definition),
               let rebuilt = try? OverlayComponentReference(definitionData: data, source: .project) {
                component["digest"] = rebuilt.digest
            }
            var copy = elements[3]
            copy["component"] = component
            elements.append(copy)
            object["elements"] = elements
        }
        try reseal(root, Self.templatePath)
        let found = try #require(diagnostic(build(root), code: "dependency-ambiguous"))
        #expect(found.field == "$.elements[4].component")
    }

    // MARK: Contract files and CLI

    @Test func listingSchemaMatchesTheParser() throws {
        let schemas = Self.repositoryRoot.appendingPathComponent("docs/marketplace/schema")
        let listing = try #require(try JSONSerialization.jsonObject(
            with: Data(contentsOf: schemas.appendingPathComponent("ros-marketplace-1.listing.schema.json"))
        ) as? [String: Any])
        let properties = try #require(listing["properties"] as? [String: Any])
        #expect(Set(properties.keys) == MarketplaceManifestParser.listingKeys)
        let required = Set(listing["required"] as? [String] ?? [])
        #expect(required == MarketplaceManifestParser.requiredListingKeys)
        for name in ["activities", "featured", "index"] {
            let url = schemas.appendingPathComponent("ros-marketplace-1.\(name).schema.json")
            #expect((try? JSONSerialization.jsonObject(with: Data(contentsOf: url))) is [String: Any], "\(name)")
        }
    }

    @Test func cliParsesMarketplaceCommands() throws {
        let validate = try MarketplaceCLICommand.parse(arguments: ["app", "--marketplace-validate", "/tmp/c", "--marketplace-previous", "/tmp/p.json"])
        #expect(validate == .validate(root: URL(fileURLWithPath: "/tmp/c"), previous: URL(fileURLWithPath: "/tmp/p.json")))
        #expect(throws: (any Error).self) {
            try MarketplaceCLICommand.parse(arguments: ["app", "--marketplace-build", "/tmp/c"])
        }
        #expect(try MarketplaceCLICommand.parse(arguments: ["app", "--component-validate", "x"]) == nil)
    }
}
