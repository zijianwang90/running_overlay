import Foundation

/// Where an editable draft came from. Recorded locally when the author
/// duplicates an installed Marketplace component, so a later submission
/// declares `remixOf` and keeps the original license and credits.
struct MarketplaceRemixOrigin: Codable, Equatable, Sendable {
    var listingId: String
    var version: String
    var name: String
    var creator: String
    var license: String

    var reference: MarketplaceListingReference {
        MarketplaceListingReference(id: listingId, version: version)
    }
}

/// `remixes.json` in the Marketplace folder: draft component ID → origin.
/// Local metadata only; it never enters a project or a draft document.
struct MarketplaceRemixRegistry: Sendable {
    let url: URL

    init(library: MarketplaceLibrary) {
        url = library.root.appendingPathComponent("remixes.json")
    }

    func origins() -> [String: MarketplaceRemixOrigin] {
        guard let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: MarketplaceRemixOrigin].self, from: data)) ?? [:]
    }

    func origin(forComponentID id: String) -> MarketplaceRemixOrigin? {
        origins()[id]
    }

    func record(_ origin: MarketplaceRemixOrigin, forComponentID id: String) throws {
        var all = origins()
        all[id] = origin
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(all).write(to: url, options: .atomic)
    }
}

/// Duplicate and Remix with AI for installed components (Marketplace M5).
enum MarketplaceRemix {
    struct Result: Equatable {
        var draft: ComponentDraft
        var componentID: String
        var origin: MarketplaceRemixOrigin
    }

    /// Copies an installed component into the drafts folder with a fresh
    /// `user.` ID and version 1.0.0, keeping its parameters, assets and
    /// license, and records where it came from.
    @discardableResult
    static func duplicate(
        _ item: MarketplaceLibrary.Item,
        name: String,
        library: MarketplaceLibrary,
        drafts: ComponentDraftStore,
        registry: MarketplaceRemixRegistry? = nil
    ) throws -> Result {
        guard item.type == .component else { throw MarketplaceLibraryError.notInstalled(item.key) }
        let release = try library.loadRelease(item)
        guard let data = release.files["component.json"],
              case .object(var definition) = try OverlayJSONValue.decode(data) else {
            throw MarketplaceLibraryError.corrupt(item.key)
        }
        let componentID = "user.\(UUID().uuidString.lowercased())"
        definition["id"] = .string(componentID)
        definition["version"] = .string("1.0.0")
        definition["name"] = .string(name)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let document = try encoder.encode(OverlayJSONValue.object(definition))
        let assets = release.files.filter { $0.key.hasPrefix("assets/") }
        let draft = try drafts.saveNew(name: name, data: document, assets: assets)
        let origin = MarketplaceRemixOrigin(
            listingId: item.id,
            version: item.version,
            name: release.manifest.name,
            creator: release.manifest.creator.name,
            license: release.manifest.license
        )
        try (registry ?? MarketplaceRemixRegistry(library: library)).record(origin, forComponentID: componentID)
        return Result(draft: draft, componentID: componentID, origin: origin)
    }

    /// A first message for the author's AI client. It names the draft to
    /// edit and the attribution to keep; the author adds the goal.
    static func aiPrompt(for result: Result) -> String {
        """
        Using the running-overlay MCP tools, edit my component draft "\(result.draft.id)" \
        (id \(result.componentID)). Read it with get_draft, preview it with render_component, \
        and save changes with save_draft under the same name. Keep the id.

        It is a remix of "\(result.origin.name)" by \(result.origin.creator) \
        (\(result.origin.listingId) \(result.origin.version)), licensed \(result.origin.license). \
        Keep the license and the credits for its images.

        What I want to change:

        """
    }

    // MARK: - Reporting

    static let contentRepository = URL(string: "https://github.com/zijianwang90/running-overlay-marketplace")!

    /// The content repository's report form, prefilled with public listing
    /// identity only.
    static func reportURL(id: String, version: String) -> URL {
        var components = URLComponents(url: contentRepository.appendingPathComponent("issues/new"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "template", value: "report.yml"),
            URLQueryItem(name: "title", value: "Report: \(id) \(version)"),
            URLQueryItem(name: "listing", value: id),
            URLQueryItem(name: "version", value: version)
        ]
        return components.url!
    }
}
