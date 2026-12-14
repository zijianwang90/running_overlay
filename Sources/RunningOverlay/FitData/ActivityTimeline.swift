import Foundation

enum LapKind: String, Equatable, Codable {
    case warmup
    case active    // fast running / interval
    case rest      // recovery jog
    case cooldown
    case unknown
}

enum WorkoutStructureKind: String, Equatable, Codable {
    case normal
    case structured
}

enum WorkoutStructureSubtype: String, Equatable, Codable {
    case none
    case interval
    case steadyPlan
    case genericLaps

    var displayName: String {
        switch self {
        case .none: "none"
        case .interval: "interval"
        case .steadyPlan: "steady plan"
        case .genericLaps: "laps"
        }
    }
}

enum WorkoutStructureSource: String, Equatable, Codable {
    case auto
    case userOverride
}

enum WorkoutStructureSelection: String, CaseIterable, Identifiable, Codable {
    case auto
    case normal
    case structured

    var id: String { rawValue }

    var label: String {
        switch self {
        case .auto: "Auto"
        case .normal: "Normal"
        case .structured: "Structured"
        }
    }
}

struct WorkoutStructureAnalysis: Equatable, Codable {
    var kind: WorkoutStructureKind
    var subtype: WorkoutStructureSubtype
    var source: WorkoutStructureSource
    var confidence: Double
    var reason: String

    static let normalAuto = WorkoutStructureAnalysis(
        kind: .normal,
        subtype: .none,
        source: .auto,
        confidence: 1,
        reason: "No structured lap pattern detected."
    )
}

struct LapRecord: Identifiable, Equatable, Codable {
    var id = UUID()
    var lapIndex: Int
    var startElapsedTime: TimeInterval
    var endElapsedTime: TimeInterval
    var startDistanceMeters: Double
    var totalDistanceMeters: Double
    var totalElapsedTime: TimeInterval
    var avgPaceSecondsPerKm: Double?
    var avgHeartRate: Int?
    var maxHeartRate: Int?
    var avgCadenceSPM: Int?
    var avgPowerWatts: Int?
    var totalAscent: Int?
    var kind: LapKind
}

struct RecoveryHeartRateSnapshot: Equatable {
    var peakHeartRate: Int?
    var drop: Int?
    var dropPercent: Double?
}

struct ActivityTimeline: Equatable, Codable {
    private struct ElevationGainSample: Equatable {
        var elapsedTime: TimeInterval
        var elevationMeters: Double
        var cumulativeGain: Double
    }

    var startDate: Date
    var duration: TimeInterval
    var distanceMeters: Double
    var records: [ActivityRecord] {
        didSet {
            elevationGainSamples = Self.buildElevationGainSamples(from: records)
        }
    }
    var laps: [LapRecord]
    var annotatedSegments: [ActivityAnnotatedSegment] = []
    var workoutStructure: WorkoutStructureAnalysis = .normalAuto
    /// Host sport ID from the activity file (`ActivitySport`), or nil when
    /// the file does not say. Kept as a string so newer IDs still decode.
    var sport: String?
    private var elevationGainSamples: [ElevationGainSample] = []

    init(
        startDate: Date,
        duration: TimeInterval,
        distanceMeters: Double,
        records: [ActivityRecord],
        laps: [LapRecord],
        annotatedSegments: [ActivityAnnotatedSegment] = [],
        workoutStructure: WorkoutStructureAnalysis = .normalAuto,
        sport: String? = nil
    ) {
        self.startDate = startDate
        self.duration = duration
        self.distanceMeters = distanceMeters
        self.records = records
        self.laps = laps
        self.annotatedSegments = annotatedSegments
        self.workoutStructure = workoutStructure
        self.sport = sport
        self.elevationGainSamples = Self.buildElevationGainSamples(from: records)
    }

