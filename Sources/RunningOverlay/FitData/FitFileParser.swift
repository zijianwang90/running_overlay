import Foundation

enum FitFileParserError: LocalizedError {
    case invalidHeader(String)
    case malformedData(offset: Int, reason: String)
    case undefinedLocalMessage(type: UInt8, offset: Int)
    case missingActivityTime

    var errorDescription: String? {
        switch self {
        case .invalidHeader(let reason):
            "The selected file is not a valid FIT file. \(reason)"
        case .malformedData(let offset, let reason):
            "FIT parsing failed at byte \(offset): \(reason)"
        case .undefinedLocalMessage(let type, let offset):
            "FIT parsing failed at byte \(offset): local message \(type) has no definition."
        case .missingActivityTime:
            "The FIT file did not contain enough timing data to build an activity timeline."
        }
    }
}

struct FitFileParser {
    private let data: Data
    private var offset = 0
    private var definitions: [UInt8: FitDefinitionMessage] = [:]
    private var records: [ActivityRecord] = []
    private var rawLaps: [RawLap] = []
    private var timerEvents: [TimerEvent] = []
    private var sessionStartDate: Date?
    private var sessionElapsedTime: TimeInterval?
    private var sessionDistanceMeters: Double?
    private var sessionCalories: Double?
    private var sessionSports: [String] = []
    private var fileSport: String?

    private struct TimerEvent {
        enum EventType {
            case start
            case stop
        }

        var timestamp: Date
        var type: EventType
    }

    private struct RawLap {
        var startTimestamp: Date?
        var totalElapsedTime: TimeInterval
        var totalDistanceMeters: Double
        var avgSpeedMS: Double?
        var avgHeartRate: Int?
        var maxHeartRate: Int?
        var avgCadenceStrides: Int?   // strides/min from FIT field 17
        var avgPowerWatts: Int?
        var totalAscent: Int?
        var totalCalories: Double?
    }

    init(data: Data) {
        self.data = data
    }

    static func parse(url: URL) throws -> ActivityTimeline {
        let data = try Data(contentsOf: url)
        var parser = FitFileParser(data: data)
        return try parser.parse()
    }

    mutating func parse() throws -> ActivityTimeline {
        let dataRange = try readHeader()
        offset = dataRange.lowerBound

        while offset < dataRange.upperBound {
            try readMessage(dataEnd: dataRange.upperBound)
        }

        if let firstRecordDate = records.map(\.timestamp).min() {
            let startDate = sessionStartDate ?? firstRecordDate
            let normalizedRecords = records
                .map { record in
                    var normalized = record
                    normalized.elapsedTime = max(record.timestamp.timeIntervalSince(startDate), 0)
                    return normalized
                }
                .sorted { $0.elapsedTime < $1.elapsedTime }
            let duration = sessionElapsedTime ?? max(normalizedRecords.map(\.elapsedTime).max() ?? 0, 1)
            let distance = sessionDistanceMeters ?? records.compactMap(\.distanceMeters).max() ?? 0
            let recordsWithCalories = recordsWithEstimatedCalories(
                normalizedRecords,
                startDate: startDate,
                duration: duration
            )
            let lapRecords = buildLapRecords(startDate: startDate)
            let workoutResult = WorkoutStructureAnalyzer.analyze(laps: lapRecords)
            let annotatedSegments = buildAnnotatedSegments(startDate: startDate, duration: duration)
            return ActivityTimeline(
                startDate: startDate,
                duration: duration,
                distanceMeters: distance,
                records: recordsWithCalories,
                laps: workoutResult.laps,
                annotatedSegments: annotatedSegments,
                workoutStructure: workoutResult.analysis,
                sport: ActivitySport.combined(sessions: sessionSports, fileSport: fileSport)
            )
        }

        if let startDate = sessionStartDate, let elapsed = sessionElapsedTime {
            let annotatedSegments = buildAnnotatedSegments(startDate: startDate, duration: elapsed)
            return ActivityTimeline(
                startDate: startDate,
                duration: elapsed,
                distanceMeters: sessionDistanceMeters ?? 0,
                records: [],
                laps: [],
                annotatedSegments: annotatedSegments,
                workoutStructure: .normalAuto,
                sport: ActivitySport.combined(sessions: sessionSports, fileSport: fileSport)
            )
        }

        throw FitFileParserError.missingActivityTime
    }

