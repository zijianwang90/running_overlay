import Foundation

/// Strict field-level reader for `ros.marketplace/1` JSON documents. Unknown
/// fields are errors so a typo never silently drops metadata.
struct MarketplaceJSONReader {
    let file: String
    private(set) var diagnostics: [MarketplaceDiagnostic] = []

    init(file: String) {
        self.file = file
    }

    mutating func error(_ field: String, _ code: String, _ message: String) {
        diagnostics.append(MarketplaceDiagnostic(file: file, field: field, code: code, message: message))
    }

    mutating func root(_ data: Data) -> [String: OverlayJSONValue]? {
        guard let value = try? OverlayJSONValue.decode(data) else {
            error("$", "json-invalid", "not valid JSON")
            return nil
        }
        guard case .object(let object) = value else {
            error("$", "field-invalid", "expected an object")
            return nil
        }
        return object
    }

    /// Reports unknown and missing keys; returns the object for further reads.
    mutating func object(
        _ value: OverlayJSONValue?,
        at path: String,
        allowed: Set<String>,
        required: Set<String>
    ) -> [String: OverlayJSONValue]? {
        guard let value else { return nil }
        guard case .object(let object) = value else {
            error(path, "field-invalid", "expected an object")
            return nil
        }
        for key in object.keys.sorted() where !allowed.contains(key) {
            error("\(path).\(key)", "field-unknown", "unknown field '\(key)'")
        }
        for key in required.sorted() where object[key] == nil {
            error("\(path).\(key)", "field-missing", "required field '\(key)' is missing")
        }
        return object
    }

    mutating func string(
        _ object: [String: OverlayJSONValue],
        _ key: String,
        at path: String,
        pattern: String? = nil,
        code: String = "field-invalid",
        expectation: String = "a non-empty string",
        maxLength: Int = 2000
    ) -> String? {
        guard let value = object[key] else { return nil }
        let field = "\(path).\(key)"
        guard case .string(let string) = value,
              !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              string.count <= maxLength else {
            error(field, "field-invalid", "expected \(expectation)")
            return nil
        }
        if let pattern, !MarketplaceContract.matches(string, pattern) {
            error(field, code, "'\(string)' is not \(expectation)")
            return nil
        }
        return string
    }

    mutating func integer(_ object: [String: OverlayJSONValue], _ key: String, at path: String) -> Int? {
        guard let value = object[key] else { return nil }
        guard case .number(let number) = value, number.rounded() == number, abs(number) < 1e12 else {
            error("\(path).\(key)", "field-invalid", "expected an integer")
            return nil
        }
        return Int(number)
    }

    /// A list of unique strings matching `pattern`, kept in authored order.
    mutating func stringArray(
        _ object: [String: OverlayJSONValue],
        _ key: String,
        at path: String,
        pattern: String,
        expectation: String,
        allowEmpty: Bool = true
    ) -> [String]? {
        guard let value = object[key] else { return nil }
        let field = "\(path).\(key)"
        guard case .array(let items) = value else {
            error(field, "field-invalid", "expected an array")
            return nil
        }
        if !allowEmpty && items.isEmpty {
            error(field, "field-invalid", "must not be empty")
        }
        var result: [String] = []
        for (index, item) in items.enumerated() {
            guard case .string(let string) = item, MarketplaceContract.matches(string, pattern) else {
                error("\(field)[\(index)]", "field-invalid", "expected \(expectation)")
                continue
            }
            if result.contains(string) {
                error("\(field)[\(index)]", "field-invalid", "duplicate value '\(string)'")
                continue
            }
            result.append(string)
        }
        return result
    }

    mutating func array(_ object: [String: OverlayJSONValue], _ key: String, at path: String) -> [OverlayJSONValue]? {
        guard let value = object[key] else { return nil }
        guard case .array(let items) = value else {
            error("\(path).\(key)", "field-invalid", "expected an array")
            return nil
        }
        return items
    }
}

enum MarketplaceManifestParser {
    static let listingKeys: Set<String> = [
        "schema", "type", "id", "version", "creator", "name", "description",
        "activities", "tags", "license", "credits", "prompt", "remixOf",
        "compatibility", "dataRequirements", "artifact", "dependencies"
    ]
    static let requiredListingKeys: Set<String> = [
        "schema", "type", "id", "version", "creator", "name", "description",
        "activities", "license", "compatibility", "dataRequirements", "artifact"
    ]