    private enum CodingKeys: String, CodingKey {
        case startDate
        case duration
        case distanceMeters
        case records
        case laps
        case annotatedSegments
        case workoutStructure
        case sport
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        startDate = try container.decode(Date.self, forKey: .startDate)
        duration = try container.decode(TimeInterval.self, forKey: .duration)
        distanceMeters = try container.decode(Double.self, forKey: .distanceMeters)
        records = try container.decode([ActivityRecord].self, forKey: .records)
        laps = try container.decode([LapRecord].self, forKey: .laps)
        annotatedSegments = try container.decodeIfPresent([ActivityAnnotatedSegment].self, forKey: .annotatedSegments) ?? []
        workoutStructure = try container.decodeIfPresent(WorkoutStructureAnalysis.self, forKey: .workoutStructure) ?? .normalAuto
        sport = try container.decodeIfPresent(String.self, forKey: .sport)
        elevationGainSamples = Self.buildElevationGainSamples(from: records)
    }

    private static func buildElevationGainSamples(from records: [ActivityRecord]) -> [ElevationGainSample] {
        var samples: [ElevationGainSample] = []
        samples.reserveCapacity(records.count)
        var cumulativeGain = 0.0
        var previousElevation: Double?
        for record in records {
            guard let elevation = record.elevationMeters else { continue }
            if let previousElevation {
                cumulativeGain += max(elevation - previousElevation, 0)
            }
            samples.append(ElevationGainSample(
                elapsedTime: record.elapsedTime,
                elevationMeters: elevation,
                cumulativeGain: cumulativeGain
            ))
            previousElevation = elevation
        }
        return samples
    }

    var hasTemperatureData: Bool {
        records.contains { $0.temperatureCelsius != nil }
    }

    var endDate: Date {
        startDate.addingTimeInterval(duration)
    }

    var isIntervalWorkout: Bool {
        let activeCount = laps.filter { $0.kind == .active }.count
        let restCount = laps.filter { $0.kind == .rest }.count
        return activeCount >= 2 && restCount >= 1
    }

    func applyingWorkoutStructureSelection(_ selection: WorkoutStructureSelection) -> ActivityTimeline {
        let result = WorkoutStructureAnalyzer.analyze(
            laps: laps,
            source: selection == .auto ? .auto : .userOverride,
            forcedKind: {
                switch selection {
                case .auto:
                    nil
                case .normal:
                    .normal
                case .structured:
                    .structured
                }
            }()
        )
        var copy = self
        copy.laps = result.laps
        copy.workoutStructure = result.analysis
        return copy
    }

    func timestamp(at elapsedTime: TimeInterval) -> Date {
        startDate.addingTimeInterval(clampedElapsedTime(elapsedTime))
    }

    func activeElapsedTime(at elapsedTime: TimeInterval) -> TimeInterval {
        let t = clampedElapsedTime(elapsedTime)
        let pausedTime = mergedTimerPausedSegments(upTo: t).reduce(0) { total, segment in
            total + max(segment.end - segment.start, 0)
        }
        return max(t - pausedTime, 0)
    }

    func annotatedSegment(at elapsedTime: TimeInterval) -> ActivityAnnotatedSegment? {
        let t = clampedElapsedTime(elapsedTime)
        return annotatedSegments.first { segment in
            t >= segment.startElapsedTime && t < segment.endElapsedTime
        }
    }

    func distance(at elapsedTime: TimeInterval) -> Double {
        interpolatedValue(at: elapsedTime, keyPath: \.distanceMeters) ?? (duration > 0 ? distanceMeters * clampedElapsedTime(elapsedTime) / duration : 0)
    }

    func heartRate(at elapsedTime: TimeInterval) -> Int? {
        interpolatedValue(at: elapsedTime, keyPath: \.heartRate).map { Int($0.rounded()) }
    }

    func pace(at elapsedTime: TimeInterval) -> Double? {
        interpolatedValue(at: elapsedTime, keyPath: \.paceSecondsPerKilometer)
    }

    /// Speed in meters per second, interpolated in the speed domain so a stop
    /// (pace 0 in the file) reads as 0 rather than an infinite pace.
    func speed(at elapsedTime: TimeInterval) -> Double? {
        interpolatedValue(at: elapsedTime, keyPath: \.speedMetersPerSecond)
    }

    /// Half-width of the centered window for vertical speed and course.
    static let derivativeHalfWindow: TimeInterval = 5
    /// Below this movement across the course window the course is undefined.
    static let minimumCourseDistanceMeters = 5.0

