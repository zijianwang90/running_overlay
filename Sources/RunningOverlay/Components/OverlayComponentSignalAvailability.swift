import Foundation

/// Whether an activity carries the data behind a signal, for compatibility
/// hints before installing or applying a design. Signals that the host always
/// provides, or that depend on settings rather than the file (zones, weather,
/// structure), count as available; missing data still renders as null.
enum OverlayComponentSignalAvailability {
    static func isAvailable(_ signal: String, in activity: ActivityTimeline) -> Bool {
        let records = activity.records
        switch signal {
        case "activity.heartRate":
            return records.contains { $0.heartRate != nil }
        case "activity.pace", "activity.avgPace", "activity.lapPace", "activity.speed":
            return records.contains { $0.paceSecondsPerKilometer != nil }
        case "activity.distance", "activity.totalDistance":
            return activity.distanceMeters > 0 || records.contains { $0.distanceMeters != nil }
        case "activity.elevation", "activity.elevationGain", "activity.verticalSpeed":
            return records.contains { $0.elevationMeters != nil }
        case "activity.grade":
            return records.contains { $0.gradePercent != nil }
        case "activity.cadence":
            return activity.cadenceKind == .steps && records.contains { $0.cadence != nil }
        case "activity.cadenceRPM":
            return activity.cadenceKind == .revolutions && records.contains { $0.cadence != nil }
        case "activity.power":
            return records.contains { $0.powerWatts != nil }
        case "activity.temperature":
            return records.contains { $0.temperatureCelsius != nil }
        case "activity.calories":
            return records.contains { $0.calories != nil }
        case "activity.verticalOscillation", "activity.verticalRatio":
            return records.contains { $0.verticalOscillationMM != nil }
        case "activity.groundContactTime":
            return records.contains { $0.groundContactTimeMS != nil }
        case "activity.groundContactBalance":
            return records.contains { $0.groundContactBalance != nil }
        case "activity.strideLength":
            return records.contains { $0.strideLengthM != nil }
        case "activity.course", "route.current":
            return records.contains(where: \.hasRouteCoordinate)
        case "activity.sport":
            return activity.sport != nil
        case "structure.currentLap", "structure.laps", "structure.intervals":
            return !activity.laps.isEmpty
        default:
            return true
        }
    }

    /// The signals, in order, that the activity cannot supply.
    static func missing(_ signals: [String], in activity: ActivityTimeline) -> [String] {
        signals.filter { !isAvailable($0, in: activity) }
    }
}