    /// Parses `manifest.json`. Returns nil when the manifest cannot describe a
    /// listing; field problems are reported through `reader` either way.
    static func parseListing(_ data: Data, reader: inout MarketplaceJSONReader) -> MarketplaceListingManifest? {
        guard let root = reader.root(data),
              let object = reader.object(.object(root), at: "$", allowed: listingKeys, required: requiredListingKeys),
              checkSchema(object, reader: &reader) else {
            return nil
        }

        let kindValue = reader.string(object, "type", at: "$")
        let kind = kindValue.flatMap(MarketplaceListingManifest.Kind.init(rawValue:))
        if kindValue != nil && kind == nil {
            reader.error("$.type", "field-invalid", "expected 'component' or 'template'")
        }

        var id = reader.string(object, "id", at: "$")
        if let candidate = id {
            if candidate.hasPrefix(MarketplaceContract.reservedNamespace) {
                reader.error("$.id", "id-reserved", "'studio.' is reserved for components bundled with the app")
                id = nil
            } else if !MarketplaceContract.matches(candidate, MarketplaceContract.listingIDPattern) {
                reader.error("$.id", "id-invalid", "'\(candidate)' must be 'community.<creator>.<slug>' in lowercase")
                id = nil
            }
        }
        let version = reader.string(
            object, "version", at: "$",
            pattern: MarketplaceContract.versionPattern,
            expectation: "a semantic version MAJOR.MINOR.PATCH"
        )

        var creator: MarketplaceCreator?
        if let fields = reader.object(object["creator"], at: "$.creator", allowed: ["id", "name"], required: ["id", "name"]),
           let creatorID = reader.string(fields, "id", at: "$.creator", pattern: MarketplaceContract.slugPattern, expectation: "a lowercase slug"),
           let creatorName = reader.string(fields, "name", at: "$.creator", maxLength: 120) {
            creator = MarketplaceCreator(id: creatorID, name: creatorName)
        }

        let name = reader.string(object, "name", at: "$", maxLength: 120)
        let description = reader.string(object, "description", at: "$", maxLength: 2000)
        let activities = reader.stringArray(
            object, "activities", at: "$",
            pattern: MarketplaceContract.slugPattern,
            expectation: "a lowercase activity ID",
            allowEmpty: false
        )
        let tags = reader.stringArray(
            object, "tags", at: "$",
            pattern: MarketplaceContract.slugPattern,
            expectation: "a lowercase tag"
        ) ?? []
        let license = reader.string(
            object, "license", at: "$",
            pattern: MarketplaceContract.spdxPattern,
            code: "license-missing",
            expectation: "an SPDX license expression"
        )
        if object["license"] == nil {
            reader.error("$.license", "license-missing", "listings must declare an SPDX license")
        }

        let credits = parseCredits(object, reader: &reader)
        let prompt = parsePrompt(object, reader: &reader)
        let remixOf = parseReference(object["remixOf"], at: "$.remixOf", reader: &reader)
        let compatibility = parseCompatibility(object, kind: kind, reader: &reader)
        let requirements = parseRequirements(object, reader: &reader)
        let artifact = parseArtifact(object, reader: &reader)

        var dependencies: [MarketplaceDependency] = []
        if kind == .component, object["dependencies"] != nil {
            reader.error("$.dependencies", "field-unknown", "component listings do not declare dependencies")
        } else if kind == .template {
            if object["dependencies"] == nil {
                reader.error("$.dependencies", "field-missing", "template listings must declare dependencies")
            }
            dependencies = parseDependencies(object, reader: &reader)
        }

        guard let kind, let id, let version, let creator, let name, let description,
              let activities, let license, let compatibility, let requirements, let artifact else {
            return nil
        }
        return MarketplaceListingManifest(
            kind: kind, id: id, version: version, creator: creator,
            name: name, description: description, activities: activities, tags: tags,
            license: license, credits: credits, prompt: prompt, remixOf: remixOf,
            compatibility: compatibility, dataRequirements: requirements,
            artifact: artifact, dependencies: dependencies
        )
    }

    static func checkSchema(_ object: [String: OverlayJSONValue], reader: inout MarketplaceJSONReader) -> Bool {
        guard case .string(let schema)? = object["schema"] else {
            if object["schema"] != nil {
                reader.error("$.schema", "field-invalid", "expected a string")
            }
            return false
        }
        guard schema == MarketplaceContract.schema else {
            reader.error("$.schema", "schema-unsupported", "unsupported schema '\(schema)'; expected '\(MarketplaceContract.schema)'")
            return false
        }
        return true
    }

