import Foundation
import Testing
@testable import RunningOverlay

/// Marketplace M6a: sport, speed, vertical speed and course derived from
/// existing activity data, their host formatting and component signals.
struct ActivityMotionSignalTests {
    let start = Date(timeIntervalSince1970: 1_776_000_000)

    /// 60 s moving due east at 5 m/s, climbing 0.5 m/s, with GPS; the
    /// first 10 s are stopped in place.
    private func makeActivity(gps: Bool = true, sport: String? = ActivitySport.cycling) -> ActivityTimeline {
        let metersPerDegreeLongitude = 111_320.0
        let records = stride(from: 0.0, through: 60, by: 1).map { time -> ActivityRecord in
            let moving = max(time - 10, 0)
            return ActivityRecord(
                elapsedTime: time,
                timestamp: start.addingTimeInterval(time),
                distanceMeters: moving * 5,
                heartRate: 130,
                paceSecondsPerKilometer: time < 10 ? 0 : 200,
                elevationMeters: 100 + moving * 0.5,
                cadence: 90,
                powerWatts: nil,
                calories: nil,
                latitude: gps ? 0 : nil,
                longitude: gps ? moving * 5 / metersPerDegreeLongitude : nil
            )
        }
        return ActivityTimeline(startDate: start, duration: 60, distanceMeters: 250, records: records, laps: [], sport: sport)
    }

    private func data(_ activity: ActivityTimeline, at time: TimeInterval) -> OverlayComponentActivityData {
        OverlayComponentActivityData(
            activity: activity,
            elapsedTime: time,
            zoneSnapshot: nil,
            canvasSize: CGSize(width: 1280, height: 720),
            elementScale: 1
        )
    }

    @Test func speedComesFromPaceAndAStopReadsZero() throws {
        let activity = makeActivity()
        #expect(activity.speed(at: 30) == 5)
        #expect(activity.speed(at: 5) == 0)
        let empty = ActivityTimeline(startDate: start, duration: 10, distanceMeters: 0, records: [], laps: [])
        #expect(empty.speed(at: 5) == nil)
    }

    @Test func verticalSpeedUsesACenteredWindow() throws {
        let activity = makeActivity()
        #expect(abs(try #require(activity.verticalSpeed(at: 30)) - 0.5) < 1e-9)
        #expect(abs(try #require(activity.verticalSpeed(at: 60)) - 0.5) < 1e-9)
        #expect(activity.verticalSpeed(at: 2) == 0)
    }

    @Test func courseFollowsTravelAndIsNullWhenStationaryOrWithoutGPS() throws {
        let activity = makeActivity()
        #expect(abs(try #require(activity.course(at: 30)) - 90) < 0.01)
        #expect(activity.course(at: 3) == nil)
        #expect(makeActivity(gps: false).course(at: 30) == nil)

        let origin = RoutePoint(elapsedTime: 0, latitude: 10, longitude: 10, distanceMeters: nil, paceSecondsPerKilometer: nil, heartRate: nil, elevationMeters: nil)
        let north = RoutePoint(elapsedTime: 1, latitude: 10.001, longitude: 10, distanceMeters: nil, paceSecondsPerKilometer: nil, heartRate: nil, elevationMeters: nil)
        let west = RoutePoint(elapsedTime: 1, latitude: 10, longitude: 9.999, distanceMeters: nil, paceSecondsPerKilometer: nil, heartRate: nil, elevationMeters: nil)
        #expect(abs(ActivityTimeline.bearing(from: origin, to: north)) < 0.01)
        #expect(abs(ActivityTimeline.bearing(from: origin, to: west) - 270) < 0.01)
        #expect(abs(ActivityTimeline.groundDistance(from: origin, to: north) - 111.2) < 0.5)
    }

    @Test func componentSignalsAndSeries() throws {
        let reading = data(makeActivity(), at: 30)
        #expect(reading.signal(path: "activity.sport") == .string("cycling"))
        #expect(reading.signal(path: "activity.speed") == .number(5))
        #expect(abs((reading.signal(path: "activity.verticalSpeed").number ?? 0) - 0.5) < 1e-9)
        #expect(abs((reading.signal(path: "activity.course").number ?? 0) - 90) < 0.01)
        #expect(data(makeActivity(sport: nil), at: 30).signal(path: "activity.sport") == .null)
        #expect(data(makeActivity(), at: 3).signal(path: "activity.course") == .null)

        let series = reading.series(path: "activity.speed", window: .relative(start: -25, end: 0), samples: 2)
        #expect(series == .list([.number(0), .number(5)]))
    }

