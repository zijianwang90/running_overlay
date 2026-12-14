import Foundation

/// Host sport IDs exposed as `activity.sport`. IDs that also exist in the
/// Marketplace activity taxonomy use the same spelling.
enum ActivitySport {
    static let running = "running"
    static let trailRunning = "trail-running"
    static let walking = "walking"
    static let hiking = "hiking"
    static let cycling = "cycling"
    static let swimming = "swimming"
    static let poolSwimming = "pool-swimming"
    static let openWaterSwimming = "open-water-swimming"
    static let multisport = "multisport"
    static let rowing = "rowing"
    static let paddling = "paddling"
    static let sailing = "sailing"
    static let crossCountrySkiing = "cross-country-skiing"
    static let alpineSkiing = "alpine-skiing"
    static let other = "other"

    static let all: [String] = [
        running, trailRunning, walking, hiking, cycling, swimming, poolSwimming,
        openWaterSwimming, multisport, rowing, paddling, sailing,
        crossCountrySkiing, alpineSkiing, other
    ]

    /// Maps FIT `sport` and `sub_sport` enum values. Returns nil for the
    /// invalid value; sports without a host ID read as `other`.
    static func fromFIT(sport: UInt8, subSport: UInt8?) -> String? {
        switch sport {
        case 0xFF: return nil
        case 1: return subSport == 3 ? trailRunning : running
        case 2, 21: return cycling
        case 5:
            switch subSport {
            case 17: return poolSwimming
            case 18: return openWaterSwimming
            default: return swimming
            }
        case 11: return walking
        case 12: return crossCountrySkiing
        case 13: return alpineSkiing
        case 15: return rowing
        case 16, 17: return hiking
        case 18: return multisport
        case 19, 37: return paddling
        case 32: return sailing
        default: return other
        }
    }

    /// One sport per file: several distinct session sports (a triathlon or
    /// duathlon, with or without transitions) read as `multisport`.
    static func combined(sessions: [String], fileSport: String?) -> String? {
        let distinct = sessions.reduce(into: [String]()) { result, sport in
            if sport != ActivitySport.other || sessions.count == 1, !result.contains(sport) {
                result.append(sport)
            }
        }
        if sessions.count > 1, distinct.count > 1 { return multisport }
        return distinct.first ?? sessions.first ?? fileSport
    }
}

/// What the file's cadence counts for the activity's sport. FIT records one
/// value per cycle (strides or crank revolutions); the parser stores it
/// doubled as steps per minute, which is right only for foot sports.
enum ActivityCadenceKind: Equatable, Sendable {
    /// Steps per minute: foot sports, and files that do not name a sport
    /// (GPX, older FIT), which keeps the long-standing meaning.
    case steps
    /// Crank revolutions per minute: cycling.
    case revolutions
    /// Another sport, or several in one file; no cadence is exposed.
    case unsupported

    static let footSports: Set<String> = [
        ActivitySport.running, ActivitySport.trailRunning, ActivitySport.walking, ActivitySport.hiking
    ]

    init(sport: String?) {
        guard let sport else { self = .steps; return }
        if Self.footSports.contains(sport) {
            self = .steps
        } else if sport == ActivitySport.cycling {
            self = .revolutions
        } else {
            self = .unsupported
        }
    }
}
