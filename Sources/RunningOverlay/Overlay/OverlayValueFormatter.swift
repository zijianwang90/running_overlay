import Foundation

enum OverlayValueFormatter {
    /// Short preview string for an overlay type in the layer list and chart
    /// labels. Numeric readings come from `components(for:unit:...)`.
    static func value(for type: OverlayElementType, activity: ActivityTimeline, elapsedTime: TimeInterval) -> String {
        let components = components(for: type, activity: activity, elapsedTime: elapsedTime)
        if type == .elevationChart {
            return components.value == "--" ? components.label : "\(components.label) \(components.value) \(components.unit)"
        }
        guard !components.unit.isEmpty else { return components.value }
        return components.unit.hasPrefix("/")
            ? components.value + components.unit
            : components.value + " " + components.unit
    }

    /// Speed from meters per second: km/h and mph with one decimal, knots
    /// with one decimal, m/s with two.
    static func formatSpeed(_ metersPerSecond: Double?, option: OverlayUnitOption) -> (value: String, unit: String) {
        let unit: String
        let factor: Double
        let format: String
        switch option {
        case .speedMilesPerHour: (unit, factor, format) = ("mph", 3600 / 1609.344, "%.1f")
        case .speedKnots: (unit, factor, format) = ("kn", 3600 / 1852, "%.1f")
        case .speedMetersPerSecond: (unit, factor, format) = ("m/s", 1, "%.2f")
        default: (unit, factor, format) = ("km/h", 3.6, "%.1f")
        }
        guard let metersPerSecond, metersPerSecond.isFinite else { return ("--", unit) }
        return (String(format: format, max(metersPerSecond, 0) * factor), unit)
    }

    /// Signed vertical speed from meters per second.
    static func formatVerticalSpeed(_ metersPerSecond: Double?, option: OverlayUnitOption) -> (value: String, unit: String) {
        let unit: String
        let factor: Double
        switch option {
        case .verticalSpeedFeetPerMinute: (unit, factor) = ("ft/min", 60 / 0.3048)
        case .verticalSpeedMetersPerHour: (unit, factor) = ("m/h", 3600)
        default: (unit, factor) = ("m/min", 60)
        }
        guard let metersPerSecond, metersPerSecond.isFinite else { return ("--", unit) }
        let rounded = Int((metersPerSecond * factor).rounded())
        return (rounded > 0 ? "+\(rounded)" : "\(rounded)", unit)
    }

    /// Cadence in the sport's unit: steps per minute for foot sports and
    /// unknown files, rpm for cycling, and a placeholder otherwise.
    static func formatCadence(steps: Int?, rpm: Double?, kind: ActivityCadenceKind) -> (value: String, unit: String) {
        switch kind {
        case .steps: return (steps.map(String.init) ?? "--", "spm")
        case .revolutions: return (rpm.map { "\(Int($0.rounded()))" } ?? "--", "rpm")
        case .unsupported: return ("--", "")
        }
    }

