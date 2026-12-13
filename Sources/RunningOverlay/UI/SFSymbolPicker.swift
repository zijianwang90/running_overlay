import AppKit

@MainActor
enum SFSymbolCatalog {
    static let allNames: [String] = loadSymbolNames()
    static let sportFirstNames: [String] = uniqueNames(sportNames + preferredNames + allNames)
    private static var renderableCache: [String: Bool] = [:]

    static func search(_ query: String, limit: Int = 240) -> [String] {
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if normalized.isEmpty {
            return Array(sportFirstNames.prefix(limit))
        }

        var exact: [String] = []
        var prefixed: [String] = []
        var contained: [String] = []

        for name in allNames {
            let searchable = name.lowercased()
            if searchable == normalized {
                exact.append(name)
            } else if searchable.hasPrefix(normalized) {
                prefixed.append(name)
            } else if searchable.contains(normalized) {
                contained.append(name)
            }
            if exact.count + prefixed.count + contained.count >= limit * 4 {
                break
            }
        }

        let ranked = exact + prefixed + contained
        return Array(ranked.filter(isRenderable).prefix(limit))
    }

    static func isRenderable(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if let cached = renderableCache[trimmed] {
            return cached
        }
        let isRenderable = NSImage(systemSymbolName: trimmed, accessibilityDescription: nil) != nil
        renderableCache[trimmed] = isRenderable
        return isRenderable
    }

    private static func loadSymbolNames() -> [String] {
        let resourceURL = Bundle.runningOverlayResources.url(forResource: "symbols", withExtension: "json")
            ?? Bundle.runningOverlayResources.url(forResource: "symbols", withExtension: "json", subdirectory: "SFSymbols")
        guard let url = resourceURL,
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String].self, from: data)
        else {
            return fallbackNames
        }
        return uniqueNames(preferredNames + decoded)
    }

    private static func uniqueNames(_ names: [String]) -> [String] {
        var seen = Set<String>()
        return names.filter { seen.insert($0).inserted }
    }

    private static let preferredNames: [String] = [
        "heart", "heart.fill", "heart.text.square.fill", "speedometer", "timer",
        "clock", "watch.analog", "flag.checkered", "flame", "flame.fill",
        "ruler", "mountain.2", "figure.run", "bolt", "bolt.fill",
        "arrow.up.and.down", "arrow.left.and.right", "percent", "scale.3d",
        "thermometer", "arrow.up.right", "location.fill", "map", "waveform.path.ecg",
        "star.fill", "circle.fill", "square.fill", "figure.walk", "figure.outdoor.cycle"
    ]

    private static let sportNames: [String] = [
        "figure.run", "figure.run.circle", "figure.walk", "figure.outdoor.cycle",
        "figure.indoor.cycle", "figure.pool.swim", "figure.open.water.swim", "figure.hiking",
        "heart", "heart.fill", "heart.text.square.fill", "waveform.path.ecg",
        "speedometer", "gauge", "gauge.open.with.lines.needle.33percent",
        "timer", "timer.circle", "stopwatch", "stopwatch.fill", "clock", "watch.analog",
        "bolt", "bolt.fill", "flame", "flame.fill", "ruler", "mountain.2", "mountain.2.fill",
        "map", "map.fill", "location", "location.fill",
        "flag.checkered", "flag.fill", "shoe", "shoe.fill", "figure.water.fitness",
        "arrow.up.and.down", "arrow.left.and.right", "arrow.up.right", "percent",
        "scale.3d", "thermometer", "humidity", "wind",
        "figure.walk.circle", "figure.walk.motion", "figure.cooldown", "figure.flexibility",
        "figure.core.training", "figure.strengthtraining.functional",
        "figure.strengthtraining.traditional", "figure.highintensity.intervaltraining",
        "figure.cross.training", "figure.rower", "figure.stair.stepper", "figure.stairs",
        "figure.step.training", "figure.track.and.field", "figure.skiing.crosscountry",
        "figure.skiing.downhill", "figure.snowboarding", "figure.soccer",
        "figure.basketball", "figure.tennis", "figure.table.tennis", "figure.badminton",
        "figure.pickleball", "figure.golf", "figure.boxing"
    ]

    private static let fallbackNames: [String] = preferredNames
}