    private mutating func readHeader() throws -> Range<Int> {
        guard data.count >= 14 else {
            throw FitFileParserError.invalidHeader("File is shorter than the minimum FIT header.")
        }

        let headerSize = Int(data[0])
        guard headerSize == 12 || headerSize == 14, data.count >= headerSize else {
            throw FitFileParserError.invalidHeader("Unsupported header size \(headerSize).")
        }

        let signature = String(bytes: data[8..<12], encoding: .ascii)
        guard signature == ".FIT" else {
            throw FitFileParserError.invalidHeader("Missing .FIT signature.")
        }

        let dataSize = Int(readUInt32(at: 4, architecture: .littleEndian))
        let dataStart = headerSize
        let dataEnd = dataStart + dataSize
        guard dataEnd <= data.count else {
            throw FitFileParserError.invalidHeader("Declared data size exceeds file length.")
        }

        return dataStart..<dataEnd
    }

    private mutating func readMessage(dataEnd: Int) throws {
        let header = try readUInt8(dataEnd: dataEnd)

        if header & 0x80 != 0 {
            let localMessageType = (header >> 5) & 0x03
            try readDataMessage(localMessageType: localMessageType, dataEnd: dataEnd)
            return
        }

        let localMessageType = header & 0x0F
        if header & 0x40 != 0 {
            try readDefinitionMessage(
                localMessageType: localMessageType,
                hasDeveloperFields: header & 0x20 != 0,
                dataEnd: dataEnd
            )
        } else {
            try readDataMessage(localMessageType: localMessageType, dataEnd: dataEnd)
        }
    }

    private mutating func readDefinitionMessage(
        localMessageType: UInt8,
        hasDeveloperFields: Bool,
        dataEnd: Int
    ) throws {
        _ = try readUInt8(dataEnd: dataEnd)
        let architectureByte = try readUInt8(dataEnd: dataEnd)
        let architecture: FitArchitecture = architectureByte == 0 ? .littleEndian : .bigEndian
        let globalMessageNumber = try readUInt16(dataEnd: dataEnd, architecture: architecture)
        let fieldCount = Int(try readUInt8(dataEnd: dataEnd))

        var fields: [FitFieldDefinition] = []
        for _ in 0..<fieldCount {
            fields.append(FitFieldDefinition(
                number: try readUInt8(dataEnd: dataEnd),
                size: Int(try readUInt8(dataEnd: dataEnd)),
                baseType: try readUInt8(dataEnd: dataEnd)
            ))
        }

        var developerFields: [FitDeveloperFieldDefinition] = []
        if hasDeveloperFields {
            let developerFieldCount = Int(try readUInt8(dataEnd: dataEnd))
            for _ in 0..<developerFieldCount {
                developerFields.append(FitDeveloperFieldDefinition(
                    number: try readUInt8(dataEnd: dataEnd),
                    size: Int(try readUInt8(dataEnd: dataEnd)),
                    developerDataIndex: try readUInt8(dataEnd: dataEnd)
                ))
            }
        }

        definitions[localMessageType] = FitDefinitionMessage(
            architecture: architecture,
            globalMessageNumber: globalMessageNumber,
            fields: fields,
            developerFields: developerFields
        )
    }

