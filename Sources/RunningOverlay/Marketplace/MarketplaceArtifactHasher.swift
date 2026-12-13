import Foundation

/// Release artifact identity for `ros.marketplace/1`.
///
/// A release is the set of files in its directory except `manifest.json`.
/// Each file is hashed as `sha256:<64 lowercase hex>`. The release hash is the
/// SHA-256 of UTF-8 lines `<path>\t<size>\t<file sha256>\n`, one per file,
/// sorted by path byte order. Directory order, timestamps and archive
/// metadata cannot affect it, and any byte change in any file (including an
/// image) changes it. This is separate from the canonical component digest.
enum MarketplaceArtifactHasher {
    static let manifestName = "manifest.json"
    static let maximumFileCount = 64
    static let segmentPattern = "^[A-Za-z0-9][A-Za-z0-9._-]*$"

    static func sha256(_ data: Data) -> String {
        OverlayComponentDigest.sha256(of: data)
    }

    static func entries(for files: [String: Data]) -> [MarketplaceArtifactFile] {
        files
            .filter { $0.key != manifestName }
            .map { MarketplaceArtifactFile(path: $0.key, size: $0.value.count, sha256: sha256($0.value)) }
            .sorted { $0.path.utf8.lexicographicallyPrecedes($1.path.utf8) }
    }

    static func artifact(for files: [String: Data]) -> MarketplaceArtifact {
        let entries = entries(for: files)
        return MarketplaceArtifact(files: entries, sha256: aggregate(entries))
    }

    static func aggregate(_ entries: [MarketplaceArtifactFile]) -> String {
        let sorted = entries.sorted { $0.path.utf8.lexicographicallyPrecedes($1.path.utf8) }
        let lines = sorted.map { "\($0.path)\t\($0.size)\t\($0.sha256)\n" }.joined()
        return sha256(Data(lines.utf8))
    }

    static func isSafeRelativePath(_ path: String) -> Bool {
        let segments = path.split(separator: "/", omittingEmptySubsequences: false)
        return !segments.isEmpty
            && segments.count <= 2
            && segments.allSatisfy { MarketplaceContract.matches(String($0), segmentPattern) && $0 != ".." }
    }

    /// Reads every regular file under a release directory, keyed by relative
    /// path. Symbolic links, hidden files and unsafe names are reported, never
    /// followed or read.
    static func readRelease(
        at directory: URL,
        displayPath: String,
        diagnostics: inout [MarketplaceDiagnostic]
    ) -> [String: Data] {
        var files: [String: Data] = [:]
        var found: [MarketplaceDiagnostic] = []
        defer { diagnostics += found }
        func visit(_ url: URL, prefix: String, depth: Int) {
            let names = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
            for name in names.sorted() {
                let relative = prefix.isEmpty ? name : "\(prefix)/\(name)"
                let child = url.appendingPathComponent(name)
                let report = { (code: String, message: String) in
                    found.append(MarketplaceDiagnostic(
                        file: "\(displayPath)/\(relative)", field: "", code: code, message: message
                    ))
                }
                let values = try? child.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey, .isRegularFileKey])
                if values?.isSymbolicLink == true {
                    report("file-unsafe", "symbolic links are not allowed")
                    continue
                }
                guard MarketplaceContract.matches(name, segmentPattern) else {
                    report("file-unsafe", "hidden or unsafe file name")
                    continue
                }
                if values?.isDirectory == true {
                    if depth == 0 {
                        visit(child, prefix: relative, depth: depth + 1)
                    } else {
                        report("file-unsafe", "nested directories are not allowed")
                    }
                    continue
                }
                guard values?.isRegularFile == true else {
                    report("file-unsafe", "not a regular file")
                    continue
                }
                guard files.count < maximumFileCount else {
                    report("file-too-large", "a release may contain at most \(maximumFileCount) files")
                    return
                }
                guard let data = try? Data(contentsOf: child) else {
                    report("file-missing", "cannot read file")
                    continue
                }
                files[relative] = data
            }
        }
        visit(directory, prefix: "", depth: 0)
        return files
    }
}