    /// Elevation change in meters per second (positive when climbing), over a
    /// centered 10-second window clamped to the activity.
    func verticalSpeed(at elapsedTime: TimeInterval) -> Double? {
        let window = derivativeWindow(at: elapsedTime)
        guard window.end > window.start,
              let lower = elevation(at: window.start),
              let upper = elevation(at: window.end) else { return nil }
        return (upper - lower) / (window.end - window.start)
    }

    /// Direction of travel over ground in degrees clockwise from true north
    /// (0..<360), over a centered 10-second window. Nil without GPS or when
    /// the activity moved less than 5 m in that window.
    func course(at elapsedTime: TimeInterval) -> Double? {
        let window = derivativeWindow(at: elapsedTime)
        guard window.end > window.start,
              let from = routePoint(at: window.start),
              let to = routePoint(at: window.end),
              Self.groundDistance(from: from, to: to) >= Self.minimumCourseDistanceMeters else { return nil }
        return Self.bearing(from: from, to: to)
    }

    private func derivativeWindow(at elapsedTime: TimeInterval) -> (start: TimeInterval, end: TimeInterval) {
        let time = clampedElapsedTime(elapsedTime)
        return (
            clampedElapsedTime(time - Self.derivativeHalfWindow),
            clampedElapsedTime(time + Self.derivativeHalfWindow)
        )
    }

    static func groundDistance(from: RoutePoint, to: RoutePoint) -> Double {
        let radius = 6_371_000.0
        let lat1 = from.latitude * .pi / 180
        let lat2 = to.latitude * .pi / 180
        let deltaLat = lat2 - lat1
        let deltaLon = (to.longitude - from.longitude) * .pi / 180
        let haversine = sin(deltaLat / 2) * sin(deltaLat / 2)
            + cos(lat1) * cos(lat2) * sin(deltaLon / 2) * sin(deltaLon / 2)
        return 2 * radius * atan2(sqrt(haversine), sqrt(max(1 - haversine, 0)))
    }

    static func bearing(from: RoutePoint, to: RoutePoint) -> Double {
        let lat1 = from.latitude * .pi / 180
        let lat2 = to.latitude * .pi / 180
        let deltaLon = (to.longitude - from.longitude) * .pi / 180
        let east = sin(deltaLon) * cos(lat2)
        let north = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(deltaLon)
        let degrees = atan2(east, north) * 180 / .pi
        let normalized = degrees.truncatingRemainder(dividingBy: 360)
        return normalized < 0 ? normalized + 360 : normalized
    }

    /// Cumulative session average: elapsed / (distance km). Matches watch Avg Pace.
    func avgPace(at elapsedTime: TimeInterval) -> Double? {
        let t = clampedElapsedTime(elapsedTime)
        let meters = distance(at: elapsedTime)
        guard t > 0, meters > 0 else { return nil }
        return t / (meters / 1000.0)
    }

    /// Running average within the current lap (updates during the lap).
    func lapPace(at elapsedTime: TimeInterval) -> Double? {
        guard let lap = currentLap(at: elapsedTime) else { return nil }
        let t = clampedElapsedTime(elapsedTime)
        let inLapTime = t - lap.startElapsedTime
        let inLapDistance = distance(at: elapsedTime) - lap.startDistanceMeters
        guard inLapTime > 0, inLapDistance > 0 else { return nil }
        return inLapTime / (inLapDistance / 1000.0)
    }

    func elevation(at elapsedTime: TimeInterval) -> Double? {
        interpolatedValue(at: elapsedTime, keyPath: \.elevationMeters)
    }

