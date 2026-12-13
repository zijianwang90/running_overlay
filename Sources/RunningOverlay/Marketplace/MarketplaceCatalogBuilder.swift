import Foundation

/// Validates a local `ros.marketplace/1` content directory and generates its
/// deterministic index. Works offline: bundled dependencies resolve against
/// this host build, and community dependencies resolve against the catalog
/// being built. See `docs/marketplace/protocol.md`.
enum MarketplaceCatalogBuilder {
    static let taxonomyPath = "catalog/activities.json"
    static let featuredPath = "catalog/featured.json"
    static let indexPath = "catalog/index.json"

    static let maximumImageBytes = 2 * 1024 * 1024
    static let maximumTextBytes = 64 * 1024
    static let maximumImageDimension = 4096
    static let maximumReleaseBytes = 48 * 1024 * 1024

    struct Changes: Equatable, Sendable {
        var added: [String] = []
        var unchanged: [String] = []
        var removed: [String] = []
    }

    struct Result: Sendable {
        var diagnostics: [MarketplaceDiagnostic]
        var index: MarketplaceIndex?
        var indexData: Data?
        var changes: Changes
    }

    /// A component release that template dependencies can resolve against.
    struct CatalogComponent: Equatable, Sendable {
        var digest: String
        var assetHashes: [String: String]
        var artifactSHA256: String
    }

    struct TemplateInventory {
        var dependencies: [MarketplaceDependency] = []
        /// Element indices per dependency key (`id@version`).
        var instances: [String: [Int]] = [:]
        var definitions: [String: OverlayComponentDefinition] = [:]
        var assets: [String: Set<String>] = [:]
    }

    struct LoadedListing {
        var manifest: MarketplaceListingManifest
        var directory: String
        var files: [String: Data]
        var artifact: MarketplaceArtifact
        var component: OverlayComponentPackage?
        var template: OverlayTemplate?
        var inventory: TemplateInventory?

        var key: String { "\(manifest.id)@\(manifest.version)" }
        var manifestFile: String { "\(directory)/manifest.json" }
    }

    struct Scan {
        var listings: [LoadedListing] = []
        var taxonomy: MarketplaceActivityTaxonomy?
        var featured: [MarketplaceCollection]?
        var diagnostics: [MarketplaceDiagnostic] = []

        var catalogComponents: [String: CatalogComponent] {
            var result: [String: CatalogComponent] = [:]
            for listing in listings where listing.manifest.kind == .component {
                guard let package = listing.component else { continue }
                result[listing.key] = CatalogComponent(
                    digest: package.digest,
                    assetHashes: package.assetData.mapValues(MarketplaceArtifactHasher.sha256),
                    artifactSHA256: listing.artifact.sha256
                )
            }
            return result
        }
    }

    // MARK: - Build

    static func build(root: URL, previousIndex: Data? = nil) -> Result {
        var scan = scan(root: root)
        validateCatalog(&scan)
        let changes = compare(scan: scan, previousIndex: previousIndex, diagnostics: &scan.diagnostics)
        guard scan.diagnostics.isEmpty, let taxonomyData = read(root, taxonomyPath) else {
            return Result(diagnostics: scan.diagnostics, index: nil, indexData: nil, changes: changes)
        }
        let index = makeIndex(scan: scan, taxonomyData: taxonomyData, featuredData: read(root, featuredPath))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard var data = try? encoder.encode(index) else {
            return Result(
                diagnostics: [MarketplaceDiagnostic(file: indexPath, field: "", code: "json-invalid", message: "cannot encode index")],
                index: nil, indexData: nil, changes: changes
            )
        }
        data.append(0x0A)
        return Result(diagnostics: [], index: index, indexData: data, changes: changes)
    }

    // MARK: - Scan

    static func scan(root: URL) -> Scan {
        var scan = Scan()
        if let data = read(root, taxonomyPath) {
            var reader = MarketplaceJSONReader(file: taxonomyPath)
            scan.taxonomy = MarketplaceManifestParser.parseTaxonomy(data, reader: &reader)
            scan.diagnostics += reader.diagnostics
        } else {
            scan.diagnostics.append(MarketplaceDiagnostic(file: taxonomyPath, field: "", code: "file-missing", message: "the activity taxonomy is required"))
        }
        if let data = read(root, featuredPath) {
            var reader = MarketplaceJSONReader(file: featuredPath)
            scan.featured = MarketplaceManifestParser.parseFeatured(data, reader: &reader)
            scan.diagnostics += reader.diagnostics
        }

        for kind in [MarketplaceListingManifest.Kind.component, .template] {
            let base = "\(kind.rawValue)s"
            for creator in subdirectories(root, base, &scan.diagnostics) {
                for slug in subdirectories(root, "\(base)/\(creator)", &scan.diagnostics) {
                    for version in subdirectories(root, "\(base)/\(creator)/\(slug)", &scan.diagnostics) {
                        let directory = "\(base)/\(creator)/\(slug)/\(version)"
                        if let listing = loadRelease(
                            root: root, directory: directory, kind: kind,
                            creator: creator, slug: slug, version: version,
                            diagnostics: &scan.diagnostics
                        ) {
                            scan.listings.append(listing)
                        }
                    }
                }
            }
        }
        return scan
    }