    static let cardinalPoints = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]

    /// Course as whole degrees (000–359) or an eight-point compass label.
    static func formatCourse(_ degrees: Double?, option: OverlayUnitOption) -> (value: String, unit: String) {
        let unit = option == .courseCardinal ? "" : "°"
        guard let degrees, degrees.isFinite else { return ("--", unit) }
        let normalized = (degrees.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        if option == .courseCardinal {
            let index = Int((normalized / 45).rounded()) % cardinalPoints.count
            return (cardinalPoints[index], unit)
        }
        return (String(format: "%03d", Int(normalized.rounded()) % 360), unit)
    }

    static func formatDuration(_ elapsedTime: TimeInterval) -> String {
        formatDuration(elapsedTime, option: .durationHMS)
    }

    /// Host formatting for one metric: value, unit, label and short label.
    /// `unit` falls back to the metric's default when it is not one of its
    /// options; an empty `customLabel` keeps the default label.
    static func components(
        for metric: OverlayMetric,
        unit: OverlayUnitOption? = nil,
        customLabel: String = "",
        activity: ActivityTimeline,
        elapsedTime: TimeInterval
    ) -> OverlayValueComponents {
        let unitOption = unit.flatMap { metric.unitOptions.contains($0) ? $0 : nil } ?? metric.defaultUnitOption
        let resolvedLabel: (String) -> String = { defaultLabel in
            let trimmed = customLabel.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? defaultLabel : trimmed
        }

        switch metric {
        case .heartRate:
            return OverlayValueComponents(
                label: resolvedLabel("Heart Rate"),
                shortLabel: "HR",
                value: activity.heartRate(at: elapsedTime).map(String.init) ?? "--",
                unit: "bpm"
            )
        case .heartRateZone:
            let snapshot = HeartRateZonePreferences.currentSnapshot()
            let visibleZones = Array(snapshot.zones.prefix(snapshot.zoneCount))
            let zoneText: String = {
                guard let hr = activity.heartRate(at: elapsedTime) else { return "--" }
                if let idx = visibleZones.firstIndex(where: { zone in
                    let minHR = zone.minHR ?? Int.min
                    let maxHR = zone.maxHR ?? Int.max
                    return hr >= minHR && hr <= maxHR && (zone.minHR != nil || zone.maxHR != nil)
                }) {
                    return "Z\(idx + 1)"
                }
                return "--"
            }()
            return OverlayValueComponents(
                label: resolvedLabel("HR Zone"),
                shortLabel: "ZONE",
                value: zoneText,
                unit: ""
            )
        case .pace:
            return paceOverlayComponents(
                secondsPerKm: activity.pace(at: elapsedTime),
                unitOption: unitOption,
                resolvedLabel: resolvedLabel,
                defaultLabel: "Pace",
                shortLabel: "PACE"
            )
        case .avgPace:
            return paceOverlayComponents(
                secondsPerKm: activity.avgPace(at: elapsedTime),
                unitOption: unitOption,
                resolvedLabel: resolvedLabel,
                defaultLabel: "Avg Pace",
                shortLabel: "AVG"
            )
        case .lapPace:
            return paceOverlayComponents(
                secondsPerKm: activity.lapPace(at: elapsedTime),
                unitOption: unitOption,
                resolvedLabel: resolvedLabel,
                defaultLabel: "Lap Pace",
                shortLabel: "LAP"
            )
        case .calories:
            return OverlayValueComponents(
                label: resolvedLabel("Calories"),
                shortLabel: "CAL",
                value: activity.calories(at: elapsedTime).map { "\(Int($0.rounded()))" } ?? "--",
                unit: "kcal"
            )
        case .elapsedTime:
            return OverlayValueComponents(
                label: resolvedLabel("Elapsed Time"),
                shortLabel: "TIME",
                value: formatDuration(activity.activeElapsedTime(at: elapsedTime), option: unitOption),
                unit: ""
            )
        case .realTime:
            return OverlayValueComponents(
                label: resolvedLabel("Real Time"),
                shortLabel: "TIME",
                value: formatRealTime(activity.timestamp(at: elapsedTime), option: unitOption),
                unit: ""
            )
        case .date:
            return OverlayValueComponents(
                label: resolvedLabel("Date"),
                shortLabel: "DATE",
                value: formatDate(activity.timestamp(at: elapsedTime), option: unitOption),
                unit: ""
            )
        case .distance:
            let formatted = formatDistanceComponents(meters: activity.distance(at: elapsedTime), option: unitOption)
            return OverlayValueComponents(
                label: resolvedLabel("Distance"),
                shortLabel: "DIST",
                value: formatted.value,
                unit: formatted.unit
            )
        case .cadence:
            let cadence = formatCadence(
                steps: activity.stepCadence(at: elapsedTime),
                rpm: activity.cadenceRPM(at: elapsedTime),
                kind: activity.cadenceKind
            )
            return OverlayValueComponents(
                label: resolvedLabel("Cadence"),
                shortLabel: "CAD",
                value: cadence.value,
                unit: cadence.unit
            )
        case .power:
            return OverlayValueComponents(
                label: resolvedLabel("Power"),
                shortLabel: "PWR",
                value: activity.power(at: elapsedTime).map(String.init) ?? "--",
                unit: "W"
            )
        case .verticalOscillation:
            return formatVerticalOscillation(activity.verticalOscillation(at: elapsedTime), option: unitOption, resolvedLabel: resolvedLabel)
        case .groundContactTime:
            let ms = activity.groundContactTime(at: elapsedTime)
            return OverlayValueComponents(
                label: resolvedLabel("GCT"),
                shortLabel: "GCT",
                value: ms.map { "\(Int($0.rounded()))" } ?? "--",
                unit: "ms"
            )
        case .strideLength:
            let m = activity.strideLength(at: elapsedTime)
            return OverlayValueComponents(
                label: resolvedLabel("Stride"),
                shortLabel: "STRIDE",
                value: m.map { String(format: "%.2f", $0) } ?? "--",
                unit: "m"
            )
        case .verticalRatio:
            let ratio = activity.verticalRatio(at: elapsedTime)
            return OverlayValueComponents(
                label: resolvedLabel("Vert. Ratio"),
                shortLabel: "VR",
                value: ratio.map { String(format: "%.1f", $0) } ?? "--",
                unit: "%"
            )
        case .groundContactBalance:
            let leftPct = activity.groundContactBalance(at: elapsedTime)
            let valueStr: String
            if let l = leftPct {
                valueStr = String(format: "%.1fL / %.1fR", l, 100.0 - l)
            } else {
                valueStr = "--"
            }
            return OverlayValueComponents(
                label: resolvedLabel("GCT Balance"),
                shortLabel: "BAL",
                value: valueStr,
                unit: "%"
            )
        case .grade:
            let g = activity.grade(at: elapsedTime)
            return OverlayValueComponents(
                label: resolvedLabel("Grade"),
                shortLabel: "GRD",
                value: g.map { String(format: "%+.1f", $0) } ?? "--",
                unit: "%"
            )
        case .elevation, .elevationGain:
            let gain = metric == .elevationGain
            let formatted = formatElevationComponents(
                meters: gain ? activity.elevationGain(at: elapsedTime) : activity.elevation(at: elapsedTime),
                option: unitOption
            )
            return OverlayValueComponents(
                label: resolvedLabel(gain ? "Elevation Gain" : "Elevation"),
                shortLabel: gain ? "GAIN" : "ELEV",
                value: formatted.value,
                unit: formatted.unit
            )
        case .temperature:
            return formatTemperature(activity.temperature(at: elapsedTime), option: unitOption, resolvedLabel: resolvedLabel)
        case .speed:
            let formatted = formatSpeed(activity.speed(at: elapsedTime), option: unitOption)
            return OverlayValueComponents(label: resolvedLabel("Speed"), shortLabel: "SPD", value: formatted.value, unit: formatted.unit)
        case .verticalSpeed:
            let formatted = formatVerticalSpeed(activity.verticalSpeed(at: elapsedTime), option: unitOption)
            return OverlayValueComponents(label: resolvedLabel("Vertical Speed"), shortLabel: "VS", value: formatted.value, unit: formatted.unit)
        case .course:
            let formatted = formatCourse(activity.course(at: elapsedTime), option: unitOption)
            return OverlayValueComponents(label: resolvedLabel("Course"), shortLabel: "CRS", value: formatted.value, unit: formatted.unit)
        }
    }

    /// Descriptive components for non-metric overlay types.
    static func components(
        for type: OverlayElementType,
        activity: ActivityTimeline,
        elapsedTime: TimeInterval
    ) -> OverlayValueComponents {
        switch type {
        case .distanceTimeline:
            return OverlayValueComponents(label: "Distance", shortLabel: "DIST", value: String(format: "%.2f / %.2f", activity.distance(at: elapsedTime) / 1000, activity.distanceMeters / 1000), unit: "km")
        case .elevationChart:
            return OverlayValueComponents(label: "Elevation", shortLabel: "ELEV", value: activity.elevation(at: elapsedTime).map { "\(Int($0.rounded()))" } ?? "--", unit: "m")
        case .intervalHUDBar:
            return OverlayValueComponents(label: "Interval HUD Bar", shortLabel: "INTERVAL", value: "", unit: "")
        case .intervalTimeline:
            return OverlayValueComponents(label: "Interval Timeline", shortLabel: "TIMELINE", value: "", unit: "")
        case .zoneEdgeBar:
            return OverlayValueComponents(label: "Zone Edge Bar", shortLabel: "ZONE", value: "", unit: "")
        case .routeMap:
            return OverlayValueComponents(label: "Route Map", shortLabel: "ROUTE", value: "\(activity.routePoints.count)", unit: "pts")
        default:
            return OverlayValueComponents(label: type.label, shortLabel: "", value: "", unit: "")
        }
    }

    static func formatDuration(_ elapsedTime: TimeInterval, option: OverlayUnitOption) -> String {
        let totalSeconds = max(elapsedTime, 0)
        switch option {
        case .durationSeconds:
            return "\(Int(totalSeconds.rounded()))"
        case .durationMS:
            let minutes = Int(totalSeconds) / 60
            let seconds = Int(totalSeconds.rounded()) % 60
            return String(format: "%02d:%02d", minutes, seconds)
        case .durationHMS:
            let total = Int(totalSeconds.rounded())
            let hours = total / 3600
            let minutes = (total % 3600) / 60
            let seconds = total % 60
            return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
        default:
            let total = Int(totalSeconds.rounded())
            let hours = total / 3600
            let minutes = (total % 3600) / 60
            let seconds = total % 60
            return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
        }
    }

    private static func formatRealTime(_ date: Date, option: OverlayUnitOption) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = option == .clock12Hour ? "h:mm:ss a" : "HH:mm:ss"
        return formatter.string(from: date)
    }

    private static func formatDate(_ date: Date, option: OverlayUnitOption) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = switch option {
        case .dateYMDSlash: "yyyy/MM/dd"
        case .dateMDYSlash: "MM/dd/yyyy"
        case .dateMDHyphen: "MM-dd"
        case .dateMDSlash: "MM/dd"
        case .dateMonthDay: "MMM d"
        default: "yyyy-MM-dd"
        }
        return formatter.string(from: date)
    }

    private static func formatDistanceComponents(meters: Double, option: OverlayUnitOption) -> (value: String, unit: String) {
        switch option {
        case .distanceMiles:
            return (String(format: "%.2f", meters / 1609.344), "mi")
        case .distanceMeters:
            return (String(format: "%.0f", meters.rounded()), "m")
        default:
            return (String(format: "%.2f", meters / 1000), "km")
        }
    }

    private static func formatElevationComponents(meters: Double?, option: OverlayUnitOption) -> (value: String, unit: String) {
        guard let meters else {
            return ("--", option == .elevationFeet ? "ft" : "m")
        }
        switch option {
        case .elevationFeet:
            return ("\(Int((meters * 3.28084).rounded()))", "ft")
        default:
            return ("\(Int(meters.rounded()))", "m")
        }
    }

    private static func paceOverlayComponents(
        secondsPerKm: Double?,
        unitOption: OverlayUnitOption,
        resolvedLabel: (String) -> String,
        defaultLabel: String,
        shortLabel: String
    ) -> OverlayValueComponents {
        let pace = secondsPerKm.map { formatPaceComponents($0, option: unitOption) }
        return OverlayValueComponents(
            label: resolvedLabel(defaultLabel),
            shortLabel: shortLabel,
            value: pace?.value ?? "--'--\"",
            unit: pace?.unit ?? defaultPaceUnit(for: unitOption)
        )
    }

    private static func defaultPaceUnit(for option: OverlayUnitOption) -> String {
        switch option {
        case .paceImperial: "/mi"
        case .paceRowing: "/500m"
        default: "/km"
        }
    }

    private static func formatVerticalOscillation(_ mm: Double?, option: OverlayUnitOption, resolvedLabel: (String) -> String) -> OverlayValueComponents {
        switch option {
        case .oscillationMillimeters:
            return OverlayValueComponents(
                label: resolvedLabel("Vert. Osc."),
                shortLabel: "OSC",
                value: mm.map { "\(Int($0.rounded()))" } ?? "--",
                unit: "mm"
            )
        default:
            return OverlayValueComponents(
                label: resolvedLabel("Vert. Osc."),
                shortLabel: "OSC",
                value: mm.map { String(format: "%.1f", $0 / 10.0) } ?? "--",
                unit: "cm"
            )
        }
    }

    private static func formatTemperature(_ celsius: Double?, option: OverlayUnitOption, resolvedLabel: (String) -> String) -> OverlayValueComponents {
        switch option {
        case .temperatureFahrenheit:
            return OverlayValueComponents(
                label: resolvedLabel("Temp"),
                shortLabel: "TEMP",
                value: celsius.map { "\(Int(($0 * 9.0 / 5.0 + 32).rounded()))°" } ?? "--",
                unit: "°F"
            )
        default:
            return OverlayValueComponents(
                label: resolvedLabel("Temp"),
                shortLabel: "TEMP",
                value: celsius.map { "\(Int($0.rounded()))°" } ?? "--",
                unit: "°C"
            )
        }
    }

    private static func formatPaceComponents(_ secondsPerKilometer: Double, option: OverlayUnitOption) -> (value: String, unit: String) {
        guard secondsPerKilometer.isFinite, secondsPerKilometer > 0 else {
            return ("--'--\"", defaultPaceUnit(for: option))
        }
        let secondsPerUnit: Double
        let unit: String
        switch option {
        case .paceImperial:
            secondsPerUnit = secondsPerKilometer * 1.609344
            unit = "/mi"
        case .paceRowing:
            secondsPerUnit = secondsPerKilometer * 0.5
            unit = "/500m"
        default:
            secondsPerUnit = secondsPerKilometer
            unit = "/km"
        }
        let totalSeconds = Int(secondsPerUnit.rounded())
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return (String(format: "%d'%02d\"", minutes, seconds), unit)
    }
}

struct OverlayValueComponents: Equatable {
    var label: String
    var shortLabel: String
    var value: String
    var unit: String
}