    private mutating func readDataMessage(localMessageType: UInt8, dataEnd: Int) throws {
        guard let definition = definitions[localMessageType] else {
            throw FitFileParserError.undefinedLocalMessage(type: localMessageType, offset: offset)
        }

        var fieldValues: [UInt8: Data] = [:]
        for field in definition.fields {
            guard offset + field.size <= dataEnd else {
                throw FitFileParserError.malformedData(offset: offset, reason: "Field \(field.number) exceeds FIT data section.")
            }
            fieldValues[field.number] = data[offset..<offset + field.size]
            offset += field.size
        }

        var developerFieldValues: [FitDeveloperFieldDefinition: Data] = [:]
        for field in definition.developerFields {
            guard offset + field.size <= dataEnd else {
                throw FitFileParserError.malformedData(offset: offset, reason: "Developer field \(field.number) exceeds FIT data section.")
            }
            developerFieldValues[field] = data[offset..<offset + field.size]
            offset += field.size
        }

        switch definition.globalMessageNumber {
        case 20:
            if let record = makeActivityRecord(
                from: fieldValues,
                definitions: definition.fields,
                developerFields: developerFieldValues,
                architecture: definition.architecture
            ) {
                records.append(record)
            }
        case 18:
            readSession(from: fieldValues, architecture: definition.architecture)
            if let sport = Self.sport(from: fieldValues, sportField: 5, subSportField: 6) {
                sessionSports.append(sport)
            }
        case 12:
            if fileSport == nil {
                fileSport = Self.sport(from: fieldValues, sportField: 0, subSportField: 1)
            }
        case 19:
            if let lap = makeLap(from: fieldValues, architecture: definition.architecture) {
                rawLaps.append(lap)
            }
        case 21:
            if let event = makeTimerEvent(from: fieldValues, architecture: definition.architecture) {
                timerEvents.append(event)
            }
        default:
            break
        }
    }

    private static func sport(from fields: [UInt8: Data], sportField: UInt8, subSportField: UInt8) -> String? {
        guard let sport = fields[sportField]?.first else { return nil }
        let subSport = fields[subSportField]?.first.flatMap { $0 == 0xFF ? nil : $0 }
        return ActivitySport.fromFIT(sport: sport, subSport: subSport)
    }

    private mutating func readSession(from fields: [UInt8: Data], architecture: FitArchitecture) {
        if let rawStart = uint32(fields[2], architecture: architecture), rawStart != UInt32.max {
            sessionStartDate = fitDate(rawStart)
        }
        if let elapsedRaw = uint32(fields[7], architecture: architecture), elapsedRaw != UInt32.max {
            sessionElapsedTime = Double(elapsedRaw) / 1000
        }
        if let distanceRaw = uint32(fields[9], architecture: architecture), distanceRaw != UInt32.max {
            sessionDistanceMeters = Double(distanceRaw) / 100
        }
        if let caloriesRaw = uint16(fields[11], architecture: architecture), caloriesRaw != UInt16.max {
            sessionCalories = Double(caloriesRaw)
        }
    }

