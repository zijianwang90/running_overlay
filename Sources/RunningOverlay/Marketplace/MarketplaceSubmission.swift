import Foundation

/// A component or template the author prepares for the Marketplace (M5).
/// Everything here is built locally from what the author chose: the source
/// project, activity data, media, bookmarks, credentials and AI chat history
/// never enter a submission. Prompts are published only when the author
/// opts in and are written as plain text.
struct MarketplaceSubmission: Equatable {
    enum Source: Equatable {
        case component(OverlayComponentReference)
        case template(OverlayTemplate)
    }

    struct Prompt: Equatable {
        var text: String
        var notes: String = ""
        var license: String = "CC-BY-4.0"
        var tool: String = ""
    }

    var source: Source
    var creator: MarketplaceCreator
    var slug: String
    var version = "1.0.0"
    var name: String
    var description: String
    var activities: [String] = []
    var tags: [String] = []
    var license: String
    var licenseText: String
    var credits: [MarketplaceCredit] = []
    var requiredSignals: [String] = []
    var optionalSignals: [String] = []
    var prompt: Prompt?
    var remixOf: MarketplaceListingReference?
    var minAppVersion: String
    var thumbnail = Data()
    var preview: Data?

    var kind: MarketplaceListingManifest.Kind {
        if case .component = source { .component } else { .template }
    }

    var id: String { "community.\(creator.id).\(slug)" }
    var key: String { "\(id)@\(version)" }
    var directory: String { "\(kind.rawValue)s/\(creator.id)/\(slug)/\(version)" }
}

/// One place a submission may reveal something private. Findings never block
/// an export on their own; the author reviews and acknowledges them.
struct MarketplacePrivacyFinding: Equatable, Hashable, Identifiable {
    enum Kind: String {
        case localPath = "Local file path"
        case email = "Email address"
        case secret = "Possible API key or token"
        case coordinates = "Possible GPS coordinates"
        case imageMetadata = "Image metadata"
    }

    var location: String
    var kind: Kind
    var excerpt: String
    var id: String { "\(location)|\(kind.rawValue)|\(excerpt)" }
}

enum MarketplaceSubmissionBuilder {
    /// What the validator needs before files are written: credit slots,
    /// statically bound signals and, for templates, the dependency inventory.
    struct Analysis: Equatable {
        var dependencies: [MarketplaceDependency] = []
        /// `(embedded component ID or nil, asset path)` pairs needing credit.
        var creditSlots: [MarketplaceCredit] = []
        var boundSignals: [String] = []
        var diagnostics: [MarketplaceDiagnostic] = []
    }

    /// A validated, reviewable submission ready to export.
    struct Package: Equatable {
        var directory: String
        /// Release-relative paths, including `manifest.json`.
        var files: [String: Data]
        var diagnostics: [MarketplaceDiagnostic]
        var findings: [MarketplacePrivacyFinding]

        var isValid: Bool { diagnostics.isEmpty }
    }

    static let licenseChoices = ["MIT", "CC-BY-4.0", "CC-BY-SA-4.0", "CC0-1.0", "Apache-2.0"]

    // MARK: - Drafts

    /// Prefills a component submission. A Marketplace component, or a draft
    /// duplicated from one (found in `registry`), becomes a remix: it gets
    /// the author's own ID, records `remixOf` and keeps the original license
    /// and asset credits.
    static func draft(
        component reference: OverlayComponentReference,
        creator: MarketplaceCreator,
        library: MarketplaceLibrary?,
        appVersion: String?,
        registry: MarketplaceRemixRegistry? = nil
    ) -> MarketplaceSubmission {
        let definition = reference.definition?.objectValue ?? [:]
        let recorded = reference.distribution == nil ? registry?.origin(forComponentID: reference.id) : nil
        let license = recorded?.license ?? definition["license"]?.stringValue ?? "MIT"
        var submission = MarketplaceSubmission(
            source: .component(reference),
            creator: creator,
            slug: slug(from: reference.id),
            name: localized(definition["name"]) ?? reference.id,
            description: localized(definition["description"]) ?? "",
            license: license,
            licenseText: "",
            minAppVersion: minimumAppVersion(appVersion)
        )
        let origin = reference.distribution.map { MarketplaceListingReference(id: $0.listingId, version: $0.version) }
            ?? recorded?.reference
        if let origin {
            submission.remixOf = origin
            if let library,
               let item = try? library.item(id: origin.id, version: origin.version),
               let release = try? library.loadRelease(item) {
                submission.credits = release.manifest.credits
                submission.activities = release.manifest.activities
                submission.tags = release.manifest.tags
                submission.requiredSignals = release.manifest.dataRequirements.required
                submission.optionalSignals = release.manifest.dataRequirements.optional
                submission.licenseText = String(decoding: release.files["LICENSE"] ?? Data(), as: UTF8.self)
            }
        }
        if submission.licenseText.isEmpty {
            submission.licenseText = licenseText(for: license, holder: creator.name)
        }
        return submission
    }

