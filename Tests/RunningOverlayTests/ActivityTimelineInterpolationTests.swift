import Foundation
import Testing
@testable import RunningOverlay

/// Interpolation now walks records with a binary search because chart series
/// ask for hundreds of values per frame. These cases pin the previous
/// linear-scan semantics: exact records win, missing values are skipped, and
/// out-of-range times clamp to the nearest usable record.
struct ActivityTimelineInterpolationTests {
    private static let start = Date(timeIntervalSince1970: 1_735_689_600)

    /// Records at 0/10/20/30 s. Power is recorded only at 0 and 20 s; the
    /// route is recorded only at 0/10/20 s.
    private static func timeline() -> ActivityTimeline {
        let records: [ActivityRecord] = [
            ActivityRecord(
                elapsedTime: 0, timestamp: start, distanceMeters: 0,
                heartRate: 120, paceSecondsPerKilometer: 300,
                elevationMeters: nil, cadence: nil, powerWatts: 100, calories: nil,
                latitude: 40.0, longitude: -73.0
            ),
            ActivityRecord(
                elapsedTime: 10, timestamp: start.addingTimeInterval(10),
                distanceMeters: 50, heartRate: 140, paceSecondsPerKilometer: 300,
                elevationMeters: nil, cadence: nil, powerWatts: nil, calories: nil,
                latitude: 40.001, longitude: -73.001
            ),
            ActivityRecord(
                elapsedTime: 20, timestamp: start.addingTimeInterval(20),
                distanceMeters: 100, heartRate: 160, paceSecondsPerKilometer: 300,
                elevationMeters: nil, cadence: nil, powerWatts: 120, calories: nil,
                latitude: 40.002, longitude: -73.002
            ),
            ActivityRecord(
                elapsedTime: 30, timestamp: start.addingTimeInterval(30),
                distanceMeters: 150, heartRate: 170, paceSecondsPerKilometer: 300,
                elevationMeters: nil, cadence: nil, powerWatts: nil, calories: nil
            )
        ]
        return ActivityTimeline(
            startDate: start, duration: 30, distanceMeters: 150,
            records: records, laps: []
        )
    }

    @Test func metricsInterpolateBetweenRecords() {
        let activity = Self.timeline()
        #expect(activity.heartRate(at: 5) == 130)
        #expect(activity.heartRate(at: 10) == 140)
        #expect(activity.heartRate(at: 15) == 150)
    }

    @Test func outOfRangeTimesClampToNearestRecord() {
        let activity = Self.timeline()
        #expect(activity.heartRate(at: -5) == 120)
        #expect(activity.heartRate(at: 999) == 170)
    }

    @Test func missingValuesAreSkipped() {
        let activity = Self.timeline()
        // 0 s and 20 s carry power; the 5 s lookup crosses the missing 10 s
        // and blends over the whole 0-20 s span.
        #expect(activity.power(at: 5) == 105)
        // 10 s itself has no power: neighbours 0 s and 20 s blend to 110.
        #expect(activity.power(at: 10) == 110)
        // Nothing after 20 s has power, so the last value holds.
        #expect(activity.power(at: 25) == 120)
        #expect(activity.power(at: 30) == 120)
    }

    @Test func emptyTimelineReturnsNoValues() {
        let empty = ActivityTimeline(
            startDate: Self.start, duration: 60, distanceMeters: 0,
            records: [], laps: []
        )
        #expect(empty.heartRate(at: 10) == nil)
        #expect(empty.power(at: 10) == nil)
        #expect(empty.routePoint(at: 10) == nil)
    }

    @Test func routePointInterpolatesAndSkipsMissingCoordinates() throws {
        let activity = Self.timeline()
        let midpoint = try #require(activity.routePoint(at: 5))
        #expect(abs(midpoint.latitude - 40.0005) < 1e-9)
        #expect(abs(midpoint.longitude - (-73.0005)) < 1e-9)

        // 30 s has no coordinate; the 20 s point is the last usable one.
        let clampedEnd = try #require(activity.routePoint(at: 30))
        #expect(clampedEnd.elapsedTime == 20)
        #expect(abs(clampedEnd.latitude - 40.002) < 1e-9)

        // Before the first coordinate the route clamps to the first point.
        let clampedStart = try #require(activity.routePoint(at: -1))
        #expect(clampedStart.elapsedTime == 0)
    }