    private func makeActivityRecord(
        from fields: [UInt8: Data],
        definitions: [FitFieldDefinition],
        developerFields: [FitDeveloperFieldDefinition: Data],
        architecture: FitArchitecture
    ) -> ActivityRecord? {
        guard let rawTimestamp = uint32(fields[253], architecture: architecture), rawTimestamp != UInt32.max else {
            return nil
        }

        let timestamp = fitDate(rawTimestamp)
        let startDate = sessionStartDate ?? timestamp
        let distance = uint32(fields[5], architecture: architecture).flatMap(validUInt32).map { Double($0) / 100 }
        let speed = uint16(fields[6], architecture: architecture).flatMap(validUInt16).map { Double($0) / 1000 }
        let heartRate = fields[3].flatMap(uint8).flatMap(validUInt8).map(Int.init)
        let cadenceInt = fields[4].flatMap(uint8).flatMap(validUInt8).map(Double.init)
        let cadenceFrac = fields[53].flatMap(uint8).flatMap(validUInt8).map { Double($0) / 128.0 } ?? 0
        let cadence = cadenceInt.map { Int((($0 + cadenceFrac) * 2).rounded()) }  // strides→spm
        let altitude = uint16(fields[2], architecture: architecture).flatMap(validUInt16).map { Double($0) / 5 - 500 }
        let power = uint16(fields[7], architecture: architecture).flatMap(validUInt16).map(Int.init)
        let calories = uint16(fields[33], architecture: architecture).flatMap(validUInt16).map(Double.init)
        let latitude = int32(fields[0], architecture: architecture).flatMap(validInt32).map(semicirclesToDegrees)
        let longitude = int32(fields[1], architecture: architecture).flatMap(validInt32).map(semicirclesToDegrees)
        let verticalOscillation = uint16(fields[39], architecture: architecture).flatMap(validUInt16).map { Double($0) / 10.0 }
        let groundContactTime = uint16(fields[41], architecture: architecture).flatMap(validUInt16).map { Double($0) / 10.0 }
        let strideLength = uint16(fields[84], architecture: architecture).flatMap(validUInt16).map { Double($0) / 10_000.0 }
        let groundContactBalance = parseGroundContactBalance(fields[30])
        let temperature = int8(fields[13]).flatMap(validInt8).map(Double.init)
        let grade = int16(fields[9], architecture: architecture).flatMap(validInt16).map { Double($0) / 100.0 }
        let genericFields = genericRecordFields(
            fields: fields,
            definitions: definitions,
            developerFields: developerFields,
            architecture: architecture
        )

        return ActivityRecord(
            elapsedTime: max(timestamp.timeIntervalSince(startDate), 0),
            timestamp: timestamp,
            distanceMeters: distance,
            heartRate: heartRate,
            paceSecondsPerKilometer: speed.map { $0 > 0 ? 1000 / $0 : 0 },
            elevationMeters: altitude,
            cadence: cadence,
            powerWatts: power,
            calories: calories,
            latitude: latitude,
            longitude: longitude,
            verticalOscillationMM: verticalOscillation,
            groundContactTimeMS: groundContactTime,
            strideLengthM: strideLength,
            groundContactBalance: groundContactBalance,
            temperatureCelsius: temperature,
            gradePercent: grade,
            genericFields: genericFields
        )
    }

    private func makeLap(from fields: [UInt8: Data], architecture: FitArchitecture) -> RawLap? {
        guard let elapsed = uint32(fields[7], architecture: architecture).flatMap(validUInt32) else { return nil }
        let startRaw = uint32(fields[2], architecture: architecture).flatMap(validUInt32)
        let dist = uint32(fields[9], architecture: architecture).flatMap(validUInt32).map { Double($0) / 100 } ?? 0
        let avgSpeed = uint16(fields[13], architecture: architecture).flatMap(validUInt16).map { Double($0) / 1000 }
        let avgHR = fields[15].flatMap(uint8).flatMap(validUInt8).map(Int.init)
        let maxHR = fields[16].flatMap(uint8).flatMap(validUInt8).map(Int.init)
        let cadenceInt = fields[17].flatMap(uint8).flatMap(validUInt8).map(Double.init)
        let cadenceFrac = fields[58].flatMap(uint8).flatMap(validUInt8).map { Double($0) / 128.0 } ?? 0
        let cadence = cadenceInt.map { Int((($0 + cadenceFrac) * 2).rounded()) }  // strides→spm
        let power = uint16(fields[19], architecture: architecture).flatMap(validUInt16).flatMap { $0 == 0 ? nil : Int($0) }
        let ascent = uint16(fields[21], architecture: architecture).flatMap(validUInt16).map(Int.init)
        let calories = uint16(fields[11], architecture: architecture).flatMap(validUInt16).map(Double.init)
        return RawLap(
            startTimestamp: startRaw.map(fitDate),
            totalElapsedTime: Double(elapsed) / 1000,
            totalDistanceMeters: dist,
            avgSpeedMS: avgSpeed,
            avgHeartRate: avgHR,
            maxHeartRate: maxHR,
            avgCadenceStrides: cadence,
            avgPowerWatts: power,
            totalAscent: ascent,
            totalCalories: calories
        )
    }