    static func draft(
        template: OverlayTemplate,
        creator: MarketplaceCreator,
        appVersion: String?
    ) -> MarketplaceSubmission {
        MarketplaceSubmission(
            source: .template(template),
            creator: creator,
            slug: slug(from: template.name),
            name: String(template.name.prefix(120)),
            description: "",
            license: "MIT",
            licenseText: licenseText(for: "MIT", holder: creator.name),
            minAppVersion: minimumAppVersion(appVersion)
        )
    }

    /// A lowercase slug from the last meaningful part of an ID or a name.
    static func slug(from value: String) -> String {
        let base = value.split(separator: ".").last.map(String.init) ?? value
        let words = base.lowercased().split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
        let slug = words.joined(separator: "-")
        return slug.isEmpty ? "untitled" : String(slug.prefix(60))
    }

    static func minimumAppVersion(_ appVersion: String?) -> String {
        guard let appVersion, MarketplaceContract.matches(appVersion, MarketplaceContract.versionPattern) else { return "1.0.0" }
        return appVersion
    }

    /// MIT gets its full text; other licenses get an SPDX notice the author
    /// can replace with the full text.
    static func licenseText(for license: String, holder: String, year: Int = Calendar(identifier: .gregorian).component(.year, from: Date())) -> String {
        if license == "MIT" {
            return """
            MIT License

            Copyright (c) \(year) \(holder)

            Permission is hereby granted, free of charge, to any person obtaining a copy
            of this software and associated documentation files (the "Software"), to deal
            in the Software without restriction, including without limitation the rights
            to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
            copies of the Software, and to permit persons to whom the Software is
            furnished to do so, subject to the following conditions:

            The above copyright notice and this permission notice shall be included in all
            copies or substantial portions of the Software.

            THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
            IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
            FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
            AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
            LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
            OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
            SOFTWARE.

            """
        }
        return """
        Copyright (c) \(year) \(holder)

        Licensed under \(license).
        Full license text: https://spdx.org/licenses/\(license).html

        """
    }

    // MARK: - Analysis

    static func analyze(_ submission: MarketplaceSubmission, library: MarketplaceLibrary, activitiesData: Data) -> Analysis {
        var analysis = Analysis()
        switch submission.source {
        case .component(let reference):
            guard let package = componentPackage(reference, diagnostics: &analysis.diagnostics) else { return analysis }
            analysis.creditSlots = package.assetData.keys.sorted().map {
                MarketplaceCredit(asset: $0, author: "", license: "")
            }
            analysis.boundSignals = MarketplaceCatalogBuilder.staticSignals(of: [package.definition]).sorted()
        case .template(let template):
            do {
                try withValidationCatalog(library: library, activitiesData: activitiesData) { root in
                    let catalog = MarketplaceCatalogBuilder.scan(root: root).catalogComponents
                    let inventory = MarketplaceCatalogBuilder.inventory(
                        of: publishable(template),
                        catalog: catalog,
                        file: "\(submission.directory)/layout.rotemplate",
                        diagnostics: &analysis.diagnostics
                    )
                    analysis.dependencies = inventory.dependencies
                    for dependency in inventory.dependencies where dependency.source == .embedded {
                        for asset in (inventory.assets[dependency.key] ?? []).sorted() {
                            analysis.creditSlots.append(MarketplaceCredit(asset: asset, component: dependency.id, author: "", license: ""))
                        }
                    }
                    analysis.boundSignals = MarketplaceCatalogBuilder.staticSignals(
                        of: inventory.dependencies.compactMap { inventory.definitions[$0.key] }
                    ).sorted()
                }
            } catch {
                analysis.diagnostics.append(MarketplaceDiagnostic(file: submission.directory, field: "", code: "submission-failed", message: error.localizedDescription))
            }
        }
        return analysis
    }