    private static func parseCredits(_ object: [String: OverlayJSONValue], reader: inout MarketplaceJSONReader) -> [MarketplaceCredit] {
        guard let items = reader.array(object, "credits", at: "$") else { return [] }
        var credits: [MarketplaceCredit] = []
        for (index, item) in items.enumerated() {
            let path = "$.credits[\(index)]"
            guard let fields = reader.object(
                item, at: path,
                allowed: ["asset", "component", "author", "license", "source"],
                required: ["asset", "author", "license"]
            ) else { continue }
            let asset = reader.string(fields, "asset", at: path, pattern: "^assets/[A-Za-z0-9._-]+\\.(png|jpg|jpeg)$", expectation: "an 'assets/<name>.png|jpg|jpeg' path")
            let component = reader.string(fields, "component", at: path, pattern: MarketplaceContract.componentIDPattern, expectation: "a component ID")
            let author = reader.string(fields, "author", at: path, maxLength: 200)
            let license = reader.string(fields, "license", at: path, pattern: MarketplaceContract.spdxPattern, code: "license-missing", expectation: "an SPDX license expression")
            let source = reader.string(fields, "source", at: path, pattern: "^https://", expectation: "an https URL")
            if let asset, let author, let license {
                credits.append(MarketplaceCredit(asset: asset, component: component, author: author, license: license, source: source))
            }
        }
        return credits
    }

    private static func parsePrompt(_ object: [String: OverlayJSONValue], reader: inout MarketplaceJSONReader) -> MarketplacePrompt? {
        guard let fields = reader.object(object["prompt"], at: "$.prompt", allowed: ["license", "tool"], required: ["license"]),
              let license = reader.string(fields, "license", at: "$.prompt", pattern: MarketplaceContract.spdxPattern, code: "license-missing", expectation: "an SPDX license expression") else {
            return nil
        }
        return MarketplacePrompt(license: license, tool: reader.string(fields, "tool", at: "$.prompt", maxLength: 80))
    }

    static func parseReference(
        _ value: OverlayJSONValue?,
        at path: String,
        reader: inout MarketplaceJSONReader
    ) -> MarketplaceListingReference? {
        guard let fields = reader.object(value, at: path, allowed: ["id", "version"], required: ["id", "version"]),
              let id = reader.string(fields, "id", at: path, pattern: MarketplaceContract.listingIDPattern, code: "id-invalid", expectation: "a listing ID"),
              let version = reader.string(fields, "version", at: path, pattern: MarketplaceContract.versionPattern, expectation: "a semantic version") else {
            return nil
        }
        return MarketplaceListingReference(id: id, version: version)
    }

    private static func parseCompatibility(
        _ object: [String: OverlayJSONValue],
        kind: MarketplaceListingManifest.Kind?,
        reader: inout MarketplaceJSONReader
    ) -> MarketplaceCompatibility? {
        let path = "$.compatibility"
        let kindKey = kind == .template ? "templateSchema" : "componentSpec"
        guard let fields = reader.object(
            object["compatibility"], at: path,
            allowed: ["minAppVersion", kindKey],
            required: ["minAppVersion", kindKey]
        ), let minimum = reader.string(fields, "minAppVersion", at: path, pattern: MarketplaceContract.versionPattern, expectation: "a semantic version") else {
            return nil
        }
        if kind == .template {
            guard let schema = reader.integer(fields, "templateSchema", at: path) else { return nil }
            guard MarketplaceContract.supportedTemplateSchemas.contains(schema) else {
                reader.error("\(path).templateSchema", "schema-unsupported", "template schema \(schema) is not supported")
                return nil
            }
            return MarketplaceCompatibility(minAppVersion: minimum, templateSchema: schema)
        }
        guard let spec = reader.string(fields, "componentSpec", at: path) else { return nil }
        guard spec == MarketplaceContract.componentSpec else {
            reader.error("\(path).componentSpec", "schema-unsupported", "component spec '\(spec)' is not supported")
            return nil
        }
        return MarketplaceCompatibility(minAppVersion: minimum, componentSpec: spec)
    }