    private func recordsWithEstimatedCalories(
        _ normalizedRecords: [ActivityRecord],
        startDate: Date,
        duration: TimeInterval
    ) -> [ActivityRecord] {
        guard !normalizedRecords.contains(where: { $0.calories != nil }) else {
            return normalizedRecords
        }

        if let estimatedByLap = recordsWithLapEstimatedCalories(normalizedRecords, startDate: startDate) {
            return estimatedByLap
        }

        guard let sessionCalories, duration > 0 else {
            return normalizedRecords
        }

        return normalizedRecords.map { record in
            var estimated = record
            estimated.calories = sessionCalories * min(max(record.elapsedTime / duration, 0), 1)
            return estimated
        }
    }

    private func recordsWithLapEstimatedCalories(
        _ normalizedRecords: [ActivityRecord],
        startDate: Date
    ) -> [ActivityRecord]? {
        guard rawLaps.contains(where: { $0.totalCalories != nil }) else { return nil }

        var segments: [CalorieEstimateSegment] = []
        var cumulativeTime = 0.0
        var cumulativeCalories = 0.0

        for raw in rawLaps where !isDegenerateLap(raw) {
            let startElapsed: TimeInterval
            if let ts = raw.startTimestamp {
                startElapsed = max(ts.timeIntervalSince(startDate), 0)
            } else {
                startElapsed = cumulativeTime
            }
            let endElapsed = startElapsed + raw.totalElapsedTime
            let calories = raw.totalCalories ?? 0
            segments.append(CalorieEstimateSegment(
                startElapsedTime: startElapsed,
                endElapsedTime: endElapsed,
                startCalories: cumulativeCalories,
                endCalories: cumulativeCalories + calories
            ))
            cumulativeTime = endElapsed
            cumulativeCalories += calories
        }

        guard !segments.isEmpty, cumulativeCalories > 0 else { return nil }

        return normalizedRecords.map { record in
            var estimated = record
            estimated.calories = estimatedCalories(at: record.elapsedTime, segments: segments)
            return estimated
        }
    }

    private func estimatedCalories(at elapsedTime: TimeInterval, segments: [CalorieEstimateSegment]) -> Double {
        if elapsedTime <= segments[0].startElapsedTime {
            return segments[0].startCalories
        }

        for segment in segments {
            if elapsedTime <= segment.endElapsedTime {
                guard segment.endElapsedTime > segment.startElapsedTime else {
                    return segment.endCalories
                }
                let progress = (elapsedTime - segment.startElapsedTime) / (segment.endElapsedTime - segment.startElapsedTime)
                return segment.startCalories + (segment.endCalories - segment.startCalories) * min(max(progress, 0), 1)
            }
        }

        return segments.last?.endCalories ?? 0
    }

    private func makeTimerEvent(from fields: [UInt8: Data], architecture: FitArchitecture) -> TimerEvent? {
        guard let rawTimestamp = uint32(fields[253], architecture: architecture).flatMap(validUInt32),
              let event = fields[0].flatMap(uint8).flatMap(validUInt8),
              event == 0,
              let eventType = fields[1].flatMap(uint8).flatMap(validUInt8) else {
            return nil
        }

        switch eventType {
        case 0:
            return TimerEvent(timestamp: fitDate(rawTimestamp), type: .start)
        case 1, 4:
            return TimerEvent(timestamp: fitDate(rawTimestamp), type: .stop)
        default:
            return nil
        }
    }

