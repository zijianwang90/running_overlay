import Foundation
import SwiftUI

/// Snapshot of the four user-tunable interval kind colors. Safe to read from
/// non-main contexts during export.
struct IntervalKindColorPalette: Equatable {
    var warmup: OverlayColor
    var active: OverlayColor
    var rest: OverlayColor
    var cooldown: OverlayColor

    /// Unified default interval phase colors shared across the timeline,
    /// HUD bar, countdown ring, and work summary overlays.
    static let `default` = IntervalKindColorPalette(
        warmup: OverlayColor(red: 242.0 / 255, green: 201.0 / 255, blue: 76.0 / 255, alpha: 1),
        active: OverlayColor(red: 255.0 / 255, green: 138.0 / 255, blue: 30.0 / 255, alpha: 1),
        rest: OverlayColor(red: 59.0 / 255, green: 130.0 / 255, blue: 246.0 / 255, alpha: 1),
        cooldown: OverlayColor(red: 139.0 / 255, green: 92.0 / 255, blue: 246.0 / 255, alpha: 1)
    )

    func color(for kind: LapKind) -> OverlayColor? {
        switch kind {
        case .warmup: warmup
        case .active: active
        case .rest: rest
        case .cooldown: cooldown
        case .unknown: nil
        }
    }
}

@MainActor
@Observable
final class IntervalKindColorPreferences {
    static let shared = IntervalKindColorPreferences()

    nonisolated private static let storageKey = "intervalKindColors.palette.v1"

    var warmupColor: OverlayColor { didSet { persist() } }
    var activeColor: OverlayColor { didSet { persist() } }
    var restColor: OverlayColor { didSet { persist() } }
    var cooldownColor: OverlayColor { didSet { persist() } }

    private init() {
        let stored = Self.loadPersistedPalette() ?? .default
        warmupColor = stored.warmup
        activeColor = stored.active
        restColor = stored.rest
        cooldownColor = stored.cooldown
    }

    var palette: IntervalKindColorPalette {
        IntervalKindColorPalette(
            warmup: warmupColor,
            active: activeColor,
            rest: restColor,
            cooldown: cooldownColor
        )
    }

    func resetToDefaults() {
        let d = IntervalKindColorPalette.default
        warmupColor = d.warmup
        activeColor = d.active
        restColor = d.rest
        cooldownColor = d.cooldown
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(palette) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }

    nonisolated static func currentSnapshot() -> IntervalKindColorPalette {
        loadPersistedPalette() ?? .default
    }

    nonisolated private static func loadPersistedPalette() -> IntervalKindColorPalette? {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let palette = try? JSONDecoder().decode(IntervalKindColorPalette.self, from: data) else {
            return nil
        }
        return palette
    }
}

extension IntervalKindColorPalette: Codable {}