    func elevationGain(at elapsedTime: TimeInterval) -> Double? {
        guard !elevationGainSamples.isEmpty else { return nil }
        let t = clampedElapsedTime(elapsedTime)

        // Binary search for the first elevation sample strictly after `t`.
        var low = 0
        var high = elevationGainSamples.count
        while low < high {
            let mid = low + (high - low) / 2
            if elevationGainSamples[mid].elapsedTime <= t {
                low = mid + 1
            } else {
                high = mid
            }
        }
        guard low > 0 else { return nil }

        let previous = elevationGainSamples[low - 1]
        var gain = previous.cumulativeGain

        if low < elevationGainSamples.count,
           t > previous.elapsedTime,
           let current = elevation(at: t) {
            let nextElevation = elevationGainSamples[low].elevationMeters
            let cappedCurrent = min(
                max(current, min(previous.elevationMeters, nextElevation)),
                max(previous.elevationMeters, nextElevation)
            )
            gain += max(cappedCurrent - previous.elevationMeters, 0)
        }

        return gain
    }

    /// The stored cadence (the file's per-cycle value doubled), whatever the
    /// sport. Display and signals use `stepCadence` or `cadenceRPM`.
    func cadence(at elapsedTime: TimeInterval) -> Int? {
        interpolatedValue(at: elapsedTime, keyPath: \.cadence).map { Int($0.rounded()) }
    }

    var cadenceKind: ActivityCadenceKind { ActivityCadenceKind(sport: sport) }

    /// Steps per minute; nil unless the sport counts steps.
    func stepCadence(at elapsedTime: TimeInterval) -> Int? {
        cadenceKind == .steps ? cadence(at: elapsedTime) : nil
    }

    /// Crank revolutions per minute; nil unless the activity is cycling.
    func cadenceRPM(at elapsedTime: TimeInterval) -> Double? {
        guard cadenceKind == .revolutions else { return nil }
        return interpolatedValue(at: elapsedTime, keyPath: \.cadence).map { $0 / 2 }
    }

    func lapStepCadence(_ lap: LapRecord) -> Int? {
        cadenceKind == .steps ? lap.avgCadenceSPM : nil
    }

    func lapCadenceRPM(_ lap: LapRecord) -> Double? {
        cadenceKind == .revolutions ? lap.avgCadenceSPM.map { Double($0) / 2 } : nil
    }

    func power(at elapsedTime: TimeInterval) -> Int? {
        interpolatedValue(at: elapsedTime, keyPath: \.powerWatts).map { Int($0.rounded()) }
    }

    func calories(at elapsedTime: TimeInterval) -> Double? {
        interpolatedValue(at: elapsedTime, keyPath: \.calories)
    }

    func verticalOscillation(at elapsedTime: TimeInterval) -> Double? {
        interpolatedValue(at: elapsedTime, keyPath: \.verticalOscillationMM)
    }

    func groundContactTime(at elapsedTime: TimeInterval) -> Double? {
        interpolatedValue(at: elapsedTime, keyPath: \.groundContactTimeMS)
    }

    func strideLength(at elapsedTime: TimeInterval) -> Double? {
        interpolatedValue(at: elapsedTime, keyPath: \.strideLengthM)
    }

    func verticalRatio(at elapsedTime: TimeInterval) -> Double? {
        guard let osc = verticalOscillation(at: elapsedTime),
              let stride = strideLength(at: elapsedTime),
              stride > 0 else { return nil }
        // osc is in mm, stride is in m → convert stride to mm for ratio
        return osc / (stride * 1000) * 100
    }

    func groundContactBalance(at elapsedTime: TimeInterval) -> Double? {
        interpolatedValue(at: elapsedTime, keyPath: \.groundContactBalance)
    }

    func temperature(at elapsedTime: TimeInterval) -> Double? {
        interpolatedValue(at: elapsedTime, keyPath: \.temperatureCelsius)
    }

    func grade(at elapsedTime: TimeInterval) -> Double? {
        interpolatedValue(at: elapsedTime, keyPath: \.gradePercent)
    }

    // MARK: - Lap queries

    func currentLap(at elapsedTime: TimeInterval) -> LapRecord? {
        let t = clampedElapsedTime(elapsedTime)
        return laps.last { $0.startElapsedTime <= t }
    }

    func previousLap(at elapsedTime: TimeInterval) -> LapRecord? {
        guard let cur = currentLap(at: elapsedTime),
              let idx = laps.firstIndex(where: { $0.id == cur.id }),
              idx > 0 else { return nil }
        return laps[idx - 1]
    }

