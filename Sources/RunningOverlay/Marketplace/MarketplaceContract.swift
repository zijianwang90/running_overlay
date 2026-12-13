import Foundation

/// The `ros.marketplace/1` distribution contract: listing manifests, the
/// activity taxonomy, featured collections and the generated catalog index.
/// See `docs/marketplace/protocol.md`. These types never enter project or
/// template files; they describe distribution only.
enum MarketplaceContract {
    static let schema = "ros.marketplace/1"
    static let componentSpec = "ros.component/0.1"
    static let supportedTemplateSchemas: Set<Int> = [2]
    static let reservedNamespace = "studio."
    static let communityNamespace = "community"

    static let slugPattern = "^[a-z0-9]+(-[a-z0-9]+)*$"
    static let listingIDPattern = "^community\\.[a-z0-9]+(-[a-z0-9]+)*\\.[a-z0-9]+(-[a-z0-9]+)*$"
    static let componentIDPattern = "^[a-z0-9]+(\\.[a-z0-9-]+)+$"
    static let versionPattern = "^(0|[1-9][0-9]*)\\.(0|[1-9][0-9]*)\\.(0|[1-9][0-9]*)$"
    static let hashPattern = "^sha256:[0-9a-f]{64}$"
    static let spdxPattern = "^[A-Za-z0-9.+-]+( (AND|OR|WITH) [A-Za-z0-9.+-]+)*$"

    static func matches(_ value: String, _ pattern: String) -> Bool {
        value.range(of: pattern, options: .regularExpression) != nil
    }

    /// Orders semantic versions numerically; callers validate the format first.
    static func versionPrecedes(_ lhs: String, _ rhs: String) -> Bool {
        let left = lhs.split(separator: ".").map { Int($0) ?? 0 }
        let right = rhs.split(separator: ".").map { Int($0) ?? 0 }
        return left.lexicographicallyPrecedes(right)
    }
}

// MARK: - Diagnostics

/// One validation failure, located by catalog-relative file and JSON field.
struct MarketplaceDiagnostic: Equatable, Sendable, CustomStringConvertible {
    var file: String
    var field: String
    var code: String
    var message: String

    var description: String {
        "\(file): \(field.isEmpty ? "-" : field): error[\(code)]: \(message)"
    }
}

struct MarketplaceValidationError: LocalizedError {
    var diagnostics: [MarketplaceDiagnostic]

    var errorDescription: String? {
        diagnostics.map(\.description).joined(separator: "\n")
    }
}

// MARK: - Shared value types

struct MarketplaceCreator: Codable, Equatable, Sendable {
    var id: String
    var name: String
}

/// Credit for an image asset. `component` names the embedded component that
/// owns the asset inside a template; it is absent for a component listing's
/// own `assets/` files.
struct MarketplaceCredit: Codable, Equatable, Sendable {
    var asset: String
    var component: String?
    var author: String
    var license: String
    var source: String?
}

/// Present only when the author explicitly publishes `prompt.md`.
struct MarketplacePrompt: Codable, Equatable, Sendable {
    var license: String
    var tool: String?
}

struct MarketplaceListingReference: Codable, Equatable, Hashable, Sendable {
    var id: String
    var version: String
}

struct MarketplaceCompatibility: Codable, Equatable, Sendable {
    var minAppVersion: String
    var componentSpec: String?
    var templateSchema: Int?
}

struct MarketplaceDataRequirements: Codable, Equatable, Sendable {
    var required: [String]
    var optional: [String]
}

struct MarketplaceArtifactFile: Codable, Equatable, Sendable {
    var path: String
    var size: Int
    var sha256: String
}

struct MarketplaceArtifact: Codable, Equatable, Sendable {
    var files: [MarketplaceArtifactFile]
    var sha256: String
}

struct MarketplaceDependency: Codable, Equatable, Hashable, Sendable {
    enum Source: String, Codable, Sendable {
        case bundled
        case marketplace
        case embedded
    }