    @Test func elevationGainMatchesLinearScanAcrossGapsDescentsMutationsAndCodable() throws {
        func makeRecord(_ time: Double, elevation: Double?) -> ActivityRecord {
            ActivityRecord(
                elapsedTime: time,
                timestamp: Self.start.addingTimeInterval(time),
                distanceMeters: time * 3,
                heartRate: 140,
                paceSecondsPerKilometer: 300,
                elevationMeters: elevation,
                cadence: nil,
                powerWatts: nil,
                calories: nil
            )
        }

        // 0s has nil elevation, climbs 100 -> 120 across a missing sample at 15s,
        // descends 120 -> 110, climbs 110 -> 135, then ends with a nil sample at 50s.
        let records = [
            makeRecord(0, elevation: nil),
            makeRecord(10, elevation: 100),
            makeRecord(15, elevation: nil),
            makeRecord(20, elevation: 120),
            makeRecord(30, elevation: 110),
            makeRecord(40, elevation: 135),
            makeRecord(50, elevation: nil),
        ]
        var activity = ActivityTimeline(
            startDate: Self.start,
            duration: 50,
            distanceMeters: 150,
            records: records,
            laps: []
        )

        // Before the first usable elevation sample, cumulative gain is nil.
        #expect(activity.elevationGain(at: 0) == nil)
        #expect(activity.elevationGain(at: 9.5) == nil)

        // Exact sample boundaries and interpolated mid-climb / descent points.
        #expect(activity.elevationGain(at: 10) == 0)
        #expect(abs((try #require(activity.elevationGain(at: 15))) - 10) < 1e-9)
        #expect(abs((try #require(activity.elevationGain(at: 20))) - 20) < 1e-9)
        #expect(abs((try #require(activity.elevationGain(at: 25))) - 20) < 1e-9)
        #expect(abs((try #require(activity.elevationGain(at: 30))) - 20) < 1e-9)
        #expect(abs((try #require(activity.elevationGain(at: 35))) - 32.5) < 1e-9)
        #expect(abs((try #require(activity.elevationGain(at: 40))) - 45) < 1e-9)
        #expect(abs((try #require(activity.elevationGain(at: 50))) - 45) < 1e-9)
        #expect(abs((try #require(activity.elevationGain(at: 999))) - 45) < 1e-9)

        // JSON round-trip rebuilds the elevation gain index on decode.
        let encoded = try JSONEncoder().encode(activity)
        let decoded = try JSONDecoder().decode(ActivityTimeline.self, from: encoded)
        #expect(decoded == activity)
        #expect(abs((try #require(decoded.elevationGain(at: 35))) - 32.5) < 1e-9)

        // Mutating `records` rebuilds the index via `didSet`.
        activity.records.append(makeRecord(60, elevation: 150))
        activity.duration = 60
        #expect(abs((try #require(activity.elevationGain(at: 50))) - 52.5) < 1e-9)
        #expect(abs((try #require(activity.elevationGain(at: 60))) - 60) < 1e-9)

        // Empty records reset the index cleanly.
        activity.records = []
        #expect(activity.elevationGain(at: 10) == nil)
    }

    @Test func recoveryHeartRateSnapshotMatchesIndividualQueries() {
        let records: [ActivityRecord] = [
            ActivityRecord(elapsedTime: 0, timestamp: Self.start, distanceMeters: 0, heartRate: 150, paceSecondsPerKilometer: 300, elevationMeters: nil, cadence: nil, powerWatts: nil, calories: nil),
            ActivityRecord(elapsedTime: 10, timestamp: Self.start.addingTimeInterval(10), distanceMeters: 50, heartRate: 185, paceSecondsPerKilometer: 300, elevationMeters: nil, cadence: nil, powerWatts: nil, calories: nil),
            ActivityRecord(elapsedTime: 20, timestamp: Self.start.addingTimeInterval(20), distanceMeters: 100, heartRate: nil, paceSecondsPerKilometer: 300, elevationMeters: nil, cadence: nil, powerWatts: nil, calories: nil),
            ActivityRecord(elapsedTime: 30, timestamp: Self.start.addingTimeInterval(30), distanceMeters: 150, heartRate: 165, paceSecondsPerKilometer: 300, elevationMeters: nil, cadence: nil, powerWatts: nil, calories: nil),
            ActivityRecord(elapsedTime: 40, timestamp: Self.start.addingTimeInterval(40), distanceMeters: 200, heartRate: 195, paceSecondsPerKilometer: 300, elevationMeters: nil, cadence: nil, powerWatts: nil, calories: nil),
        ]
        let laps = [
            LapRecord(lapIndex: 0, startElapsedTime: 0, endElapsedTime: 30, startDistanceMeters: 0, totalDistanceMeters: 150, totalElapsedTime: 30, avgPaceSecondsPerKm: 300, avgHeartRate: 165, maxHeartRate: 185, avgCadenceSPM: nil, avgPowerWatts: nil, totalAscent: nil, kind: .rest),
            LapRecord(lapIndex: 1, startElapsedTime: 30, endElapsedTime: 40, startDistanceMeters: 150, totalDistanceMeters: 50, totalElapsedTime: 10, avgPaceSecondsPerKm: 300, avgHeartRate: 180, maxHeartRate: 195, avgCadenceSPM: nil, avgPowerWatts: nil, totalAscent: nil, kind: .active),
        ]
        let activity = ActivityTimeline(startDate: Self.start, duration: 40, distanceMeters: 200, records: records, laps: laps)

        for t in [-5.0, 0, 10, 20, 29.5, 30, 35, 40, 50] {
            let snapshot = activity.recoveryHeartRateSnapshot(at: t)
            #expect(snapshot.peakHeartRate == activity.recoveryPeakHR(at: t))
            #expect(snapshot.drop == activity.recoveryDrop(at: t))
            #expect(snapshot.dropPercent == activity.recoveryDropPercent(at: t))
        }

        // At 20s (missing HR record), interpolated HR is 175 -> drop 10 from 185.
        let mid = activity.recoveryHeartRateSnapshot(at: 20)
        #expect(mid.peakHeartRate == 185)
        #expect(mid.drop == 10)
        // At 40s (in lap 1), HR rose from 165 to 195 -> drop is 0, not negative.
        let rising = activity.recoveryHeartRateSnapshot(at: 40)
        #expect(rising.peakHeartRate == 195)
        #expect(rising.drop == 0)
        #expect(rising.dropPercent == 0)
    }
}
