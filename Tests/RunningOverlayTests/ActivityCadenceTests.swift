import Foundation
import Testing
@testable import RunningOverlay

/// Marketplace M6b: cadence follows the activity's sport. Foot sports and
/// files without a sport keep steps per minute; cycling exposes crank rpm;
/// other sports expose neither.
struct ActivityCadenceTests {
    let start = Date(timeIntervalSince1970: 1_776_000_000)

    /// The parser stores the file's per-cycle cadence doubled, so a stored
    /// 180 is 90 strides (180 steps) or 90 crank revolutions per minute.
    private func makeActivity(sport: String?) -> ActivityTimeline {
        let records = [0.0, 60].map { time in
            ActivityRecord(
                elapsedTime: time, timestamp: start.addingTimeInterval(time), distanceMeters: time * 5,
                heartRate: 140, paceSecondsPerKilometer: 200, elevationMeters: nil,
                cadence: 180, powerWatts: nil, calories: nil
            )
        }
        let lap = LapRecord(
            lapIndex: 0, startElapsedTime: 0, endElapsedTime: 60, startDistanceMeters: 0,
            totalDistanceMeters: 300, totalElapsedTime: 60, avgPaceSecondsPerKm: 200,
            avgHeartRate: 140, maxHeartRate: 150, avgCadenceSPM: 181, avgPowerWatts: nil,
            totalAscent: nil, kind: .active
        )
        return ActivityTimeline(startDate: start, duration: 60, distanceMeters: 300, records: records, laps: [lap], sport: sport)
    }

    private func data(_ activity: ActivityTimeline) -> OverlayComponentActivityData {
        OverlayComponentActivityData(
            activity: activity, elapsedTime: 30, zoneSnapshot: nil,
            canvasSize: CGSize(width: 1280, height: 720), elementScale: 1
        )
    }

    private func lapField(_ activity: ActivityTimeline, _ field: String) -> OverlayComponentValue? {
        data(activity).signal(path: "structure.currentLap").record?[field]
    }

    @Test func kindFollowsSport() {
        #expect(ActivityCadenceKind(sport: nil) == .steps)
        #expect(ActivityCadenceKind(sport: "trail-running") == .steps)
        #expect(ActivityCadenceKind(sport: "hiking") == .steps)
        #expect(ActivityCadenceKind(sport: "cycling") == .revolutions)
        #expect(ActivityCadenceKind(sport: "pool-swimming") == .unsupported)
        #expect(ActivityCadenceKind(sport: "multisport") == .unsupported)
        #expect(ActivityCadenceKind(sport: "a-future-sport") == .unsupported)
    }

    @Test func footSportsAndUnknownFilesKeepStepsPerMinute() {
        for sport in [nil, "running"] as [String?] {
            let activity = makeActivity(sport: sport)
            let reading = data(activity)
            #expect(reading.signal(path: "activity.cadence") == .number(180))
            #expect(reading.signal(path: "activity.cadenceRPM") == .null)
            #expect(lapField(activity, "avgCadence") == .number(181))
            #expect(lapField(activity, "avgCadenceRPM") == .null)
            let shown = OverlayValueFormatter.components(for: .cadence, activity: activity, elapsedTime: 30)
            #expect(shown.value == "180")
            #expect(shown.unit == "spm")
        }
    }

    @Test func cyclingExposesRPMAndNoSteps() {
        let activity = makeActivity(sport: ActivitySport.cycling)
        let reading = data(activity)
        #expect(reading.signal(path: "activity.cadence") == .null)
        #expect(reading.signal(path: "activity.cadenceRPM") == .number(90))
        #expect(reading.series(path: "activity.cadenceRPM", window: .full, samples: 2) == .list([.number(90), .number(90)]))
        #expect(reading.series(path: "activity.cadence", window: .full, samples: 2) == .list([.null, .null]))
        #expect(lapField(activity, "avgCadence") == .null)
        #expect(lapField(activity, "avgCadenceRPM") == .number(90.5))

        let shown = OverlayValueFormatter.components(for: .cadence, activity: activity, elapsedTime: 30)
        #expect(shown.value == "90")
        #expect(shown.unit == "rpm")
        let summary = OverlayWorkoutFormatting.summary(lap: activity.laps[0], imperial: false, activity: activity)
        #expect(summary.record?["avgCadence"]?.record?["unit"] == .string("rpm"))
    }

    @Test func otherSportsExposeNoCadence() {
        let activity = makeActivity(sport: ActivitySport.multisport)
        let reading = data(activity)
        #expect(reading.signal(path: "activity.cadence") == .null)
        #expect(reading.signal(path: "activity.cadenceRPM") == .null)
        let shown = OverlayValueFormatter.components(for: .cadence, activity: activity, elapsedTime: 30)
        #expect(shown.value == "--")
        #expect(shown.unit == "")
    }

    @Test func availabilityAndCatalog() {
        let signals = ["activity.cadence", "activity.cadenceRPM"]
        #expect(OverlayComponentSignalAvailability.missing(signals, in: makeActivity(sport: "running")) == ["activity.cadenceRPM"])
        #expect(OverlayComponentSignalAvailability.missing(signals, in: makeActivity(sport: "cycling")) == ["activity.cadence"])
        #expect(OverlayComponentSignalAvailability.missing(signals, in: makeActivity(sport: "rowing")) == signals)
        #expect(OverlayComponentSignalCatalog.scalarSignals.contains("activity.cadenceRPM"))
        #expect(OverlayComponentSignalCatalog.seriesSignals.contains("activity.cadenceRPM"))
        #expect(MarketplaceCatalogBuilder.knownSignals.contains("activity.cadenceRPM"))
    }
}