    private func buildLapRecords(startDate: Date) -> [LapRecord] {
        guard !rawLaps.isEmpty else { return [] }
        var result: [LapRecord] = []
        var cumulativeDistance = 0.0
        var cumulativeTime = 0.0

        for raw in rawLaps where !isDegenerateLap(raw) {
            let startElapsed: TimeInterval
            if let ts = raw.startTimestamp {
                startElapsed = max(ts.timeIntervalSince(startDate), 0)
            } else {
                startElapsed = cumulativeTime
            }
            let endElapsed = startElapsed + raw.totalElapsedTime
            let pace = raw.avgSpeedMS.map { $0 > 0 ? 1000 / $0 : 0 }
            result.append(LapRecord(
                lapIndex: result.count,
                startElapsedTime: startElapsed,
                endElapsedTime: endElapsed,
                startDistanceMeters: cumulativeDistance,
                totalDistanceMeters: raw.totalDistanceMeters,
                totalElapsedTime: raw.totalElapsedTime,
                avgPaceSecondsPerKm: pace,
                avgHeartRate: raw.avgHeartRate,
                maxHeartRate: raw.maxHeartRate,
                avgCadenceSPM: raw.avgCadenceStrides,
                avgPowerWatts: raw.avgPowerWatts,
                totalAscent: raw.totalAscent,
                kind: .unknown
            ))
            cumulativeDistance += raw.totalDistanceMeters
            cumulativeTime = endElapsed
        }
        return result
    }

    private func isDegenerateLap(_ lap: RawLap) -> Bool {
        lap.totalElapsedTime <= 0 && lap.totalDistanceMeters <= 0
    }

    private func buildAnnotatedSegments(startDate: Date, duration: TimeInterval) -> [ActivityAnnotatedSegment] {
        let sortedEvents = timerEvents.sorted { $0.timestamp < $1.timestamp }
        var segments: [ActivityAnnotatedSegment] = []
        var pauseStart: TimeInterval?

        for event in sortedEvents {
            let elapsed = min(max(event.timestamp.timeIntervalSince(startDate), 0), duration)
            switch event.type {
            case .stop:
                pauseStart = elapsed
            case .start:
                if let start = pauseStart, elapsed > start {
                    segments.append(ActivityAnnotatedSegment(
                        kind: .timerPaused,
                        startElapsedTime: start,
                        endElapsedTime: elapsed
                    ))
                }
                pauseStart = nil
            }
        }

        if let start = pauseStart, duration > start {
            segments.append(ActivityAnnotatedSegment(
                kind: .timerPaused,
                startElapsedTime: start,
                endElapsedTime: duration
            ))
        }

        return segments
    }

    private func fitDate(_ timestamp: UInt32) -> Date {
        Date(timeIntervalSince1970: TimeInterval(timestamp) + 631_065_600)
    }

    private mutating func readUInt8(dataEnd: Int) throws -> UInt8 {
        guard offset < dataEnd else {
            throw FitFileParserError.malformedData(offset: offset, reason: "Unexpected end of FIT data.")
        }
        defer { offset += 1 }
        return data[offset]
    }

    private mutating func readUInt16(dataEnd: Int, architecture: FitArchitecture) throws -> UInt16 {
        guard offset + 2 <= dataEnd else {
            throw FitFileParserError.malformedData(offset: offset, reason: "Unexpected end of FIT data while reading UInt16.")
        }
        defer { offset += 2 }
        return readUInt16(at: offset, architecture: architecture)
    }

    private func readUInt16(at index: Int, architecture: FitArchitecture) -> UInt16 {
        let bytes = data[index..<index + 2]
        switch architecture {
        case .littleEndian:
            return UInt16(bytes[bytes.startIndex]) | UInt16(bytes[bytes.startIndex + 1]) << 8
        case .bigEndian:
            return UInt16(bytes[bytes.startIndex]) << 8 | UInt16(bytes[bytes.startIndex + 1])
        }
    }

    private func readUInt32(at index: Int, architecture: FitArchitecture) -> UInt32 {
        let bytes = data[index..<index + 4]
        switch architecture {
        case .littleEndian:
            return UInt32(bytes[bytes.startIndex])
                | UInt32(bytes[bytes.startIndex + 1]) << 8
                | UInt32(bytes[bytes.startIndex + 2]) << 16
                | UInt32(bytes[bytes.startIndex + 3]) << 24
        case .bigEndian:
            return UInt32(bytes[bytes.startIndex]) << 24
                | UInt32(bytes[bytes.startIndex + 1]) << 16
                | UInt32(bytes[bytes.startIndex + 2]) << 8
                | UInt32(bytes[bytes.startIndex + 3])
        }
    }

