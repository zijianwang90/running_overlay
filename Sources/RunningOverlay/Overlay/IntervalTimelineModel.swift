import Foundation

enum IntervalTimelineMode: String, CaseIterable, Identifiable, Codable {
    case centeredWindow
    case fullSchedule

    var id: String { rawValue }

    var label: String {
        switch self {
        case .centeredWindow: "Centered"
        case .fullSchedule: "Full"
        }
    }
}

enum IntervalTimelineMarkerPosition: String, CaseIterable, Identifiable, Codable {
    case liveProgress
    case segmentCenter

    var id: String { rawValue }

    var label: String {
        switch self {
        case .liveProgress: "Progress"
        case .segmentCenter: "Center"
        }
    }
}

enum IntervalTimelineCurrentLabelMetricMode: String, CaseIterable, Identifiable, Codable {
    case hidden
    case elapsed
    case remaining

    var id: String { rawValue }

    var label: String {
        switch self {
        case .hidden: "Off"
        case .elapsed: "Live"
        case .remaining: "Remain"
        }
    }
}

enum IntervalTimelineNeighborLabelMode: String, CaseIterable, Identifiable, Codable {
    case hidden
    case distance
    case time

    var id: String { rawValue }

    var label: String {
        switch self {
        case .hidden: "Off"
        case .distance: "Distance"
        case .time: "Time"
        }
    }
}

enum IntervalTimelineFullSegmentLayoutMode: String, CaseIterable, Identifiable, Codable {
    case equal
    case duration

    var id: String { rawValue }

    var label: String {
        switch self {
        case .equal: "Equal"
        case .duration: "Duration"
        }
    }
}

struct IntervalTimelineStyle: Equatable, Codable {
    var width: Double
    var height: Double
    var mode: IntervalTimelineMode
    var visibleNeighbors: Int
    var fullSegmentLayoutMode: IntervalTimelineFullSegmentLayoutMode
    var showsRestSegments: Bool
    var showsWarmupSegments: Bool
    var showsCooldownSegments: Bool
    var segmentHeight: Double
    var currentSegmentHeightScale: Double
    var currentSegmentWidthFraction: Double
    var fullEqualCurrentSegmentWidthFraction: Double
    var minSegmentWidth: Double
    var segmentGap: Double
    var segmentCornerRadius: Double
    var edgeFadeEnabled: Bool
    var currentProgressEnabled: Bool
    var markerEnabled: Bool
    var markerLabelEnabled: Bool
    var markerLabel: String
    var markerPosition: IntervalTimelineMarkerPosition
    var markerColor: OverlayColor
    var markerFontSize: Double
    var markerFontWeight: OverlayFontWeight
    var markerFontName: String
    var currentWorkDistanceLabelMode: IntervalTimelineCurrentLabelMetricMode
    var currentWorkTimeLabelMode: IntervalTimelineCurrentLabelMetricMode
    var currentRestKindLabelEnabled: Bool
    var currentRestDistanceLabelMode: IntervalTimelineCurrentLabelMetricMode
    var currentRestTimeLabelMode: IntervalTimelineCurrentLabelMetricMode
    var neighborLabelMode: IntervalTimelineNeighborLabelMode
    var repCounterEnabled: Bool
    var overflowHintEnabled: Bool
    var warmupColor: OverlayColor
    var activeColor: OverlayColor
    var restColor: OverlayColor
    var cooldownColor: OverlayColor
    var unknownColor: OverlayColor
    var completedOpacity: Double
    var futureOpacity: Double

    static let `default` = IntervalTimelineStyle(
        width: 780,
        height: 64,
        mode: .centeredWindow,
        visibleNeighbors: 3,
        fullSegmentLayoutMode: .equal,
        showsRestSegments: true,
        showsWarmupSegments: true,
        showsCooldownSegments: true,
        segmentHeight: 30,
        currentSegmentHeightScale: 1.35,
        currentSegmentWidthFraction: 0.28,
        fullEqualCurrentSegmentWidthFraction: 0,
        minSegmentWidth: 54,
        segmentGap: 4,
        segmentCornerRadius: 6,
        edgeFadeEnabled: true,
        currentProgressEnabled: true,
        markerEnabled: true,
        markerLabelEnabled: true,
        markerLabel: "NOW",
        markerPosition: .liveProgress,
        markerColor: .white,
        markerFontSize: 11,
        markerFontWeight: .bold,
        markerFontName: "",
        currentWorkDistanceLabelMode: .elapsed,
        currentWorkTimeLabelMode: .remaining,
        currentRestKindLabelEnabled: true,
        currentRestDistanceLabelMode: .hidden,
        currentRestTimeLabelMode: .remaining,
        neighborLabelMode: .distance,
        repCounterEnabled: true,
        overflowHintEnabled: true,
        warmupColor: IntervalKindColorPalette.default.warmup,
        activeColor: IntervalKindColorPalette.default.active,
        restColor: IntervalKindColorPalette.default.rest,
        cooldownColor: IntervalKindColorPalette.default.cooldown,
        unknownColor: OverlayColor(red: 0.38, green: 0.44, blue: 0.52, alpha: 1),
        completedOpacity: 0.58,
        futureOpacity: 0.82
    )
}