    var source: Source
    var id: String
    var version: String
    /// Release artifact hash; marketplace dependencies only.
    var sha256: String?
    /// Canonical component digest; embedded dependencies only.
    var digest: String?
    /// SPDX license of the embedded definition; embedded dependencies only.
    var license: String?

    var key: String { "\(id)@\(version)" }
}

// MARK: - Listing manifest

struct MarketplaceListingManifest: Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case component
        case template
    }

    var kind: Kind
    var id: String
    var version: String
    var creator: MarketplaceCreator
    var name: String
    var description: String
    var activities: [String]
    var tags: [String]
    var license: String
    var credits: [MarketplaceCredit]
    var prompt: MarketplacePrompt?
    var remixOf: MarketplaceListingReference?
    var compatibility: MarketplaceCompatibility
    var dataRequirements: MarketplaceDataRequirements
    var artifact: MarketplaceArtifact
    var dependencies: [MarketplaceDependency]
}

// MARK: - Taxonomy and featured collections

struct MarketplaceActivityGroup: Codable, Equatable, Sendable {
    var id: String
    var name: String
}

struct MarketplaceActivity: Codable, Equatable, Sendable {
    var id: String
    var name: String
    var aliases: [String]?
    var groups: [String]?
}

struct MarketplaceActivityTaxonomy: Equatable, Sendable {
    var groups: [MarketplaceActivityGroup]
    var activities: [MarketplaceActivity]

    func activity(_ id: String) -> MarketplaceActivity? {
        activities.first { $0.id == id }
    }

    /// The catalog label for an activity, or a readable fallback for an ID
    /// this taxonomy does not know. An unknown ID never blocks a listing.
    func displayName(for id: String) -> String {
        if let activity = activity(id) { return activity.name }
        return Self.readableFallback(for: id)
    }

    /// Resolves a search term against IDs, names and aliases.
    func resolve(_ term: String) -> MarketplaceActivity? {
        let needle = term.lowercased()
        return activities.first { activity in
            activity.id == needle
                || activity.name.lowercased() == needle
                || (activity.aliases ?? []).contains { $0.lowercased() == needle }
        }
    }

    static func readableFallback(for id: String) -> String {
        let words = id.split(whereSeparator: { $0 == "-" || $0 == "_" || $0 == "." })
        guard !words.isEmpty else { return id }
        return words.map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
    }
}

struct MarketplaceCollection: Codable, Equatable, Sendable {
    var id: String
    var name: String
    var description: String?
    var items: [String]
}

// MARK: - Generated index

struct MarketplaceIndex: Codable, Equatable, Sendable {
    struct FileReference: Codable, Equatable, Sendable {
        var path: String
        var sha256: String
    }

    struct Artifact: Codable, Equatable, Sendable {
        var sha256: String
        var size: Int
        var files: [MarketplaceArtifactFile]
    }

    struct PromptReference: Codable, Equatable, Sendable {
        var path: String
        var license: String
        var tool: String?
    }

    struct TemplateSummary: Codable, Equatable, Sendable {
        var referenceResolution: MarketplaceResolution?
        var aspectRatio: String?
        var elementCount: Int
        var componentInstanceCount: Int
    }

    struct Listing: Codable, Equatable, Sendable {
        var type: MarketplaceListingManifest.Kind
        var id: String
        var version: String
        var creator: MarketplaceCreator
        var name: String
        var description: String
        var activities: [String]
        var tags: [String]
        var license: String
        var credits: [MarketplaceCredit]
        var path: String
        var manifest: FileReference
        var thumbnail: String
        var preview: String?
        var prompt: PromptReference?
        var remixOf: MarketplaceListingReference?
        var compatibility: MarketplaceCompatibility
        var dataRequirements: MarketplaceDataRequirements
        var artifact: Artifact
        var dependencies: [MarketplaceDependency]?
        var template: TemplateSummary?
    }

    var schema: String
    var type: String
    var activities: FileReference
    var featured: FileReference?
    var listings: [Listing]
}

struct MarketplaceResolution: Codable, Equatable, Sendable {
    var width: Int
    var height: Int
}