    private func uint8(_ data: Data) -> UInt8? {
        guard data.count >= 1 else { return nil }
        return data[data.startIndex]
    }

    private func uint16(_ data: Data?, architecture: FitArchitecture) -> UInt16? {
        guard let data, data.count >= 2 else { return nil }
        let bytes = Array(data.prefix(2))
        switch architecture {
        case .littleEndian:
            return UInt16(bytes[0]) | UInt16(bytes[1]) << 8
        case .bigEndian:
            return UInt16(bytes[0]) << 8 | UInt16(bytes[1])
        }
    }

    private func uint32(_ data: Data?, architecture: FitArchitecture) -> UInt32? {
        guard let data, data.count >= 4 else { return nil }
        let bytes = Array(data.prefix(4))
        switch architecture {
        case .littleEndian:
            return UInt32(bytes[0])
                | UInt32(bytes[1]) << 8
                | UInt32(bytes[2]) << 16
                | UInt32(bytes[3]) << 24
        case .bigEndian:
            return UInt32(bytes[0]) << 24
                | UInt32(bytes[1]) << 16
                | UInt32(bytes[2]) << 8
                | UInt32(bytes[3])
        }
    }

    private func uint64(_ data: Data?, architecture: FitArchitecture) -> UInt64? {
        guard let data, data.count >= 8 else { return nil }
        let bytes = Array(data.prefix(8))
        switch architecture {
        case .littleEndian:
            return UInt64(bytes[0])
                | UInt64(bytes[1]) << 8
                | UInt64(bytes[2]) << 16
                | UInt64(bytes[3]) << 24
                | UInt64(bytes[4]) << 32
                | UInt64(bytes[5]) << 40
                | UInt64(bytes[6]) << 48
                | UInt64(bytes[7]) << 56
        case .bigEndian:
            return UInt64(bytes[0]) << 56
                | UInt64(bytes[1]) << 48
                | UInt64(bytes[2]) << 40
                | UInt64(bytes[3]) << 32
                | UInt64(bytes[4]) << 24
                | UInt64(bytes[5]) << 16
                | UInt64(bytes[6]) << 8
                | UInt64(bytes[7])
        }
    }

    private func int32(_ data: Data?, architecture: FitArchitecture) -> Int32? {
        uint32(data, architecture: architecture).map { Int32(bitPattern: $0) }
    }

    private func int64(_ data: Data?, architecture: FitArchitecture) -> Int64? {
        uint64(data, architecture: architecture).map { Int64(bitPattern: $0) }
    }

    private func validUInt8(_ value: UInt8) -> UInt8? {
        value == UInt8.max ? nil : value
    }

    private func validUInt16(_ value: UInt16) -> UInt16? {
        value == UInt16.max ? nil : value
    }

    private func validUInt32(_ value: UInt32) -> UInt32? {
        value == UInt32.max ? nil : value
    }

    private func validInt32(_ value: Int32) -> Int32? {
        value == Int32.max ? nil : value
    }

    private func int8(_ data: Data?) -> Int8? {
        guard let data, data.count >= 1 else { return nil }
        return Int8(bitPattern: data[data.startIndex])
    }

    private func int16(_ data: Data?, architecture: FitArchitecture) -> Int16? {
        uint16(data, architecture: architecture).map { Int16(bitPattern: $0) }
    }

    private func validInt8(_ value: Int8) -> Int8? {
        value == Int8.max ? nil : value
    }

    private func validInt16(_ value: Int16) -> Int16? {
        value == Int16.max ? nil : value
    }

    private func genericRecordFields(
        fields: [UInt8: Data],
        definitions: [FitFieldDefinition],
        developerFields: [FitDeveloperFieldDefinition: Data],
        architecture: FitArchitecture
    ) -> [String: Double] {
        var result: [String: Double] = [:]
        for definition in definitions {
            guard let data = fields[definition.number],
                  let value = genericNumericValue(data, baseType: definition.baseType, architecture: architecture) else {
                continue
            }
            result["record.field_\(definition.number)"] = value
        }
        for (definition, data) in developerFields {
            guard let value = unsignedIntegerValue(data, architecture: architecture) else {
                continue
            }
            result["record.developer_\(definition.developerDataIndex).field_\(definition.number)"] = value
        }
        return result
    }