    /// Most recent lap with kind == .active that has already ended.
    func lastActiveLap(at elapsedTime: TimeInterval) -> LapRecord? {
        let t = clampedElapsedTime(elapsedTime)
        return laps.last { $0.kind == .active && $0.endElapsedTime <= t }
    }

    func lapElapsedTime(at elapsedTime: TimeInterval) -> TimeInterval {
        guard let lap = currentLap(at: elapsedTime) else { return elapsedTime }
        return max(clampedElapsedTime(elapsedTime) - lap.startElapsedTime, 0)
    }

    func lapProgress(at elapsedTime: TimeInterval, byDistance: Bool) -> Double {
        guard let lap = currentLap(at: elapsedTime) else { return 0 }
        if byDistance {
            guard lap.totalDistanceMeters > 0 else { return 0 }
            let traveled = distance(at: elapsedTime) - lap.startDistanceMeters
            return min(max(traveled / lap.totalDistanceMeters, 0), 1)
        } else {
            guard lap.totalElapsedTime > 0 else { return 0 }
            let inLap = clampedElapsedTime(elapsedTime) - lap.startElapsedTime
            return min(max(inLap / lap.totalElapsedTime, 0), 1)
        }
    }

    // MARK: - Recovery HR queries

    /// Max HR recorded from the start of the current lap up to elapsedTime.
    /// Useful for rest laps: captures the HR peak that occurs just after
    /// stopping a hard interval.
    func recoveryPeakHR(at elapsedTime: TimeInterval) -> Int? {
        guard let lap = currentLap(at: elapsedTime), !records.isEmpty else { return nil }
        let t = clampedElapsedTime(elapsedTime)
        var index = firstRecordIndex(atOrAfter: lap.startElapsedTime)
        var peak: Int?
        while index < records.count {
            let record = records[index]
            if record.elapsedTime > t { break }
            if let hr = record.heartRate {
                peak = peak.map { max($0, hr) } ?? hr
            }
            index += 1
        }
        return peak
    }

    /// Computes peak HR, drop, and drop percentage in a single lap-slice scan.
    func recoveryHeartRateSnapshot(at elapsedTime: TimeInterval) -> RecoveryHeartRateSnapshot {
        guard let peak = recoveryPeakHR(at: elapsedTime) else {
            return RecoveryHeartRateSnapshot(peakHeartRate: nil, drop: nil, dropPercent: nil)
        }
        guard let current = heartRate(at: elapsedTime) else {
            return RecoveryHeartRateSnapshot(peakHeartRate: peak, drop: nil, dropPercent: nil)
        }
        let drop = max(peak - current, 0)
        let dropPercent = peak > 0 ? Double(drop) / Double(peak) * 100 : nil
        return RecoveryHeartRateSnapshot(peakHeartRate: peak, drop: drop, dropPercent: dropPercent)
    }

    /// How many bpm the HR has dropped from the lap peak to now.
    func recoveryDrop(at elapsedTime: TimeInterval) -> Int? {
        recoveryHeartRateSnapshot(at: elapsedTime).drop
    }

    /// Percentage of peak HR that has been shed (drop / peak × 100).
    func recoveryDropPercent(at elapsedTime: TimeInterval) -> Double? {
        recoveryHeartRateSnapshot(at: elapsedTime).dropPercent
    }

    /// How far the current HR is above a target (positive = still above target).
    func recoveryGapToTarget(at elapsedTime: TimeInterval, targetHR: Int) -> Int? {
        guard let current = heartRate(at: elapsedTime) else { return nil }
        return max(current - targetHR, 0)
    }

    var routePoints: [RoutePoint] {
        records.compactMap(routePoint(from:))
    }

    private func routePoint(from record: ActivityRecord) -> RoutePoint? {
        guard let latitude = record.latitude, let longitude = record.longitude else {
            return nil
        }
        return RoutePoint(
            elapsedTime: record.elapsedTime,
            latitude: latitude,
            longitude: longitude,
            distanceMeters: record.distanceMeters,
            paceSecondsPerKilometer: record.paceSecondsPerKilometer,
            heartRate: record.heartRate,
            elevationMeters: record.elevationMeters
        )
    }