    private static func read(_ root: URL, _ path: String) -> Data? {
        try? Data(contentsOf: root.appendingPathComponent(path))
    }

    private static func subdirectories(_ root: URL, _ path: String, _ diagnostics: inout [MarketplaceDiagnostic]) -> [String] {
        let url = root.appendingPathComponent(path)
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: url.path) else { return [] }
        var result: [String] = []
        for name in names.sorted() {
            let values = try? url.appendingPathComponent(name).resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values?.isDirectory == true, values?.isSymbolicLink != true,
                  MarketplaceContract.matches(name, MarketplaceArtifactHasher.segmentPattern) else {
                diagnostics.append(MarketplaceDiagnostic(
                    file: "\(path)/\(name)", field: "", code: "file-unexpected",
                    message: "expected only release directories here"
                ))
                continue
            }
            result.append(name)
        }
        return result
    }

    private static func loadRelease(
        root: URL,
        directory: String,
        kind: MarketplaceListingManifest.Kind,
        creator: String,
        slug: String,
        version: String,
        diagnostics: inout [MarketplaceDiagnostic]
    ) -> LoadedListing? {
        let files = MarketplaceArtifactHasher.readRelease(
            at: root.appendingPathComponent(directory),
            displayPath: directory,
            diagnostics: &diagnostics
        )
        let manifestFile = "\(directory)/manifest.json"
        guard let manifestData = files[MarketplaceArtifactHasher.manifestName] else {
            diagnostics.append(MarketplaceDiagnostic(file: manifestFile, field: "", code: "file-missing", message: "every release needs manifest.json"))
            return nil
        }
        var reader = MarketplaceJSONReader(file: manifestFile)
        let parsed = MarketplaceManifestParser.parseListing(manifestData, reader: &reader)
        diagnostics += reader.diagnostics
        guard let manifest = parsed else { return nil }

        func report(_ field: String, _ code: String, _ message: String, file: String? = nil) {
            diagnostics.append(MarketplaceDiagnostic(file: file ?? manifestFile, field: field, code: code, message: message))
        }

        if manifest.kind != kind {
            report("$.type", "id-path-mismatch", "listings under \(kind.rawValue)s/ must have type '\(kind.rawValue)'")
        }
        if manifest.id != "community.\(creator).\(slug)" {
            report("$.id", "id-path-mismatch", "'\(manifest.id)' does not match its directory; expected 'community.\(creator).\(slug)'")
        }
        if manifest.creator.id != creator {
            report("$.creator.id", "id-path-mismatch", "creator '\(manifest.creator.id)' does not match directory '\(creator)'")
        }
        if manifest.version != version {
            report("$.version", "id-path-mismatch", "version '\(manifest.version)' does not match directory '\(version)'")
        }

        checkFileSet(files, kind: kind, manifest: manifest, directory: directory, diagnostics: &diagnostics)
        let artifact = MarketplaceArtifactHasher.artifact(for: files)
        checkArtifact(declared: manifest.artifact, computed: artifact, file: manifestFile, diagnostics: &diagnostics)
        if artifact.files.reduce(0, { $0 + $1.size }) > maximumReleaseBytes {
            report("$.artifact", "file-too-large", "a release must not exceed \(maximumReleaseBytes / 1024 / 1024) MiB")
        }

        var listing = LoadedListing(manifest: manifest, directory: directory, files: files, artifact: artifact)
        switch kind {
        case .component:
            listing.component = loadComponent(listing, diagnostics: &diagnostics)
        case .template:
            listing.template = loadTemplate(listing, diagnostics: &diagnostics)
        }
        return listing
    }

    private static func checkFileSet(
        _ files: [String: Data],
        kind: MarketplaceListingManifest.Kind,
        manifest: MarketplaceListingManifest,
        directory: String,
        diagnostics: inout [MarketplaceDiagnostic]
    ) {
        let payload = kind == .component ? "component.json" : "layout.rotemplate"
        let allowed: Set<String> = ["manifest.json", "LICENSE", "thumbnail.png", "preview.png", "prompt.md", payload]
        for path in files.keys.sorted() where !allowed.contains(path) {
            let isAsset = kind == .component
                && MarketplaceContract.matches(path, "^assets/[A-Za-z0-9._-]+\\.(png|jpg|jpeg)$")
            if !isAsset {
                diagnostics.append(MarketplaceDiagnostic(file: "\(directory)/\(path)", field: "", code: "file-unexpected", message: "files of this kind are not part of a \(kind.rawValue) release"))
            }
        }
        for required in [payload, "thumbnail.png"] where files[required] == nil {
            diagnostics.append(MarketplaceDiagnostic(file: "\(directory)/\(required)", field: "", code: "file-missing", message: "required file is missing"))
        }
        if let license = files["LICENSE"] {
            if !isText(license) {
                diagnostics.append(MarketplaceDiagnostic(file: "\(directory)/LICENSE", field: "", code: "license-missing", message: "LICENSE must be non-empty UTF-8 text up to 64 KiB"))
            }
        } else {
            diagnostics.append(MarketplaceDiagnostic(file: "\(directory)/LICENSE", field: "", code: "license-missing", message: "every release must include its LICENSE text"))
        }
        switch (files["prompt.md"], manifest.prompt) {
        case (let prompt?, _?):
            if !isText(prompt) {
                diagnostics.append(MarketplaceDiagnostic(file: "\(directory)/prompt.md", field: "", code: "file-invalid", message: "prompt.md must be non-empty UTF-8 text up to 64 KiB"))
            }
        case (_?, nil):
            diagnostics.append(MarketplaceDiagnostic(file: "\(directory)/prompt.md", field: "", code: "prompt-undeclared", message: "a prompt is public only when the manifest declares $.prompt; remove the file or declare it"))
        case (nil, _?):
            diagnostics.append(MarketplaceDiagnostic(file: "\(directory)/prompt.md", field: "", code: "file-missing", message: "$.prompt is declared but prompt.md is missing"))
        case (nil, nil):
            break
        }
        for image in ["thumbnail.png", "preview.png"] {
            guard let data = files[image] else { continue }
            if let problem = imageProblem(data, png: true) {
                diagnostics.append(MarketplaceDiagnostic(file: "\(directory)/\(image)", field: "", code: problem.code, message: problem.message))
            }
        }
    }

    private static func isText(_ data: Data) -> Bool {
        guard data.count <= maximumTextBytes, let text = String(data: data, encoding: .utf8) else { return false }
        return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static func imageProblem(_ data: Data, png: Bool) -> (code: String, message: String)? {
        if data.count > maximumImageBytes {
            return ("file-too-large", "images must not exceed \(maximumImageBytes / 1024 / 1024) MiB")
        }
        let bytes = [UInt8](data.prefix(24))
        guard png else {
            return bytes.starts(with: [0xFF, 0xD8, 0xFF]) ? nil : ("image-invalid", "not a JPEG image")
        }
        guard bytes.count == 24, bytes.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
              Array(bytes[12..<16]) == Array("IHDR".utf8) else {
            return ("image-invalid", "not a PNG image")
        }
        let width = bytes[16..<20].reduce(0) { $0 << 8 | Int($1) }
        let height = bytes[20..<24].reduce(0) { $0 << 8 | Int($1) }
        guard width > 0, height > 0, width <= maximumImageDimension, height <= maximumImageDimension else {
            return ("image-invalid", "PNG dimensions must be between 1 and \(maximumImageDimension) pixels")
        }
        return nil
    }

    private static func checkArtifact(
        declared: MarketplaceArtifact,
        computed: MarketplaceArtifact,
        file: String,
        diagnostics: inout [MarketplaceDiagnostic]
    ) {
        let actual = Dictionary(uniqueKeysWithValues: computed.files.map { ($0.path, $0) })
        var seen: Set<String> = []
        for (index, entry) in declared.files.enumerated() {
            let field = "$.artifact.files[\(index)]"
            guard MarketplaceArtifactHasher.isSafeRelativePath(entry.path), entry.path != MarketplaceArtifactHasher.manifestName else {
                diagnostics.append(MarketplaceDiagnostic(file: file, field: "\(field).path", code: "file-unsafe", message: "'\(entry.path)' is not a safe release-relative path"))
                continue
            }
            guard seen.insert(entry.path).inserted else {
                diagnostics.append(MarketplaceDiagnostic(file: file, field: "\(field).path", code: "field-invalid", message: "'\(entry.path)' is listed twice"))
                continue
            }
            guard let present = actual[entry.path] else {
                diagnostics.append(MarketplaceDiagnostic(file: file, field: "\(field).path", code: "file-missing", message: "'\(entry.path)' is listed but not present"))
                continue
            }
            if present.size != entry.size {
                diagnostics.append(MarketplaceDiagnostic(file: file, field: "\(field).size", code: "artifact-mismatch", message: "'\(entry.path)' is \(present.size) bytes, manifest says \(entry.size)"))
            }
            if present.sha256 != entry.sha256 {
                diagnostics.append(MarketplaceDiagnostic(file: file, field: "\(field).sha256", code: "artifact-mismatch", message: "'\(entry.path)' hashes to \(present.sha256)"))
            }
        }
        for path in actual.keys.sorted() where !seen.contains(path) {
            diagnostics.append(MarketplaceDiagnostic(file: file, field: "$.artifact.files", code: "artifact-mismatch", message: "'\(path)' is present but not listed"))
        }
        if declared.sha256 != computed.sha256 {
            diagnostics.append(MarketplaceDiagnostic(file: file, field: "$.artifact.sha256", code: "artifact-mismatch", message: "release hashes to \(computed.sha256)"))
        }
    }

    // MARK: - Components

    private static func loadComponent(_ listing: LoadedListing, diagnostics: inout [MarketplaceDiagnostic]) -> OverlayComponentPackage? {
        let file = "\(listing.directory)/component.json"
        guard let data = listing.files["component.json"] else { return nil }
        let assetData = listing.files.filter { $0.key.hasPrefix("assets/") }
        let package: OverlayComponentPackage
        do {
            package = try OverlayComponentLoader.load(data: data, assets: Set(assetData.keys), assetData: assetData)
        } catch let error as OverlayComponentValidationError {
            for diagnostic in error.diagnostics where diagnostic.severity == .error {
                diagnostics.append(MarketplaceDiagnostic(file: file, field: diagnostic.path, code: "component-invalid", message: diagnostic.message))
            }
            return nil
        } catch {
            diagnostics.append(MarketplaceDiagnostic(file: file, field: "$", code: "component-invalid", message: error.localizedDescription))
            return nil
        }
        let manifest = listing.manifest
        let manifestFile = listing.manifestFile
        let definition = package.definition
        if definition.id != manifest.id || definition.version != manifest.version {
            diagnostics.append(MarketplaceDiagnostic(file: file, field: "$.id", code: "component-identity-mismatch", message: "component.json is \(definition.id)@\(definition.version); manifest is \(manifest.id)@\(manifest.version)"))
        }
        if definition.license != manifest.license {
            diagnostics.append(MarketplaceDiagnostic(file: manifestFile, field: "$.license", code: "license-mismatch", message: "component.json declares '\(definition.license)'"))
        }
        for path in assetData.keys.sorted() {
            let png = path.hasSuffix(".png")
            if let problem = imageProblem(assetData[path] ?? Data(), png: png), problem.code == "image-invalid" {
                diagnostics.append(MarketplaceDiagnostic(file: "\(listing.directory)/\(path)", field: "", code: problem.code, message: problem.message))
            }
        }
        checkCredits(manifest.credits, required: [nil: Set(assetData.keys)], file: manifestFile, diagnostics: &diagnostics)
        checkSignals(manifest.dataRequirements, derived: staticSignals(of: [definition]), file: manifestFile, diagnostics: &diagnostics)
        return package
    }

    /// Every image asset needs exactly one credit; credits must name an asset
    /// that exists. `required` maps an embedded component ID (nil for the
    /// listing's own assets) to its asset paths.
    private static func checkCredits(
        _ credits: [MarketplaceCredit],
        required: [String?: Set<String>],
        file: String,
        diagnostics: inout [MarketplaceDiagnostic]
    ) {
        var credited: Set<String> = []
        for (index, credit) in credits.enumerated() {
            let key = "\(credit.component ?? "")|\(credit.asset)"
            guard required[credit.component]?.contains(credit.asset) == true else {
                let owner = credit.component.map { "embedded component '\($0)'" } ?? "this release"
                diagnostics.append(MarketplaceDiagnostic(file: file, field: "$.credits[\(index)]", code: "credit-unknown", message: "\(owner) has no asset '\(credit.asset)'"))
                continue
            }
            if !credited.insert(key).inserted {
                diagnostics.append(MarketplaceDiagnostic(file: file, field: "$.credits[\(index)]", code: "field-invalid", message: "'\(credit.asset)' is credited twice"))
            }
        }
        let owners = required.keys.sorted { ($0 ?? "") < ($1 ?? "") }
        for owner in owners {
            for asset in (required[owner] ?? []).sorted() where !credited.contains("\(owner ?? "")|\(asset)") {
                let label = owner.map { "\($0) \(asset)" } ?? asset
                diagnostics.append(MarketplaceDiagnostic(file: file, field: "$.credits", code: "credit-missing", message: "'\(label)' needs an author and license credit"))
            }
        }
    }

    // MARK: - Signals

    static func isHostProvided(_ signal: String) -> Bool {
        signal == "host" || signal.hasPrefix("host.") || signal.hasPrefix("clock.")
    }

    static var knownSignals: Set<String> {
        OverlayComponentSignalCatalog.scalarSignals
            .union(OverlayComponentSignalCatalog.recordSignals)
            .union(OverlayComponentSignalCatalog.seriesSignals)
            .union(OverlayComponentSignalCatalog.listSignals)
            .filter { !isHostProvided($0) }
    }

    /// Activity signals named directly by bindings. Signals selected at run
    /// time through `metric` parameters or expression builtins are the
    /// author's to declare; this check cannot see them.
    static func staticSignals(of definitions: [OverlayComponentDefinition]) -> Set<String> {
        let known = OverlayComponentSignalCatalog.scalarSignals
            .union(OverlayComponentSignalCatalog.recordSignals)
            .union(OverlayComponentSignalCatalog.seriesSignals)
            .union(OverlayComponentSignalCatalog.listSignals)
        var result: Set<String> = []
        for definition in definitions {
            for binding in definition.bindings.values {
                let path: String
                switch binding {
                case .signal(let value), .list(let value): path = value
                case .series(let value, _, _): path = value
                case .value: continue
                }
                var components = path.split(separator: ".").map(String.init)
                while !components.isEmpty, !known.contains(components.joined(separator: ".")) {
                    components.removeLast()
                }
                let signal = components.isEmpty ? path : components.joined(separator: ".")
                if !isHostProvided(signal) {
                    result.insert(signal)
                }
            }
        }
        return result
    }

    private static func checkSignals(
        _ requirements: MarketplaceDataRequirements,
        derived: Set<String>,
        file: String,
        diagnostics: inout [MarketplaceDiagnostic]
    ) {
        let known = knownSignals
        for (group, signals) in [("required", requirements.required), ("optional", requirements.optional)] {
            for (index, signal) in signals.enumerated() {
                let field = "$.dataRequirements.\(group)[\(index)]"
                if isHostProvided(signal) {
                    diagnostics.append(MarketplaceDiagnostic(file: file, field: field, code: "signal-unknown", message: "'\(signal)' is always provided by the host; do not declare it"))
                } else if !known.contains(signal) {
                    diagnostics.append(MarketplaceDiagnostic(file: file, field: field, code: "signal-unknown", message: "'\(signal)' is not a signal this host implements"))
                }
            }
        }
        let declared = Set(requirements.required + requirements.optional)
        for signal in derived.subtracting(declared).sorted() {
            diagnostics.append(MarketplaceDiagnostic(file: file, field: "$.dataRequirements", code: "signal-undeclared", message: "bindings use '\(signal)'; declare it as required or optional"))
        }
    }

    // MARK: - Templates

    private static func loadTemplate(_ listing: LoadedListing, diagnostics: inout [MarketplaceDiagnostic]) -> OverlayTemplate? {
        let file = "\(listing.directory)/layout.rotemplate"
        guard let data = listing.files["layout.rotemplate"] else { return nil }
        let template: OverlayTemplate
        do {
            template = try JSONDecoder().decode(OverlayTemplate.self, from: data)
        } catch {
            diagnostics.append(MarketplaceDiagnostic(file: file, field: "$", code: "template-invalid", message: "not a readable .rotemplate: \(error.localizedDescription)"))
            return nil
        }
        if template.droppedLegacyElementCount > 0 {
            diagnostics.append(MarketplaceDiagnostic(file: file, field: "$.elements", code: "template-invalid", message: "contains \(template.droppedLegacyElementCount) removed element types"))
        }
        if !template.assets.isEmpty {
            diagnostics.append(MarketplaceDiagnostic(file: file, field: "$.assets", code: "template-asset-unsupported", message: "ros.marketplace/1 templates cannot embed user assets; package images inside a component"))
        }
        if let expected = listing.manifest.compatibility.templateSchema, expected != template.schemaVersion {
            diagnostics.append(MarketplaceDiagnostic(file: listing.manifestFile, field: "$.compatibility.templateSchema", code: "field-invalid", message: "layout.rotemplate uses schema \(template.schemaVersion)"))
        }
        return template
    }

    /// Derives the exact dependency inventory of a template from its component
    /// references. Repeated instances share one entry.
    static func inventory(
        of template: OverlayTemplate,
        catalog: [String: CatalogComponent],
        file: String,
        diagnostics: inout [MarketplaceDiagnostic]
    ) -> TemplateInventory {
        var inventory = TemplateInventory()
        var identities: [String: String] = [:]
        var byKey: [String: MarketplaceDependency] = [:]
        for (index, element) in template.elements.enumerated() {
            guard let reference = element.componentReference else { continue }
            let field = "$.elements[\(index)].component"
            let key = "\(reference.id)@\(reference.version)"
            let dependency: MarketplaceDependency
            let identity: String
            if reference.source == .bundled {
                guard let definition = OverlayComponentLibrary.definition(for: reference) else {
                    diagnostics.append(MarketplaceDiagnostic(file: file, field: field, code: "dependency-unresolved", message: "bundled \(key) with digest \(reference.digest) is not shipped by this app build"))
                    continue
                }
                inventory.definitions[key] = definition
                dependency = MarketplaceDependency(source: .bundled, id: reference.id, version: reference.version)
                identity = "bundled|\(reference.digest)"
            } else {
                guard let embedded = reference.definition, let canonical = try? embedded.canonicalData() else {
                    diagnostics.append(MarketplaceDiagnostic(file: file, field: field, code: "template-invalid", message: "\(reference.source.rawValue) component \(key) has no embedded definition"))
                    continue
                }
                let assets = reference.assets ?? [:]
                let package: OverlayComponentPackage
                do {
                    package = try OverlayComponentLoader.load(data: canonical, assets: Set(assets.keys), assetData: assets)
                } catch let error as OverlayComponentValidationError {
                    for diagnostic in error.diagnostics where diagnostic.severity == .error {
                        diagnostics.append(MarketplaceDiagnostic(file: file, field: "\(field).definition\(diagnostic.path.dropFirst())", code: "component-invalid", message: diagnostic.message))
                    }
                    continue
                } catch {
                    diagnostics.append(MarketplaceDiagnostic(file: file, field: field, code: "component-invalid", message: error.localizedDescription))
                    continue
                }
                let definition = package.definition
                guard definition.id == reference.id, definition.version == reference.version, package.digest == reference.digest else {
                    diagnostics.append(MarketplaceDiagnostic(file: file, field: field, code: "component-identity-mismatch", message: "embedded definition is \(definition.id)@\(definition.version) \(package.digest); reference records \(key) \(reference.digest)"))
                    continue
                }
                if reference.id.hasPrefix(MarketplaceContract.reservedNamespace) {
                    diagnostics.append(MarketplaceDiagnostic(file: file, field: field, code: "id-reserved", message: "an edited copy of a bundled component needs its own ID before it can be published"))
                    continue
                }
                let assetHashes = assets.mapValues(MarketplaceArtifactHasher.sha256)
                if let published = catalog[key] {
                    guard published.digest == reference.digest, published.assetHashes == assetHashes else {
                        diagnostics.append(MarketplaceDiagnostic(file: file, field: field, code: "dependency-conflict", message: "embedded \(key) differs from the catalog release with the same ID and version"))
                        continue
                    }
                    dependency = MarketplaceDependency(source: .marketplace, id: reference.id, version: reference.version, sha256: published.artifactSHA256)
                } else {
                    dependency = MarketplaceDependency(source: .embedded, id: reference.id, version: reference.version, digest: reference.digest, license: definition.license)
                }
                inventory.definitions[key] = definition
                inventory.assets[key] = Set(assets.keys)
                identity = "\(reference.digest)|" + assetHashes.keys.sorted().map { "\($0)=\(assetHashes[$0] ?? "")" }.joined(separator: ",")
            }
            if let previous = identities[key], previous != identity {
                diagnostics.append(MarketplaceDiagnostic(file: file, field: field, code: "dependency-ambiguous", message: "\(key) appears with different definitions or assets"))
                continue
            }
            identities[key] = identity
            byKey[key] = dependency
            inventory.instances[key, default: []].append(index)
        }
        inventory.dependencies = byKey.values.sorted { lhs, rhs in
            lhs.id == rhs.id ? MarketplaceContract.versionPrecedes(lhs.version, rhs.version) : lhs.id < rhs.id
        }
        return inventory
    }

    static func dependencyJSON(_ dependency: MarketplaceDependency) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(dependency)).flatMap { String(data: $0, encoding: .utf8) } ?? dependency.key
    }

    private static func checkDependencies(_ listing: inout LoadedListing, catalog: [String: CatalogComponent], diagnostics: inout [MarketplaceDiagnostic]) {
        guard let template = listing.template else { return }
        let file = listing.manifestFile
        let inventory = inventory(of: template, catalog: catalog, file: "\(listing.directory)/layout.rotemplate", diagnostics: &diagnostics)
        listing.inventory = inventory
        let inferred = Dictionary(uniqueKeysWithValues: inventory.dependencies.map { ($0.key, $0) })
        var declared: [String: MarketplaceDependency] = [:]
        for (index, dependency) in listing.manifest.dependencies.enumerated() {
            let field = "$.dependencies[\(index)]"
            if declared[dependency.key] != nil {
                diagnostics.append(MarketplaceDiagnostic(file: file, field: field, code: "dependency-conflict", message: "\(dependency.key) is declared twice"))
                continue
            }
            declared[dependency.key] = dependency
            guard let expected = inferred[dependency.key] else {
                diagnostics.append(MarketplaceDiagnostic(file: file, field: field, code: "dependency-extra", message: "layout.rotemplate does not use \(dependency.key)"))
                continue
            }
            if expected != dependency {
                diagnostics.append(MarketplaceDiagnostic(file: file, field: field, code: "dependency-conflict", message: "layout.rotemplate resolves \(dependency.key) as \(dependencyJSON(expected))"))
            }
        }
        for dependency in inventory.dependencies where declared[dependency.key] == nil {
            let count = inventory.instances[dependency.key]?.count ?? 0
            diagnostics.append(MarketplaceDiagnostic(file: file, field: "$.dependencies", code: "dependency-missing", message: "layout.rotemplate uses \(dependency.key) in \(count) instance(s); add \(dependencyJSON(dependency))"))
        }

        var required: [String?: Set<String>] = [:]
        for dependency in inventory.dependencies where dependency.source == .embedded {
            required[dependency.id, default: []].formUnion(inventory.assets[dependency.key] ?? [])
        }
        checkCredits(listing.manifest.credits, required: required, file: file, diagnostics: &diagnostics)
        checkSignals(
            listing.manifest.dataRequirements,
            derived: staticSignals(of: inventory.dependencies.compactMap { inventory.definitions[$0.key] }),
            file: file,
            diagnostics: &diagnostics
        )
    }

    // MARK: - Catalog-wide checks

    static func validateCatalog(_ scan: inout Scan) {
        var kinds: [String: MarketplaceListingManifest.Kind] = [:]
        var releases: Set<String> = []
        for listing in scan.listings {
            if let kind = kinds[listing.manifest.id], kind != listing.manifest.kind {
                scan.diagnostics.append(MarketplaceDiagnostic(file: listing.manifestFile, field: "$.id", code: "release-duplicate", message: "'\(listing.manifest.id)' is already used by a \(kind.rawValue) listing"))
            }
            kinds[listing.manifest.id] = listing.manifest.kind
            if !releases.insert(listing.key).inserted {
                scan.diagnostics.append(MarketplaceDiagnostic(file: listing.manifestFile, field: "$.version", code: "release-duplicate", message: "\(listing.key) is released more than once"))
            }
        }

        let catalog = scan.catalogComponents
        for index in scan.listings.indices where scan.listings[index].manifest.kind == .template {
            checkDependencies(&scan.listings[index], catalog: catalog, diagnostics: &scan.diagnostics)
        }

        let known = Set(scan.listings.map(\.key))
        let ids = Set(scan.listings.map(\.manifest.id))
        for listing in scan.listings {
            if let remix = listing.manifest.remixOf {
                if remix.id == listing.manifest.id {
                    scan.diagnostics.append(MarketplaceDiagnostic(file: listing.manifestFile, field: "$.remixOf.id", code: "field-invalid", message: "a remix needs its own listing ID"))
                } else if !known.contains("\(remix.id)@\(remix.version)") {
                    scan.diagnostics.append(MarketplaceDiagnostic(file: listing.manifestFile, field: "$.remixOf", code: "remix-unknown", message: "\(remix.id)@\(remix.version) is not in this catalog"))
                }
            }
            guard let taxonomy = scan.taxonomy else { continue }
            for (index, activity) in listing.manifest.activities.enumerated() where taxonomy.activity(activity) == nil {
                let hint = suggestion(for: activity, among: taxonomy.activities.map(\.id)).map { "; did you mean '\($0)'?" } ?? "; propose it in catalog/activities.json"
                scan.diagnostics.append(MarketplaceDiagnostic(file: listing.manifestFile, field: "$.activities[\(index)]", code: "activity-unknown", message: "'\(activity)' is not in the activity taxonomy\(hint)"))
            }
        }
        for (collectionIndex, collection) in (scan.featured ?? []).enumerated() {
            for (index, item) in collection.items.enumerated() where !ids.contains(item) {
                scan.diagnostics.append(MarketplaceDiagnostic(file: featuredPath, field: "$.collections[\(collectionIndex)].items[\(index)]", code: "collection-unknown", message: "'\(item)' is not a listing in this catalog"))
            }
        }
    }

    static func suggestion(for value: String, among candidates: [String]) -> String? {
        let scored = candidates.map { ($0, editDistance(value, $0)) }.filter { $0.1 <= max(2, value.count / 4) }
        return scored.min { $0.1 == $1.1 ? $0.0 < $1.0 : $0.1 < $1.1 }?.0
    }

    private static func editDistance(_ lhs: String, _ rhs: String) -> Int {
        let left = Array(lhs), right = Array(rhs)
        var previous = Array(0...right.count)
        for (i, leftCharacter) in left.enumerated() {
            var current = [i + 1] + Array(repeating: 0, count: right.count)
            for (j, rightCharacter) in right.enumerated() {
                current[j + 1] = min(previous[j + 1] + 1, current[j] + 1, previous[j] + (leftCharacter == rightCharacter ? 0 : 1))
            }
            previous = current
        }
        return previous[right.count]
    }

    // MARK: - Previous release

    private struct PreviousIndex: Decodable {
        struct Listing: Decodable {
            struct Artifact: Decodable { var sha256: String }
            var id: String
            var version: String
            var artifact: Artifact
        }
        var schema: String
        var listings: [Listing]
    }

    /// Released bytes are immutable: the same ID and version must keep the
    /// same artifact hash. A new version may appear beside its predecessor.
    private static func compare(scan: Scan, previousIndex: Data?, diagnostics: inout [MarketplaceDiagnostic]) -> Changes {
        var changes = Changes()
        let current = scan.listings.map(\.key).sorted()
        guard let previousIndex else {
            changes.added = current
            return changes
        }
        guard let previous = try? JSONDecoder().decode(PreviousIndex.self, from: previousIndex),
              previous.schema == MarketplaceContract.schema else {
            diagnostics.append(MarketplaceDiagnostic(file: "previous index", field: "$", code: "schema-unsupported", message: "the previous index is not a readable \(MarketplaceContract.schema) index"))
            return changes
        }
        let released = Dictionary(previous.listings.map { ("\($0.id)@\($0.version)", $0.artifact.sha256) }, uniquingKeysWith: { first, _ in first })
        for listing in scan.listings.sorted(by: { $0.key < $1.key }) {
            guard let hash = released[listing.key] else {
                changes.added.append(listing.key)
                continue
            }
            if hash == listing.artifact.sha256 {
                changes.unchanged.append(listing.key)
            } else {
                diagnostics.append(MarketplaceDiagnostic(file: listing.manifestFile, field: "$.artifact.sha256", code: "release-changed", message: "\(listing.key) was released as \(hash); publish a new version instead of changing it"))
            }
        }
        changes.removed = released.keys.filter { !current.contains($0) }.sorted()
        return changes
    }

    // MARK: - Index

    private static func makeIndex(scan: Scan, taxonomyData: Data, featuredData: Data?) -> MarketplaceIndex {
        let ordered = scan.listings.sorted { lhs, rhs in
            if lhs.manifest.kind != rhs.manifest.kind { return lhs.manifest.kind == .component }
            if lhs.manifest.id != rhs.manifest.id { return lhs.manifest.id < rhs.manifest.id }
            return MarketplaceContract.versionPrecedes(lhs.manifest.version, rhs.manifest.version)
        }
        let listings = ordered.map { listing -> MarketplaceIndex.Listing in
            let manifest = listing.manifest
            let directory = listing.directory
            var summary: MarketplaceIndex.TemplateSummary?
            if let template = listing.template {
                let resolution = template.referenceResolution.map { MarketplaceResolution(width: $0.width, height: $0.height) }
                summary = MarketplaceIndex.TemplateSummary(
                    referenceResolution: resolution,
                    aspectRatio: resolution.flatMap(aspectRatio),
                    elementCount: template.elements.count,
                    componentInstanceCount: template.elements.filter { $0.componentReference != nil }.count
                )
            }
            return MarketplaceIndex.Listing(
                type: manifest.kind,
                id: manifest.id,
                version: manifest.version,
                creator: manifest.creator,
                name: manifest.name,
                description: manifest.description,
                activities: manifest.activities,
                tags: manifest.tags,
                license: manifest.license,
                credits: manifest.credits,
                path: directory,
                manifest: .init(path: listing.manifestFile, sha256: MarketplaceArtifactHasher.sha256(listing.files["manifest.json"] ?? Data())),
                thumbnail: "\(directory)/thumbnail.png",
                preview: listing.files["preview.png"] == nil ? nil : "\(directory)/preview.png",
                prompt: manifest.prompt.map { .init(path: "\(directory)/prompt.md", license: $0.license, tool: $0.tool) },
                remixOf: manifest.remixOf,
                compatibility: manifest.compatibility,
                dataRequirements: MarketplaceDataRequirements(
                    required: manifest.dataRequirements.required.sorted(),
                    optional: manifest.dataRequirements.optional.sorted()
                ),
                artifact: .init(
                    sha256: listing.artifact.sha256,
                    size: listing.artifact.files.reduce(0) { $0 + $1.size },
                    files: listing.artifact.files
                ),
                dependencies: manifest.kind == .template ? listing.inventory?.dependencies ?? [] : nil,
                template: summary
            )
        }
        return MarketplaceIndex(
            schema: MarketplaceContract.schema,
            type: "index",
            activities: .init(path: taxonomyPath, sha256: MarketplaceArtifactHasher.sha256(taxonomyData)),
            featured: featuredData.map { .init(path: featuredPath, sha256: MarketplaceArtifactHasher.sha256($0)) },
            listings: listings
        )
    }

    private static func aspectRatio(_ resolution: MarketplaceResolution) -> String? {
        guard resolution.width > 0, resolution.height > 0 else { return nil }
        var a = resolution.width, b = resolution.height
        while b != 0 { (a, b) = (b, a % b) }
        return "\(resolution.width / a):\(resolution.height / a)"
    }

    // MARK: - Describe

    /// Computes the fields an author copies into a new release's manifest:
    /// the artifact block, statically bound signals and, for templates, the
    /// dependency inventory resolved against `catalogRoot` when given.
    static func describe(release: URL, catalogRoot: URL?) -> (data: Data?, diagnostics: [MarketplaceDiagnostic]) {
        var diagnostics: [MarketplaceDiagnostic] = []
        let display = release.lastPathComponent
        let files = MarketplaceArtifactHasher.readRelease(at: release, displayPath: display, diagnostics: &diagnostics)
        var output: [String: OverlayJSONValue] = [:]
        let artifact = MarketplaceArtifactHasher.artifact(for: files)
        output["artifact"] = .object([
            "sha256": .string(artifact.sha256),
            "files": .array(artifact.files.map {
                .object(["path": .string($0.path), "size": .number(Double($0.size)), "sha256": .string($0.sha256)])
            })
        ])
        var definitions: [OverlayComponentDefinition] = []
        if let data = files["component.json"] {
            let assets = files.filter { $0.key.hasPrefix("assets/") }
            if let package = try? OverlayComponentLoader.load(data: data, assets: Set(assets.keys), assetData: assets) {
                definitions = [package.definition]
            } else {
                diagnostics.append(MarketplaceDiagnostic(file: "\(display)/component.json", field: "$", code: "component-invalid", message: "run --component-validate for details"))
            }
        } else if let data = files["layout.rotemplate"] {
            if let template = try? JSONDecoder().decode(OverlayTemplate.self, from: data) {
                let catalog = catalogRoot.map { scan(root: $0).catalogComponents } ?? [:]
                let inventory = inventory(of: template, catalog: catalog, file: "\(display)/layout.rotemplate", diagnostics: &diagnostics)
                definitions = inventory.dependencies.compactMap { inventory.definitions[$0.key] }
                let encoder = JSONEncoder()
                if let encoded = try? encoder.encode(inventory.dependencies), let value = try? OverlayJSONValue.decode(encoded) {
                    output["dependencies"] = value
                }
            } else {
                diagnostics.append(MarketplaceDiagnostic(file: "\(display)/layout.rotemplate", field: "$", code: "template-invalid", message: "not a readable .rotemplate"))
            }
        }
        output["boundSignals"] = .array(staticSignals(of: definitions).sorted().map(OverlayJSONValue.string))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(OverlayJSONValue.object(output)), diagnostics)
    }
}