    private func genericNumericValue(_ data: Data, baseType: UInt8, architecture: FitArchitecture) -> Double? {
        switch baseType & 0x1F {
        case 0x00, 0x02, 0x0A, 0x0D: // enum, uint8, uint8z, byte
            guard data.count == 1, let raw = uint8(data), raw != UInt8.max else { return nil }
            return Double(raw)
        case 0x01:
            guard data.count == 1, let raw = int8(data).flatMap(validInt8) else { return nil }
            return Double(raw)
        case 0x03:
            guard data.count == 2, let raw = int16(data, architecture: architecture).flatMap(validInt16) else { return nil }
            return Double(raw)
        case 0x04, 0x0B:
            guard data.count == 2, let raw = uint16(data, architecture: architecture).flatMap(validUInt16) else { return nil }
            return Double(raw)
        case 0x05:
            guard data.count == 4, let raw = int32(data, architecture: architecture).flatMap(validInt32) else { return nil }
            return Double(raw)
        case 0x06, 0x0C:
            guard data.count == 4, let raw = uint32(data, architecture: architecture).flatMap(validUInt32) else { return nil }
            return Double(raw)
        case 0x08:
            guard data.count == 4 else { return nil }
            let bits = uint32(data, architecture: architecture)
            guard let bits, bits != UInt32.max else { return nil }
            let value = Float32(bitPattern: bits)
            return value.isFinite ? Double(value) : nil
        case 0x09:
            guard data.count == 8, let bits = uint64(data, architecture: architecture), bits != UInt64.max else { return nil }
            let value = Double(bitPattern: bits)
            return value.isFinite ? value : nil
        case 0x0E:
            guard data.count == 8, let raw = int64(data, architecture: architecture), raw != Int64.max else { return nil }
            return Double(raw)
        case 0x0F:
            guard data.count == 8, let raw = uint64(data, architecture: architecture), raw != UInt64.max else { return nil }
            return Double(raw)
        default:
            return nil
        }
    }

    private func unsignedIntegerValue(_ data: Data, architecture: FitArchitecture) -> Double? {
        switch data.count {
        case 1:
            return data.first.map(Double.init)
        case 2:
            return uint16(data, architecture: architecture).map(Double.init)
        case 4:
            return uint32(data, architecture: architecture).map(Double.init)
        case 8:
            return uint64(data, architecture: architecture).map(Double.init)
        default:
            return nil
        }
    }

    private func parseGroundContactBalance(_ data: Data?) -> Double? {
        guard let raw = data.flatMap(uint8), raw != UInt8.max else { return nil }
        let pct = Double(raw & 0x7F)
        // bit 7 set → stored percentage is for right side; otherwise for left side
        return raw & 0x80 != 0 ? 100.0 - pct : pct
    }

    private func semicirclesToDegrees(_ value: Int32) -> Double {
        Double(value) * 180 / 2_147_483_648
    }
}

private struct FitDefinitionMessage {
    var architecture: FitArchitecture
    var globalMessageNumber: UInt16
    var fields: [FitFieldDefinition]
    var developerFields: [FitDeveloperFieldDefinition]
}

private struct FitFieldDefinition {
    var number: UInt8
    var size: Int
    var baseType: UInt8
}

private struct FitDeveloperFieldDefinition: Hashable {
    var number: UInt8
    var size: Int
    var developerDataIndex: UInt8
}

private struct CalorieEstimateSegment {
    var startElapsedTime: TimeInterval
    var endElapsedTime: TimeInterval
    var startCalories: Double
    var endCalories: Double
}

private enum FitArchitecture {
    case littleEndian
    case bigEndian
}