    /// Interpolated route position at `elapsedTime`.
    ///
    /// Reads `records` directly instead of materializing `routePoints`: the
    /// route map layout asks for one point per frame, and building several
    /// thousand `RoutePoint` values for a single lookup dominated that path.
    func routePoint(at elapsedTime: TimeInterval) -> RoutePoint? {
        guard !records.isEmpty else {
            return nil
        }

        let elapsedTime = clampedElapsedTime(elapsedTime)
        let insertion = firstRecordIndex(atOrAfter: elapsedTime)
        if insertion < records.count,
           records[insertion].elapsedTime == elapsedTime,
           let exact = routePoint(from: records[insertion]) {
            return exact
        }

        var beforeIndex = insertion - 1
        while beforeIndex >= 0, !records[beforeIndex].hasRouteCoordinate {
            beforeIndex -= 1
        }
        guard beforeIndex >= 0, let before = routePoint(from: records[beforeIndex]) else {
            // The playhead precedes the first coordinate: clamp to it, like
            // the previous `points.first` fallback.
            var index = insertion
            while index < records.count, !records[index].hasRouteCoordinate {
                index += 1
            }
            return index < records.count ? routePoint(from: records[index]) : nil
        }

        var afterIndex = insertion
        while afterIndex < records.count, !records[afterIndex].hasRouteCoordinate {
            afterIndex += 1
        }
        guard afterIndex < records.count,
              let after = routePoint(from: records[afterIndex]),
              after.elapsedTime > before.elapsedTime else {
            return before
        }

        let progress = (elapsedTime - before.elapsedTime) / (after.elapsedTime - before.elapsedTime)
        return RoutePoint(
            elapsedTime: elapsedTime,
            latitude: before.latitude + (after.latitude - before.latitude) * progress,
            longitude: before.longitude + (after.longitude - before.longitude) * progress,
            distanceMeters: interpolateOptional(before.distanceMeters, after.distanceMeters, progress: progress),
            paceSecondsPerKilometer: interpolateOptional(before.paceSecondsPerKilometer, after.paceSecondsPerKilometer, progress: progress),
            heartRate: interpolateOptional(before.heartRate.map(Double.init), after.heartRate.map(Double.init), progress: progress).map { Int($0.rounded()) },
            elevationMeters: interpolateOptional(before.elevationMeters, after.elevationMeters, progress: progress)
        )
    }

    private func interpolatedValue(at elapsedTime: TimeInterval, keyPath: KeyPath<ActivityRecord, Double?>) -> Double? {
        interpolate(at: elapsedTime) { $0[keyPath: keyPath] }
    }

    private func interpolatedValue(at elapsedTime: TimeInterval, keyPath: KeyPath<ActivityRecord, Int?>) -> Double? {
        interpolate(at: elapsedTime) { $0[keyPath: keyPath].map(Double.init) }
    }

    /// Interpolates a metric at `elapsedTime`.
    ///
    /// Records are stored in elapsed-time order by every parser. Resolving a
    /// chart series asks for hundreds of values per frame (`samples` up to
    /// 1024), so the neighbours are found by binary search. A linear scan made
    /// each lookup touch every record; a full-series resolve then cost tens of
    /// millions of closure calls and dominated preview frame time.
    private func interpolate(at elapsedTime: TimeInterval, value: (ActivityRecord) -> Double?) -> Double? {
        let elapsedTime = clampedElapsedTime(elapsedTime)
        guard !records.isEmpty else {
            return nil
        }

        let insertion = firstRecordIndex(atOrAfter: elapsedTime)
        if insertion < records.count,
           records[insertion].elapsedTime == elapsedTime,
           let exactValue = value(records[insertion]) {
            return exactValue
        }

        var beforeIndex = insertion - 1
        while beforeIndex >= 0, value(records[beforeIndex]) == nil {
            beforeIndex -= 1
        }
        var afterIndex = insertion
        while afterIndex < records.count, value(records[afterIndex]) == nil {
            afterIndex += 1
        }

        guard beforeIndex >= 0 else {
            return afterIndex < records.count ? value(records[afterIndex]) : nil
        }
        let before = records[beforeIndex]
        guard let beforeValue = value(before) else {
            return afterIndex < records.count ? value(records[afterIndex]) : nil
        }
        guard afterIndex < records.count,
              let afterValue = value(records[afterIndex]),
              records[afterIndex].elapsedTime > before.elapsedTime else {
            return beforeValue
        }

        let progress = (elapsedTime - before.elapsedTime)
            / (records[afterIndex].elapsedTime - before.elapsedTime)
        return beforeValue + (afterValue - beforeValue) * progress
    }