    /// Keeps existing credits for the slots that still exist, in slot order.
    static func mergeCredits(_ credits: [MarketplaceCredit], slots: [MarketplaceCredit]) -> [MarketplaceCredit] {
        slots.map { slot in
            credits.first { $0.asset == slot.asset && $0.component == slot.component } ?? slot
        }
    }

    // MARK: - Files

    /// The release payload, without `manifest.json`.
    static func payload(_ submission: MarketplaceSubmission) throws -> [String: Data] {
        var files: [String: Data] = [
            "LICENSE": Data(submission.licenseText.utf8),
            "thumbnail.png": submission.thumbnail
        ]
        if let preview = submission.preview {
            files["preview.png"] = preview
        }
        if let prompt = submission.prompt {
            files["prompt.md"] = Data(promptMarkdown(prompt).utf8)
        }
        switch submission.source {
        case .component(let reference):
            guard case .object(var definition)? = reference.definition else {
                throw MarketplaceSubmissionError.notPublishable("\(reference.id) has no embedded definition; bundled components cannot be submitted")
            }
            definition["id"] = .string(submission.id)
            definition["version"] = .string(submission.version)
            definition["license"] = .string(submission.license)
            files["component.json"] = try jsonData(.object(definition))
            for (path, data) in reference.assets ?? [:] {
                files[path] = data
            }
        case .template(let template):
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            files["layout.rotemplate"] = try encoder.encode(publishable(template))
        }
        return files
    }

    static func promptMarkdown(_ prompt: MarketplaceSubmission.Prompt) -> String {
        var text = "# Design prompt\n\n" + prompt.text.trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
        let notes = prompt.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !notes.isEmpty {
            text += "\n## Iteration notes\n\n" + notes + "\n"
        }
        return text
    }

    /// The manifest for `payload`, with its sealed artifact block.
    static func manifest(
        _ submission: MarketplaceSubmission,
        payload: [String: Data],
        dependencies: [MarketplaceDependency]
    ) throws -> Data {
        let artifact = MarketplaceArtifactHasher.artifact(for: payload)
        var object: [String: OverlayJSONValue] = [
            "schema": .string(MarketplaceContract.schema),
            "type": .string(submission.kind.rawValue),
            "id": .string(submission.id),
            "version": .string(submission.version),
            "creator": .object(["id": .string(submission.creator.id), "name": .string(submission.creator.name)]),
            "name": .string(submission.name),
            "description": .string(submission.description),
            "activities": .array(submission.activities.map(OverlayJSONValue.string)),
            "license": .string(submission.license),
            "dataRequirements": .object([
                "required": .array(submission.requiredSignals.map(OverlayJSONValue.string)),
                "optional": .array(submission.optionalSignals.map(OverlayJSONValue.string))
            ]),
            "artifact": .object([
                "sha256": .string(artifact.sha256),
                "files": .array(artifact.files.map {
                    .object(["path": .string($0.path), "size": .number(Double($0.size)), "sha256": .string($0.sha256)])
                })
            ])
        ]
        if !submission.tags.isEmpty {
            object["tags"] = .array(submission.tags.map(OverlayJSONValue.string))
        }
        if !submission.credits.isEmpty {
            object["credits"] = .array(submission.credits.map { credit in
                var fields: [String: OverlayJSONValue] = [
                    "asset": .string(credit.asset),
                    "author": .string(credit.author),
                    "license": .string(credit.license)
                ]
                if let component = credit.component { fields["component"] = .string(component) }
                if let source = credit.source, !source.isEmpty { fields["source"] = .string(source) }
                return .object(fields)
            })
        }
        if let prompt = submission.prompt {
            var fields: [String: OverlayJSONValue] = ["license": .string(prompt.license)]
            let tool = prompt.tool.trimmingCharacters(in: .whitespaces)
            if !tool.isEmpty { fields["tool"] = .string(tool) }
            object["prompt"] = .object(fields)
        }
        if let remix = submission.remixOf {
            object["remixOf"] = .object(["id": .string(remix.id), "version": .string(remix.version)])
        }
        switch submission.source {
        case .component:
            object["compatibility"] = .object([
                "minAppVersion": .string(submission.minAppVersion),
                "componentSpec": .string(MarketplaceContract.componentSpec)
            ])
        case .template(let template):
            object["compatibility"] = .object([
                "minAppVersion": .string(submission.minAppVersion),
                "templateSchema": .number(Double(template.schemaVersion))
            ])
            let encoded = try JSONEncoder().encode(dependencies)
            object["dependencies"] = try OverlayJSONValue.decode(encoded)
        }
        return try jsonData(.object(object))
    }