    private static func parseRequirements(_ object: [String: OverlayJSONValue], reader: inout MarketplaceJSONReader) -> MarketplaceDataRequirements? {
        let path = "$.dataRequirements"
        guard let fields = reader.object(object["dataRequirements"], at: path, allowed: ["required", "optional"], required: ["required", "optional"]) else {
            return nil
        }
        let pattern = "^[a-z][A-Za-z0-9]*(\\.[A-Za-z0-9]+)*$"
        guard let required = reader.stringArray(fields, "required", at: path, pattern: pattern, expectation: "a signal ID"),
              let optional = reader.stringArray(fields, "optional", at: path, pattern: pattern, expectation: "a signal ID") else {
            return nil
        }
        for signal in optional where required.contains(signal) {
            reader.error("\(path).optional", "field-invalid", "'\(signal)' is listed as both required and optional")
        }
        return MarketplaceDataRequirements(required: required, optional: optional)
    }

    private static func parseArtifact(_ object: [String: OverlayJSONValue], reader: inout MarketplaceJSONReader) -> MarketplaceArtifact? {
        let path = "$.artifact"
        guard let fields = reader.object(object["artifact"], at: path, allowed: ["files", "sha256"], required: ["files", "sha256"]),
              let items = reader.array(fields, "files", at: path) else {
            return nil
        }
        var files: [MarketplaceArtifactFile] = []
        for (index, item) in items.enumerated() {
            let filePath = "\(path).files[\(index)]"
            guard let entry = reader.object(item, at: filePath, allowed: ["path", "size", "sha256"], required: ["path", "size", "sha256"]),
                  let relative = reader.string(entry, "path", at: filePath),
                  let size = reader.integer(entry, "size", at: filePath),
                  let hash = reader.string(entry, "sha256", at: filePath, pattern: MarketplaceContract.hashPattern, expectation: "'sha256:' followed by 64 lowercase hex digits") else {
                continue
            }
            files.append(MarketplaceArtifactFile(path: relative, size: size, sha256: hash))
        }
        guard let hash = reader.string(fields, "sha256", at: path, pattern: MarketplaceContract.hashPattern, expectation: "'sha256:' followed by 64 lowercase hex digits") else {
            return nil
        }
        return MarketplaceArtifact(files: files, sha256: hash)
    }

    private static func parseDependencies(_ object: [String: OverlayJSONValue], reader: inout MarketplaceJSONReader) -> [MarketplaceDependency] {
        guard let items = reader.array(object, "dependencies", at: "$") else { return [] }
        var dependencies: [MarketplaceDependency] = []
        for (index, item) in items.enumerated() {
            let path = "$.dependencies[\(index)]"
            guard case .object(let raw) = item,
                  case .string(let sourceName)? = raw["source"],
                  let source = MarketplaceDependency.Source(rawValue: sourceName) else {
                reader.error("\(path).source", "field-invalid", "expected 'bundled', 'marketplace' or 'embedded'")
                continue
            }
            let extra: Set<String> = switch source {
            case .bundled: []
            case .marketplace: ["sha256"]
            case .embedded: ["digest", "license"]
            }
            guard let fields = reader.object(item, at: path, allowed: Set(["source", "id", "version"]).union(extra), required: Set(["source", "id", "version"]).union(extra)),
                  let id = reader.string(fields, "id", at: path, pattern: MarketplaceContract.componentIDPattern, code: "id-invalid", expectation: "a component ID"),
                  let version = reader.string(fields, "version", at: path, pattern: MarketplaceContract.versionPattern, expectation: "a semantic version") else {
                continue
            }
            let hashExpectation = "'sha256:' followed by 64 lowercase hex digits"
            var dependency = MarketplaceDependency(source: source, id: id, version: version)
            switch source {
            case .bundled:
                break
            case .marketplace:
                guard let hash = reader.string(fields, "sha256", at: path, pattern: MarketplaceContract.hashPattern, expectation: hashExpectation) else { continue }
                dependency.sha256 = hash
            case .embedded:
                guard let digest = reader.string(fields, "digest", at: path, pattern: MarketplaceContract.hashPattern, expectation: hashExpectation),
                      let license = reader.string(fields, "license", at: path, pattern: MarketplaceContract.spdxPattern, code: "license-missing", expectation: "an SPDX license expression") else { continue }
                dependency.digest = digest
                dependency.license = license
            }
            dependencies.append(dependency)
        }
        return dependencies
    }

    // MARK: Taxonomy and featured