    @Test func hostFormatsSpeedVerticalSpeedAndCourse() {
        #expect(OverlayValueFormatter.formatSpeed(5, option: .speedKilometersPerHour) == ("18.0", "km/h"))
        #expect(OverlayValueFormatter.formatSpeed(5, option: .speedMilesPerHour) == ("11.2", "mph"))
        #expect(OverlayValueFormatter.formatSpeed(5, option: .speedKnots) == ("9.7", "kn"))
        #expect(OverlayValueFormatter.formatSpeed(5, option: .speedMetersPerSecond) == ("5.00", "m/s"))
        #expect(OverlayValueFormatter.formatSpeed(nil, option: .speedKnots) == ("--", "kn"))
        #expect(OverlayValueFormatter.formatVerticalSpeed(0.5, option: .verticalSpeedMetersPerMinute) == ("+30", "m/min"))
        #expect(OverlayValueFormatter.formatVerticalSpeed(-0.5, option: .verticalSpeedFeetPerMinute) == ("-98", "ft/min"))
        #expect(OverlayValueFormatter.formatVerticalSpeed(0.5, option: .verticalSpeedMetersPerHour) == ("+1800", "m/h"))
        #expect(OverlayValueFormatter.formatCourse(7.4, option: .courseDegrees) == ("007", "°"))
        #expect(OverlayValueFormatter.formatCourse(359.6, option: .courseDegrees) == ("000", "°"))
        #expect(OverlayValueFormatter.formatCourse(225, option: .courseCardinal) == ("SW", ""))
        #expect(OverlayValueFormatter.formatCourse(nil, option: .courseCardinal) == ("--", ""))
    }

    @Test func metricBuiltinFormatsNewMetrics() {
        let activity = makeActivity()
        let knots = OverlayComponentMetricCatalog.record(id: "speed", units: ["speedKnots"], activity: activity, elapsedTime: 30)
        #expect(knots == .record([
            "value": .string("9.7"), "unit": .string("kn"), "label": .string("Speed"),
            "shortLabel": .string("SPD"), "icon": .string(OverlayMetric.speed.defaultIconSystemName)
        ]))
        #expect(OverlayComponentMetricCatalog.units(for: "course") == ["courseDegrees", "courseCardinal"])
        #expect(OverlayComponentMetricCatalog.units(for: "verticalSpeed").first == "verticalSpeedMetersPerMinute")
        #expect(OverlayGaugeMetric(metric: .speed) == nil)
    }

    @Test func loaderAcceptsTheNewSignals() throws {
        let url = try #require(Bundle.module.url(forResource: "hr-pill", withExtension: "json", subdirectory: "Fixtures/Components"))
        let original = try String(contentsOf: url, encoding: .utf8)
        #expect(original.contains("\"signal\": \"activity.heartRate\""))
        let scalar = original.replacingOccurrences(of: "\"signal\": \"activity.heartRate\"", with: "\"signal\": \"activity.course\"")
            .replacingOccurrences(of: "\"series\": \"activity.heartRate\"", with: "\"series\": \"activity.verticalSpeed\"")
        _ = try OverlayComponentLoader.load(data: Data(scalar.utf8))
        let sport = original.replacingOccurrences(of: "\"signal\": \"activity.heartRate\"", with: "\"signal\": \"activity.sport\"")
        _ = try OverlayComponentLoader.load(data: Data(sport.utf8))
        let courseSeries = original.replacingOccurrences(of: "\"series\": \"activity.heartRate\"", with: "\"series\": \"activity.course\"")
        #expect(throws: (any Error).self) { try OverlayComponentLoader.load(data: Data(courseSeries.utf8)) }

        let known = MarketplaceCatalogBuilder.knownSignals
        for signal in ["activity.speed", "activity.verticalSpeed", "activity.course", "activity.sport"] {
            #expect(known.contains(signal))
        }
    }

    @Test func availabilityReportsMissingData() {
        let activity = makeActivity(gps: false, sport: nil)
        let required = ["activity.speed", "activity.course", "activity.sport", "activity.power", "activity.heartRate", "weather.current"]
        #expect(OverlayComponentSignalAvailability.missing(required, in: activity) == ["activity.course", "activity.sport", "activity.power"])
        #expect(OverlayComponentSignalAvailability.missing(required, in: makeActivity()) == ["activity.power"])
    }

    @Test func sportPersistsAndOlderTimelinesDecodeWithoutIt() throws {
        let activity = makeActivity()
        let decoded = try JSONDecoder().decode(ActivityTimeline.self, from: JSONEncoder().encode(activity))
        #expect(decoded.sport == ActivitySport.cycling)

        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(activity)) as? [String: Any])
        object.removeValue(forKey: "sport")
        let legacy = try JSONDecoder().decode(ActivityTimeline.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(legacy.sport == nil)
    }

    @Test func fitSportMapping() {
        #expect(ActivitySport.fromFIT(sport: 1, subSport: nil) == "running")
        #expect(ActivitySport.fromFIT(sport: 1, subSport: 3) == "trail-running")
        #expect(ActivitySport.fromFIT(sport: 5, subSport: 18) == "open-water-swimming")
        #expect(ActivitySport.fromFIT(sport: 5, subSport: 17) == "pool-swimming")
        #expect(ActivitySport.fromFIT(sport: 32, subSport: nil) == "sailing")
        #expect(ActivitySport.fromFIT(sport: 7, subSport: nil) == "other")
        #expect(ActivitySport.fromFIT(sport: 0xFF, subSport: nil) == nil)

        #expect(ActivitySport.combined(sessions: ["open-water-swimming", "other", "cycling", "other", "running"], fileSport: nil) == "multisport")
        #expect(ActivitySport.combined(sessions: ["running", "running"], fileSport: nil) == "running")
        #expect(ActivitySport.combined(sessions: ["other"], fileSport: nil) == "other")
        #expect(ActivitySport.combined(sessions: [], fileSport: "hiking") == "hiking")
        #expect(ActivitySport.combined(sessions: [], fileSport: nil) == nil)
    }
}