extension IntervalTimelineStyle {
    private enum LegacyCodingKeys: String, CodingKey {
        case currentDistanceLabelMode
        case currentTimeLabelMode
        case overflowPillsEnabled
    }

    init(from decoder: Decoder) throws {
        let base = Self.default
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let legacy = try decoder.container(keyedBy: LegacyCodingKeys.self)
        width = try c.decodeIfPresent(Double.self, forKey: .width) ?? base.width
        height = try c.decodeIfPresent(Double.self, forKey: .height) ?? base.height
        mode = try c.decodeIfPresent(IntervalTimelineMode.self, forKey: .mode) ?? base.mode
        visibleNeighbors = try c.decodeIfPresent(Int.self, forKey: .visibleNeighbors) ?? base.visibleNeighbors
        fullSegmentLayoutMode = try c.decodeIfPresent(IntervalTimelineFullSegmentLayoutMode.self, forKey: .fullSegmentLayoutMode) ?? base.fullSegmentLayoutMode
        showsRestSegments = try c.decodeIfPresent(Bool.self, forKey: .showsRestSegments) ?? base.showsRestSegments
        showsWarmupSegments = try c.decodeIfPresent(Bool.self, forKey: .showsWarmupSegments) ?? base.showsWarmupSegments
        showsCooldownSegments = try c.decodeIfPresent(Bool.self, forKey: .showsCooldownSegments) ?? base.showsCooldownSegments
        segmentHeight = try c.decodeIfPresent(Double.self, forKey: .segmentHeight) ?? base.segmentHeight
        currentSegmentHeightScale = try c.decodeIfPresent(Double.self, forKey: .currentSegmentHeightScale) ?? base.currentSegmentHeightScale
        currentSegmentWidthFraction = try c.decodeIfPresent(Double.self, forKey: .currentSegmentWidthFraction) ?? base.currentSegmentWidthFraction
        fullEqualCurrentSegmentWidthFraction = try c.decodeIfPresent(Double.self, forKey: .fullEqualCurrentSegmentWidthFraction) ?? base.fullEqualCurrentSegmentWidthFraction
        minSegmentWidth = try c.decodeIfPresent(Double.self, forKey: .minSegmentWidth) ?? base.minSegmentWidth
        segmentGap = try c.decodeIfPresent(Double.self, forKey: .segmentGap) ?? base.segmentGap
        segmentCornerRadius = try c.decodeIfPresent(Double.self, forKey: .segmentCornerRadius) ?? base.segmentCornerRadius
        edgeFadeEnabled = try c.decodeIfPresent(Bool.self, forKey: .edgeFadeEnabled) ?? base.edgeFadeEnabled
        currentProgressEnabled = try c.decodeIfPresent(Bool.self, forKey: .currentProgressEnabled) ?? base.currentProgressEnabled
        markerEnabled = try c.decodeIfPresent(Bool.self, forKey: .markerEnabled) ?? base.markerEnabled
        markerLabelEnabled = try c.decodeIfPresent(Bool.self, forKey: .markerLabelEnabled) ?? base.markerLabelEnabled
        markerLabel = try c.decodeIfPresent(String.self, forKey: .markerLabel) ?? base.markerLabel
        markerPosition = try c.decodeIfPresent(IntervalTimelineMarkerPosition.self, forKey: .markerPosition) ?? base.markerPosition
        markerColor = try c.decodeIfPresent(OverlayColor.self, forKey: .markerColor) ?? base.markerColor
        markerFontSize = try c.decodeIfPresent(Double.self, forKey: .markerFontSize) ?? base.markerFontSize
        markerFontWeight = try c.decodeIfPresent(OverlayFontWeight.self, forKey: .markerFontWeight) ?? base.markerFontWeight
        markerFontName = try c.decodeIfPresent(String.self, forKey: .markerFontName) ?? base.markerFontName
        let legacyCurrentDistance = try legacy.decodeIfPresent(IntervalTimelineCurrentLabelMetricMode.self, forKey: .currentDistanceLabelMode)
        let legacyCurrentTime = try legacy.decodeIfPresent(IntervalTimelineCurrentLabelMetricMode.self, forKey: .currentTimeLabelMode)
        currentWorkDistanceLabelMode = try c.decodeIfPresent(IntervalTimelineCurrentLabelMetricMode.self, forKey: .currentWorkDistanceLabelMode)
            ?? legacyCurrentDistance
            ?? base.currentWorkDistanceLabelMode
        currentWorkTimeLabelMode = try c.decodeIfPresent(IntervalTimelineCurrentLabelMetricMode.self, forKey: .currentWorkTimeLabelMode)
            ?? legacyCurrentTime
            ?? base.currentWorkTimeLabelMode
        currentRestKindLabelEnabled = try c.decodeIfPresent(Bool.self, forKey: .currentRestKindLabelEnabled) ?? base.currentRestKindLabelEnabled
        currentRestDistanceLabelMode = try c.decodeIfPresent(IntervalTimelineCurrentLabelMetricMode.self, forKey: .currentRestDistanceLabelMode) ?? base.currentRestDistanceLabelMode
        currentRestTimeLabelMode = try c.decodeIfPresent(IntervalTimelineCurrentLabelMetricMode.self, forKey: .currentRestTimeLabelMode)
            ?? legacyCurrentTime
            ?? base.currentRestTimeLabelMode
        neighborLabelMode = try c.decodeIfPresent(IntervalTimelineNeighborLabelMode.self, forKey: .neighborLabelMode) ?? base.neighborLabelMode
        repCounterEnabled = try c.decodeIfPresent(Bool.self, forKey: .repCounterEnabled) ?? base.repCounterEnabled
        overflowHintEnabled = try c.decodeIfPresent(Bool.self, forKey: .overflowHintEnabled)
            ?? legacy.decodeIfPresent(Bool.self, forKey: .overflowPillsEnabled)
            ?? base.overflowHintEnabled
        warmupColor = try c.decodeIfPresent(OverlayColor.self, forKey: .warmupColor) ?? base.warmupColor
        activeColor = try c.decodeIfPresent(OverlayColor.self, forKey: .activeColor) ?? base.activeColor
        restColor = try c.decodeIfPresent(OverlayColor.self, forKey: .restColor) ?? base.restColor
        cooldownColor = try c.decodeIfPresent(OverlayColor.self, forKey: .cooldownColor) ?? base.cooldownColor
        unknownColor = try c.decodeIfPresent(OverlayColor.self, forKey: .unknownColor) ?? base.unknownColor
        completedOpacity = try c.decodeIfPresent(Double.self, forKey: .completedOpacity) ?? base.completedOpacity
        futureOpacity = try c.decodeIfPresent(Double.self, forKey: .futureOpacity) ?? base.futureOpacity
    }
}

struct IntervalTimelineRenderLayout: Equatable {
    var style: IntervalTimelineStyle
    var rect: CGRect
    var contentRect: CGRect
    var segments: [IntervalTimelineSegmentLayout]
    var leftOverflowCount: Int
    var rightOverflowCount: Int
    var currentProgress: Double
    var markerX: Double
    var markerTopY: Double
    var markerTriangleWidth: Double
    var markerTriangleHeight: Double
    var markerStackSpacing: Double
    var markerFontSize: Double
    var markerLabelWidth: Double
    var markerLabelHeight: Double
    var markerLabel: String
    var repText: String?
    var labelFontSize: Double
    var durationFontSize: Double
    var cornerRadius: Double
    var borderWidth: Double
    var segmentCornerRadius: Double
    var currentSegmentBorderWidth: Double
    var overflowEllipsisInset: Double
}

struct IntervalTimelineSegmentLayout: Identifiable, Equatable {
    var id: UUID
    var lapIndex: Int
    var rect: CGRect
    var labelLines: [String]
    var kind: LapKind
    var color: OverlayColor
    var opacity: Double
    var isCurrent: Bool
    var isCompleted: Bool
}