    static func parseTaxonomy(_ data: Data, reader: inout MarketplaceJSONReader) -> MarketplaceActivityTaxonomy? {
        guard let root = reader.root(data),
              let object = reader.object(.object(root), at: "$", allowed: ["schema", "type", "groups", "activities"], required: ["schema", "type", "activities"]),
              checkSchema(object, reader: &reader) else {
            return nil
        }
        if case .string(let type)? = object["type"], type != "activities" {
            reader.error("$.type", "field-invalid", "expected 'activities'")
        }
        var groups: [MarketplaceActivityGroup] = []
        for (index, item) in (reader.array(object, "groups", at: "$") ?? []).enumerated() {
            let path = "$.groups[\(index)]"
            guard let fields = reader.object(item, at: path, allowed: ["id", "name"], required: ["id", "name"]),
                  let id = reader.string(fields, "id", at: path, pattern: MarketplaceContract.slugPattern, expectation: "a lowercase group ID"),
                  let name = reader.string(fields, "name", at: path, maxLength: 80) else { continue }
            if groups.contains(where: { $0.id == id }) {
                reader.error("\(path).id", "taxonomy-invalid", "duplicate group '\(id)'")
                continue
            }
            groups.append(MarketplaceActivityGroup(id: id, name: name))
        }
        var activities: [MarketplaceActivity] = []
        for (index, item) in (reader.array(object, "activities", at: "$") ?? []).enumerated() {
            let path = "$.activities[\(index)]"
            guard let fields = reader.object(item, at: path, allowed: ["id", "name", "aliases", "groups"], required: ["id", "name"]),
                  let id = reader.string(fields, "id", at: path, pattern: MarketplaceContract.slugPattern, expectation: "a lowercase activity ID"),
                  let name = reader.string(fields, "name", at: path, maxLength: 80) else { continue }
            let aliases = reader.stringArray(fields, "aliases", at: path, pattern: "^[^\\s].{0,79}$", expectation: "a short alias")
            let memberOf = reader.stringArray(fields, "groups", at: path, pattern: MarketplaceContract.slugPattern, expectation: "a group ID")
            for group in memberOf ?? [] where !groups.contains(where: { $0.id == group }) {
                reader.error("\(path).groups", "taxonomy-invalid", "unknown group '\(group)'")
            }
            if activities.contains(where: { $0.id == id }) {
                reader.error("\(path).id", "taxonomy-invalid", "duplicate activity '\(id)'")
                continue
            }
            activities.append(MarketplaceActivity(id: id, name: name, aliases: aliases, groups: memberOf))
        }
        let ids = Set(activities.map(\.id))
        for (index, activity) in activities.enumerated() {
            for alias in activity.aliases ?? [] where ids.contains(alias.lowercased()) && alias.lowercased() != activity.id {
                reader.error("$.activities[\(index)].aliases", "taxonomy-invalid", "alias '\(alias)' collides with another activity ID")
            }
        }
        return MarketplaceActivityTaxonomy(groups: groups, activities: activities)
    }

    static func parseFeatured(_ data: Data, reader: inout MarketplaceJSONReader) -> [MarketplaceCollection]? {
        guard let root = reader.root(data),
              let object = reader.object(.object(root), at: "$", allowed: ["schema", "type", "collections"], required: ["schema", "type", "collections"]),
              checkSchema(object, reader: &reader) else {
            return nil
        }
        if case .string(let type)? = object["type"], type != "featured" {
            reader.error("$.type", "field-invalid", "expected 'featured'")
        }
        var collections: [MarketplaceCollection] = []
        for (index, item) in (reader.array(object, "collections", at: "$") ?? []).enumerated() {
            let path = "$.collections[\(index)]"
            guard let fields = reader.object(item, at: path, allowed: ["id", "name", "description", "items"], required: ["id", "name", "items"]),
                  let id = reader.string(fields, "id", at: path, pattern: MarketplaceContract.slugPattern, expectation: "a lowercase collection ID"),
                  let name = reader.string(fields, "name", at: path, maxLength: 80),
                  let items = reader.stringArray(fields, "items", at: path, pattern: MarketplaceContract.listingIDPattern, expectation: "a listing ID", allowEmpty: false) else { continue }
            if collections.contains(where: { $0.id == id }) {
                reader.error("\(path).id", "field-invalid", "duplicate collection '\(id)'")
                continue
            }
            collections.append(MarketplaceCollection(
                id: id, name: name,
                description: reader.string(fields, "description", at: path, maxLength: 500),
                items: items
            ))
        }
        return collections
    }
}