    /// Index of the first record whose elapsed time is greater than or equal to
    /// `time`, or `records.count` when every record precedes it.
    private func firstRecordIndex(atOrAfter time: TimeInterval) -> Int {
        var low = 0
        var high = records.count
        while low < high {
            let mid = low + (high - low) / 2
            if records[mid].elapsedTime < time {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return low
    }

    private func clampedElapsedTime(_ elapsedTime: TimeInterval) -> TimeInterval {
        min(max(elapsedTime, 0), duration)
    }

    private func mergedTimerPausedSegments(upTo elapsedTime: TimeInterval) -> [(start: TimeInterval, end: TimeInterval)] {
        let intervals = annotatedSegments
            .filter { $0.kind == .timerPaused }
            .compactMap { segment -> (start: TimeInterval, end: TimeInterval)? in
                let start = min(max(segment.startElapsedTime, 0), elapsedTime)
                let end = min(max(segment.endElapsedTime, 0), elapsedTime)
                guard end > start else { return nil }
                return (start, end)
            }
            .sorted { $0.start < $1.start }

        guard var current = intervals.first else {
            return []
        }

        var merged: [(start: TimeInterval, end: TimeInterval)] = []
        for interval in intervals.dropFirst() {
            if interval.start <= current.end {
                current.end = max(current.end, interval.end)
            } else {
                merged.append(current)
                current = interval
            }
        }
        merged.append(current)
        return merged
    }

    private func interpolateOptional(_ before: Double?, _ after: Double?, progress: Double) -> Double? {
        guard let before else {
            return after
        }
        guard let after else {
            return before
        }
        return before + (after - before) * progress
    }

    static let empty = ActivityTimeline(
        startDate: Date(timeIntervalSince1970: 0),
        duration: 0,
        distanceMeters: 0,
        records: [],
        laps: [],
        annotatedSegments: [],
        workoutStructure: .normalAuto
    )
}

enum ActivityAnnotatedSegmentKind: String, Equatable, Codable {
    case timerPaused

    var label: String {
        switch self {
        case .timerPaused:
            "Timer Paused"
        }
    }
}

struct ActivityAnnotatedSegment: Identifiable, Equatable, Codable {
    var id = UUID()
    var kind: ActivityAnnotatedSegmentKind
    var startElapsedTime: TimeInterval
    var endElapsedTime: TimeInterval

    var duration: TimeInterval {
        max(endElapsedTime - startElapsedTime, 0)
    }
}

struct ActivityRecord: Identifiable, Equatable, Codable {
    var id = UUID()
    var elapsedTime: TimeInterval
    var timestamp: Date
    var distanceMeters: Double?
    var heartRate: Int?
    var paceSecondsPerKilometer: Double?
    var elevationMeters: Double?
    var cadence: Int?
    var powerWatts: Int?
    var calories: Double?
    var latitude: Double?
    var longitude: Double?
    var verticalOscillationMM: Double?
    var groundContactTimeMS: Double?
    var strideLengthM: Double?
    var groundContactBalance: Double?
    var temperatureCelsius: Double?
    var gradePercent: Double?
    var genericFields: [String: Double]

    init(
        elapsedTime: TimeInterval,
        timestamp: Date,
        distanceMeters: Double?,
        heartRate: Int?,
        paceSecondsPerKilometer: Double?,
        elevationMeters: Double?,
        cadence: Int?,
        powerWatts: Int?,
        calories: Double?,
        latitude: Double? = nil,
        longitude: Double? = nil,
        verticalOscillationMM: Double? = nil,
        groundContactTimeMS: Double? = nil,
        strideLengthM: Double? = nil,
        groundContactBalance: Double? = nil,
        temperatureCelsius: Double? = nil,
        gradePercent: Double? = nil,
        genericFields: [String: Double] = [:]
    ) {
        self.elapsedTime = elapsedTime
        self.timestamp = timestamp
        self.distanceMeters = distanceMeters
        self.heartRate = heartRate
        self.paceSecondsPerKilometer = paceSecondsPerKilometer
        self.elevationMeters = elevationMeters
        self.cadence = cadence
        self.powerWatts = powerWatts
        self.calories = calories
        self.latitude = latitude
        self.longitude = longitude
        self.verticalOscillationMM = verticalOscillationMM
        self.groundContactTimeMS = groundContactTimeMS
        self.strideLengthM = strideLengthM
        self.groundContactBalance = groundContactBalance
        self.temperatureCelsius = temperatureCelsius
        self.gradePercent = gradePercent
        self.genericFields = genericFields
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case elapsedTime
        case timestamp
        case distanceMeters
        case heartRate
        case paceSecondsPerKilometer
        case elevationMeters
        case cadence
        case powerWatts
        case calories
        case latitude
        case longitude
        case verticalOscillationMM
        case groundContactTimeMS
        case strideLengthM
        case groundContactBalance
        case temperatureCelsius
        case gradePercent
        case genericFields
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        elapsedTime = try container.decode(TimeInterval.self, forKey: .elapsedTime)
        timestamp = try container.decode(Date.self, forKey: .timestamp)
        distanceMeters = try container.decodeIfPresent(Double.self, forKey: .distanceMeters)
        heartRate = try container.decodeIfPresent(Int.self, forKey: .heartRate)
        paceSecondsPerKilometer = try container.decodeIfPresent(Double.self, forKey: .paceSecondsPerKilometer)
        elevationMeters = try container.decodeIfPresent(Double.self, forKey: .elevationMeters)
        cadence = try container.decodeIfPresent(Int.self, forKey: .cadence)
        powerWatts = try container.decodeIfPresent(Int.self, forKey: .powerWatts)
        calories = try container.decodeIfPresent(Double.self, forKey: .calories)
        latitude = try container.decodeIfPresent(Double.self, forKey: .latitude)
        longitude = try container.decodeIfPresent(Double.self, forKey: .longitude)
        verticalOscillationMM = try container.decodeIfPresent(Double.self, forKey: .verticalOscillationMM)
        groundContactTimeMS = try container.decodeIfPresent(Double.self, forKey: .groundContactTimeMS)
        strideLengthM = try container.decodeIfPresent(Double.self, forKey: .strideLengthM)
        groundContactBalance = try container.decodeIfPresent(Double.self, forKey: .groundContactBalance)
        temperatureCelsius = try container.decodeIfPresent(Double.self, forKey: .temperatureCelsius)
        gradePercent = try container.decodeIfPresent(Double.self, forKey: .gradePercent)
        genericFields = try container.decodeIfPresent([String: Double].self, forKey: .genericFields) ?? [:]
    }
}

extension ActivityRecord {
    /// Whether this record can contribute a route position. Route lookups skip
    /// records without a coordinate instead of materializing every point.
    var hasRouteCoordinate: Bool {
        latitude != nil && longitude != nil
    }

    /// Speed derived from the stored pace; a pace of 0 marks a stop.
    var speedMetersPerSecond: Double? {
        paceSecondsPerKilometer.map { $0 > 0 ? 1000 / $0 : 0 }
    }
}

struct RoutePoint: Equatable, Codable {
    var elapsedTime: TimeInterval
    var latitude: Double
    var longitude: Double
    var distanceMeters: Double?
    var paceSecondsPerKilometer: Double?
    var heartRate: Int?
    var elevationMeters: Double?
}

struct RouteBounds: Equatable, Hashable, Codable {
    var minLatitude: Double
    var maxLatitude: Double
    var minLongitude: Double
    var maxLongitude: Double
}

struct RouteGeometry: Equatable {
    var points: [RoutePoint]
    var bounds: RouteBounds
    var distanceMeters: Double
}