    // MARK: - Validation

    /// Writes the release into a temporary catalog beside the installed
    /// releases and runs the same validator as the content repository CI.
    /// `knownListings` (`id@version`) lets a remix of an uninstalled release
    /// pass the local check; CI checks it against the full catalog.
    static func prepare(
        _ submission: MarketplaceSubmission,
        library: MarketplaceLibrary,
        activitiesData: Data,
        knownListings: Set<String> = []
    ) throws -> Package {
        let payload = try payload(submission)
        var diagnostics: [MarketplaceDiagnostic] = []
        var files: [String: Data] = [:]
        try withValidationCatalog(library: library, activitiesData: activitiesData) { root in
            let dependencies: [MarketplaceDependency]
            if case .template(let template) = submission.source {
                let catalog = MarketplaceCatalogBuilder.scan(root: root).catalogComponents
                var ignored: [MarketplaceDiagnostic] = []
                dependencies = MarketplaceCatalogBuilder.inventory(
                    of: publishable(template), catalog: catalog, file: "", diagnostics: &ignored
                ).dependencies
            } else {
                dependencies = []
            }
            files = payload
            files[MarketplaceArtifactHasher.manifestName] = try manifest(submission, payload: payload, dependencies: dependencies)
            let release = root.appendingPathComponent(submission.directory, isDirectory: true)
            if FileManager.default.fileExists(atPath: release.path) {
                diagnostics.append(MarketplaceDiagnostic(file: submission.directory, field: "$.version", code: "release-duplicate", message: "\(submission.key) is already installed from the Marketplace; choose a new version or slug"))
                return
            }
            try write(files, to: release)
            let result = MarketplaceCatalogBuilder.build(root: root)
            diagnostics = result.diagnostics.filter { diagnostic in
                guard diagnostic.file.hasPrefix(submission.directory) else { return false }
                if diagnostic.code == "remix-unknown", let remix = submission.remixOf {
                    return !knownListings.contains("\(remix.id)@\(remix.version)")
                }
                return true
            }
        }
        return Package(
            directory: submission.directory,
            files: files,
            diagnostics: diagnostics,
            findings: review(submission, files: files)
        )
    }

    // MARK: - Privacy review

    /// Looks for private details in everything the author typed and every
    /// public file: local paths, email addresses, key-like strings,
    /// coordinate pairs and image metadata.
    static func review(_ submission: MarketplaceSubmission, files: [String: Data]) -> [MarketplacePrivacyFinding] {
        var findings: [MarketplacePrivacyFinding] = []
        var fields = [
            ("Creator name", submission.creator.name),
            ("Name", submission.name),
            ("Description", submission.description),
            ("Tags", submission.tags.joined(separator: " "))
        ]
        for credit in submission.credits {
            fields.append(("Credit for \(credit.asset)", [credit.author, credit.source ?? ""].joined(separator: " ")))
        }
        for (location, text) in fields {
            findings += scanText(text, location: location)
        }
        for path in files.keys.sorted() where path != MarketplaceArtifactHasher.manifestName {
            let data = files[path] ?? Data()
            findings += scanText(path, location: "File name \(path)")
            if path.hasSuffix(".png") || path.hasSuffix(".jpg") || path.hasSuffix(".jpeg") {
                findings += imageMetadata(data).map {
                    MarketplacePrivacyFinding(location: path, kind: .imageMetadata, excerpt: $0)
                }
            } else if let text = String(data: data, encoding: .utf8) {
                findings += scanText(text, location: path)
            }
        }
        var seen: Set<String> = []
        return findings.filter { seen.insert($0.id).inserted }
    }

