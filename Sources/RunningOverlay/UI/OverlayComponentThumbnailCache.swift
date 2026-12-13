import AppKit
import Foundation
import SwiftUI

/// Renders and caches real preview thumbnails for built-in Overlay Pool tiles
/// using the shared synthetic workout fixture. Falls back cleanly to SF Symbols
/// on SDK-free builds where Skia is not linked.
@MainActor
final class OverlayComponentThumbnailCache: ObservableObject {
    static let shared = OverlayComponentThumbnailCache()

    @Published private(set) var images: [String: NSImage] = [:]
    private var inFlight: Set<String> = []

    /// Representative sample timestamp in the synthetic workout fixture
    /// (mid-work interval so HUD, timeline, countdown and metrics all show live data).
    nonisolated static let sampleElapsedTime: TimeInterval = 420

    /// Returns parameter overrides used when rendering a library item's thumbnail.
    static func thumbnailParameters(for item: OverlayComponentLibraryItem) -> [String: OverlayJSONValue] {
        var params = item.parameters
        if item.resourceName == "interval-work-summary" {
            params["previewSummary"] = .boolean(true)
        }
        return params
    }

    func image(for item: OverlayComponentLibraryItem) -> NSImage? {
        if let cached = images[item.id] {
            return cached
        }
        requestThumbnailIfNeeded(for: item)
        return nil
    }

    private func requestThumbnailIfNeeded(for item: OverlayComponentLibraryItem) {
        #if canImport(CSkiaBridge)
        guard !inFlight.contains(item.id) else { return }
        inFlight.insert(item.id)
        let itemID = item.id
        let params = Self.thumbnailParameters(for: item)
        Task.detached(priority: .utility) {
            let pngData = Self.renderThumbnailPNG(item: item, parameters: params)
            await MainActor.run {
                self.inFlight.remove(itemID)
                if let pngData, let rendered = NSImage(data: pngData) {
                    self.images[itemID] = rendered
                }
            }
        }
        #else
        _ = item
        #endif
    }

    #if canImport(CSkiaBridge)
    private nonisolated static func renderThumbnailPNG(
        item: OverlayComponentLibraryItem,
        parameters: [String: OverlayJSONValue]
    ) -> Data? {
        guard let reference = try? OverlayComponentLibrary.reference(for: item),
              let definition = OverlayComponentRegistry.definition(for: reference) else {
            return nil
        }
        let validated = (try? ComponentCommandRunner.validatedParameters(parameters, definition: definition)) ?? parameters
        let activity = ComponentAuthoringFixture.workout()
        guard let result = try? ComponentCommandRunner.renderPNG(
            reference: reference,
            parameters: validated,
            activity: activity,
            elapsedTime: sampleElapsedTime,
            weather: ComponentAuthoringFixture.weather,
            scale: 1
        ) else {
            return nil
        }
        return result.png
    }
    #endif
}
