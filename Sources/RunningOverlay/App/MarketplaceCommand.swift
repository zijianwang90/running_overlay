import Foundation

/// Offline Marketplace catalog (M1) and local library (M2) commands.
///
/// ```
/// RunningOverlay --marketplace-validate <catalog> [--marketplace-previous <index.json>]
/// RunningOverlay --marketplace-build <catalog> --marketplace-output <index.json> [--marketplace-previous <index.json>]
/// RunningOverlay --marketplace-describe <release-dir> [--marketplace-catalog <catalog>]
/// RunningOverlay --marketplace-install <id@version> --marketplace-catalog <catalog> [--marketplace-library <dir>]
/// RunningOverlay --marketplace-uninstall <id@version> [--marketplace-library <dir>]
/// RunningOverlay --marketplace-list [--marketplace-library <dir>]
/// ```
///
/// None of these commands access the network.
enum MarketplaceCLICommand: Equatable {
    case validate(root: URL, previous: URL?)
    case build(root: URL, output: URL, previous: URL?)
    case describe(release: URL, catalog: URL?)
    case install(id: String, version: String, catalog: URL, library: URL?)
    case uninstall(id: String, version: String, library: URL?)
    case list(library: URL?)

    static func parse(arguments: [String] = CommandLine.arguments) throws -> MarketplaceCLICommand? {
        var values: [String: String] = [:]
        let options: Set<String> = [
            "--marketplace-validate", "--marketplace-build", "--marketplace-describe",
            "--marketplace-output", "--marketplace-previous", "--marketplace-catalog",
            "--marketplace-install", "--marketplace-uninstall", "--marketplace-library"
        ]
        var index = 1
        while index < arguments.count {
            let argument = arguments[index]
            if options.contains(argument) {
                index += 1
                guard index < arguments.count else { throw ComponentCLIError.missingValue(argument) }
                values[argument] = arguments[index]
            }
            index += 1
        }
        let url = { (key: String) in values[key].map(resolvedURL) }
        if let root = url("--marketplace-validate") {
            return .validate(root: root, previous: url("--marketplace-previous"))
        }
        if let root = url("--marketplace-build") {
            guard let output = url("--marketplace-output") else {
                throw ComponentCLIError.missingValue("--marketplace-output")
            }
            return .build(root: root, output: output, previous: url("--marketplace-previous"))
        }
        if let release = url("--marketplace-describe") {
            return .describe(release: release, catalog: url("--marketplace-catalog"))
        }
        if let value = values["--marketplace-install"] {
            let (id, version) = try listingKey(value)
            guard let catalog = url("--marketplace-catalog") else {
                throw ComponentCLIError.missingValue("--marketplace-catalog")
            }
            return .install(id: id, version: version, catalog: catalog, library: url("--marketplace-library"))
        }
        if let value = values["--marketplace-uninstall"] {
            let (id, version) = try listingKey(value)
            return .uninstall(id: id, version: version, library: url("--marketplace-library"))
        }
        if arguments.dropFirst().contains("--marketplace-list") {
            return .list(library: url("--marketplace-library"))
        }
        return nil
    }

    private static func listingKey(_ value: String) throws -> (String, String) {
        let parts = value.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else {
            throw ComponentCLIError.missingValue("<id@version>")
        }
        return (String(parts[0]), String(parts[1]))
    }

    private static func resolvedURL(for path: String) -> URL {
        let expanded = NSString(string: path).expandingTildeInPath
        if expanded.hasPrefix("/") {
            return URL(fileURLWithPath: expanded)
        }
        return URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(expanded)
    }
}

enum MarketplaceCommandRunner {
    static func run(_ command: MarketplaceCLICommand) -> Int32 {
        switch command {
        case .validate(let root, let previous), .build(let root, _, let previous):
            let previousData: Data?
            if let previous {
                guard let data = try? Data(contentsOf: previous) else {
                    fputs("[RunningOverlay] Cannot read previous index \(previous.path).\n", stderr)
                    return 1
                }
                previousData = data
            } else {
                previousData = nil
            }
            let result = MarketplaceCatalogBuilder.build(root: root, previousIndex: previousData)
            guard result.diagnostics.isEmpty, let data = result.indexData, let index = result.index else {
                for diagnostic in result.diagnostics {
                    fputs("\(diagnostic)\n", stderr)
                }
                fputs("Catalog invalid: \(result.diagnostics.count) error(s).\n", stderr)
                return 1
            }
            if case .build(_, let output, _) = command {
                do {
                    try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try data.write(to: output, options: .atomic)
                } catch {
                    fputs("[RunningOverlay] Cannot write \(output.path): \(error.localizedDescription)\n", stderr)
                    return 1
                }
                print("Wrote \(output.lastPathComponent) (\(MarketplaceArtifactHasher.sha256(data)))")
            }
            print("Valid catalog: \(index.listings.count) listing(s)")
            let changes = result.changes
            if previous != nil {
                print("Unchanged: \(changes.unchanged.count)")
                print("Removed: \(changes.removed.isEmpty ? "none" : changes.removed.joined(separator: ", "))")
            }
            print("Added: \(changes.added.isEmpty ? "none" : changes.added.joined(separator: ", "))")
            return 0

        case .describe(let release, let catalog):
            let result = MarketplaceCatalogBuilder.describe(release: release, catalogRoot: catalog)
            for diagnostic in result.diagnostics {
                fputs("\(diagnostic)\n", stderr)
            }
            guard let data = result.data, let text = String(data: data, encoding: .utf8) else { return 1 }
            print(text)
            return result.diagnostics.isEmpty ? 0 : 1

        case .install(let id, let version, let catalog, let libraryRoot):
            let library = libraryRoot.map(MarketplaceLibrary.init(root:)) ?? MarketplaceLibrary()
            do {
                let indexURL = catalog.appendingPathComponent(MarketplaceCatalogBuilder.indexPath)
                let index = try MarketplaceInstaller.decodeIndex(Data(contentsOf: indexURL))
                let result = try MarketplaceInstaller.install(
                    id: id, version: version, index: index,
                    source: MarketplaceDirectorySource(root: catalog), library: library
                )
                print("Installed: \(result.installed.isEmpty ? "none (already installed)" : result.installed.joined(separator: ", "))")
                if !result.reused.isEmpty {
                    print("Reused: \(result.reused.joined(separator: ", "))")
                }
                return 0
            } catch {
                fputs("[RunningOverlay] Install failed: \(error.localizedDescription)\n", stderr)
                return 1
            }

        case .uninstall(let id, let version, let libraryRoot):
            let library = libraryRoot.map(MarketplaceLibrary.init(root:)) ?? MarketplaceLibrary()
            do {
                let removed = try library.uninstall(id: id, version: version)
                print("Removed: \(removed.isEmpty ? "none (still required by an installed template)" : removed.joined(separator: ", "))")
                return 0
            } catch {
                fputs("[RunningOverlay] Uninstall failed: \(error.localizedDescription)\n", stderr)
                return 1
            }

        case .list(let libraryRoot):
            let library = libraryRoot.map(MarketplaceLibrary.init(root:)) ?? MarketplaceLibrary()
            do {
                let items = try library.items()
                if items.isEmpty {
                    print("No Marketplace items installed.")
                }
                for item in items {
                    let role = item.explicit ? "installed" : "dependency"
                    print("\(item.type.rawValue)\t\(item.key)\t\(role)\t\(item.sha256)")
                }
                return 0
            } catch {
                fputs("[RunningOverlay] Cannot read the Marketplace library: \(error.localizedDescription)\n", stderr)
                return 1
            }
        }
    }
}