    private static let textPatterns: [(MarketplacePrivacyFinding.Kind, String)] = [
        (.localPath, #"(/(?:Users|home|Volumes)/[^/\s"']+|file://[^\s"']+|~/[^\s"']+|[A-Za-z]:\\[^\s"']+)"#),
        (.email, #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#),
        (.secret, #"(sk-[A-Za-z0-9_-]{16,}|AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{20,}|xox[abprs]-[A-Za-z0-9-]{10,}|AIza[0-9A-Za-z_-]{35}|(?i:(api[_-]?key|secret|token|password|appid)\s*["']?\s*[:=]\s*["']?[A-Za-z0-9_\-]{12,}))"#),
        (.coordinates, #"-?\b[0-9]{1,2}\.[0-9]{4,}\s*,\s*-?[0-9]{1,3}\.[0-9]{4,}\b"#)
    ]

    static func scanText(_ text: String, location: String) -> [MarketplacePrivacyFinding] {
        var findings: [MarketplacePrivacyFinding] = []
        for (kind, pattern) in textPatterns {
            guard let expression = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(text.startIndex..., in: text)
            for match in expression.matches(in: text, range: range).prefix(5) {
                guard let found = Range(match.range, in: text) else { continue }
                findings.append(MarketplacePrivacyFinding(location: location, kind: kind, excerpt: String(text[found].prefix(80))))
            }
        }
        return findings
    }

    /// PNG text and EXIF chunks, and JPEG EXIF or XMP segments.
    static func imageMetadata(_ data: Data) -> [String] {
        let bytes = [UInt8](data)
        var found: [String] = []
        if bytes.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) {
            var offset = 8
            while offset + 8 <= bytes.count {
                let length = bytes[offset..<offset + 4].reduce(0) { $0 << 8 | Int($1) }
                let type = String(decoding: bytes[offset + 4..<offset + 8], as: UTF8.self)
                if ["tEXt", "zTXt", "iTXt", "eXIf"].contains(type) {
                    found.append("PNG \(type) chunk")
                }
                if type == "IEND" { break }
                offset += 12 + length
            }
        } else if bytes.starts(with: [0xFF, 0xD8]) {
            var offset = 2
            while offset + 4 <= bytes.count, bytes[offset] == 0xFF {
                let marker = bytes[offset + 1]
                if marker == 0xDA || marker == 0xD9 { break }
                let length = Int(bytes[offset + 2]) << 8 | Int(bytes[offset + 3])
                if marker == 0xE1, offset + 4 + 4 <= bytes.count {
                    let header = String(decoding: bytes[offset + 4..<min(offset + 4 + 28, bytes.count)], as: UTF8.self)
                    found.append(header.hasPrefix("Exif") ? "JPEG EXIF data" : "JPEG XMP data")
                }
                offset += 2 + length
            }
        }
        return Array(Set(found)).sorted()
    }

    // MARK: - Export

    /// Writes `<folder>/<id>-<version>/` holding the release under its
    /// catalog path and a `SUBMISSION.md` summary for the reviewer.
    @discardableResult
    static func export(_ package: Package, submission: MarketplaceSubmission, to folder: URL) throws -> URL {
        guard package.isValid else { throw MarketplaceSubmissionError.invalid(package.diagnostics) }
        let base = "\(submission.id)-\(submission.version)"
        var destination = folder.appendingPathComponent(base, isDirectory: true)
        var counter = 2
        while FileManager.default.fileExists(atPath: destination.path) {
            destination = folder.appendingPathComponent("\(base) \(counter)", isDirectory: true)
            counter += 1
        }
        try write(package.files, to: destination.appendingPathComponent(package.directory, isDirectory: true))
        try Data(summary(package, submission: submission).utf8)
            .write(to: destination.appendingPathComponent("SUBMISSION.md"), options: .atomic)
        return destination
    }

    static func summary(_ package: Package, submission: MarketplaceSubmission) -> String {
        var lines = [
            "# Submission: \(submission.name) \(submission.version)",
            "",
            "- Listing: `\(submission.id)` (\(submission.kind.rawValue))",
            "- Creator: \(submission.creator.name) (`\(submission.creator.id)`)",
            "- License: \(submission.license)",
            "- Prompt published: \(submission.prompt == nil ? "no" : "yes")"
        ]
        if let remix = submission.remixOf {
            lines.append("- Remix of: `\(remix.id)@\(remix.version)`")
        }
        lines += ["", "Copy `\(package.directory)/` into the content repository and open a pull request.", "", "## Public files", ""]
        for path in package.files.keys.sorted() {
            let data = package.files[path] ?? Data()
            lines.append("- `\(path)` — \(data.count) bytes, `\(MarketplaceArtifactHasher.sha256(data))`")
        }
        lines += ["", "## Privacy review", ""]
        if package.findings.isEmpty {
            lines.append("No findings.")
        } else {
            lines.append("The author reviewed and kept:")
            for finding in package.findings {
                lines.append("- \(finding.location): \(finding.kind.rawValue) (`\(finding.excerpt)`)")
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    // MARK: - Helpers

    /// A template as published: no draft links, no user assets.
    static func publishable(_ template: OverlayTemplate) -> OverlayTemplate {
        var copy = template
        for index in copy.elements.indices {
            copy.elements[index].componentReference = copy.elements[index].componentReference?.withoutDraftLink
        }
        return copy
    }

    private static func componentPackage(_ reference: OverlayComponentReference, diagnostics: inout [MarketplaceDiagnostic]) -> OverlayComponentPackage? {
        guard let definition = reference.definition, let data = try? definition.canonicalData() else {
            diagnostics.append(MarketplaceDiagnostic(file: "component.json", field: "$", code: "component-invalid", message: "bundled components cannot be submitted; duplicate it first"))
            return nil
        }
        let assets = reference.assets ?? [:]
        do {
            return try OverlayComponentLoader.load(data: data, assets: Set(assets.keys), assetData: assets)
        } catch {
            diagnostics.append(MarketplaceDiagnostic(file: "component.json", field: "$", code: "component-invalid", message: error.localizedDescription))
            return nil
        }
    }

    private static func localized(_ value: OverlayJSONValue?) -> String? {
        switch value {
        case .string(let text)?: text
        case .object(let map)?: map["en"]?.stringValue ?? map.values.compactMap(\.stringValue).sorted().first
        default: nil
        }
    }

    private static func jsonData(_ value: OverlayJSONValue) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        var data = try encoder.encode(value)
        data.append(0x0A)
        return data
    }

    private static func write(_ files: [String: Data], to directory: URL) throws {
        for (path, data) in files {
            let url = directory.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        }
    }

    /// A throwaway catalog: the activity taxonomy plus every installed
    /// release, so marketplace dependencies resolve as they will in CI.
    private static func withValidationCatalog(
        library: MarketplaceLibrary,
        activitiesData: Data,
        _ body: (URL) throws -> Void
    ) throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("marketplace-submission-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let catalog = root.appendingPathComponent("catalog", isDirectory: true)
        try FileManager.default.createDirectory(at: catalog, withIntermediateDirectories: true)
        try activitiesData.write(to: root.appendingPathComponent(MarketplaceCatalogBuilder.taxonomyPath))
        for kind in ["components", "templates"] {
            let installed = library.releasesRoot.appendingPathComponent(kind, isDirectory: true)
            if FileManager.default.fileExists(atPath: installed.path) {
                try FileManager.default.copyItem(at: installed, to: root.appendingPathComponent(kind, isDirectory: true))
            }
        }
        try body(root)
    }
}

enum MarketplaceSubmissionError: LocalizedError, Equatable {
    case notPublishable(String)
    case invalid([MarketplaceDiagnostic])

    var errorDescription: String? {
        switch self {
        case .notPublishable(let message):
            message
        case .invalid(let diagnostics):
            "The submission does not pass validation:\n" + diagnostics.map(\.description).joined(separator: "\n")
        }
    }
}

private extension OverlayJSONValue {
    var objectValue: [String: OverlayJSONValue]? {
        if case .object(let value) = self { value } else { nil }
    }

    var stringValue: String? {
        if case .string(let value) = self { value } else { nil }
    }
}
