import Foundation

struct OverlayLayout: Equatable {
    var elements: [OverlayElement]

    static let empty = OverlayLayout(elements: [])
}

struct OverlayElement: Identifiable, Equatable {
    let id = UUID()
    var type: OverlayElementType
    var position: CGPoint
    var scale: Double
    var opacity: Double = 1
    var isVisible: Bool = true
    var isLocked: Bool = false
    var style: OverlayStyle
    /// Present when `type == .component`. Native element types leave it nil.
    var component: OverlayComponentInstance? = nil
}

enum OverlayPasteCategory: String, Equatable {
    case distanceTimeline
    case elevationChart
    case intervalHUDBar
    case intervalTimeline
    case zoneEdgeBar
    case routeMap
    case weather
    case component
}

enum OverlayElementType: String, CaseIterable, Identifiable, Codable {
    case distanceTimeline
    case elevationChart
    case intervalHUDBar
    case intervalTimeline
    case zoneEdgeBar
    case routeMap
    case weatherWidget
    /// A declarative overlay component instance. The definition and parameter
    /// values live on `OverlayElement.component`; see
    /// `docs/overlay-components/spec-v0.1.md`. Numeric readings are the
    /// bundled `studio.numeric` component (ADR 0014).
    case component

    /// `component` is a container kind rather than a catalog metric, so it is
    /// excluded from this list and the per-type test sweeps. The native cases
    /// remain as rendering seeds for component host modules; projects and
    /// templates no longer create them (ADR 0015).
    static var allCases: [OverlayElementType] {
        [
            .distanceTimeline, .elevationChart,
            .intervalHUDBar, .intervalTimeline,
            .zoneEdgeBar, .routeMap,
            .weatherWidget
        ]
    }

    /// Raw values of native element types removed without migration
    /// (ADR 0014 for numeric overlays, ADR 0015 for ported visual overlays).
    /// Saved elements of these types are dropped on load.
    static let removedRawValues: Set<String> = [
        "heartRate", "heartRateZone", "pace", "avgPace", "lapPace", "calories",
        "elapsedTime", "realTime", "date", "distance", "elevation", "cadence",
        "power", "verticalOscillation", "groundContactTime", "strideLength",
        "verticalRatio", "groundContactBalance", "temperature", "grade",
        "customNumeric", "runningGauge", "intervalCountdown", "intervalWorkSummary",
        "decorSolidColor", "decorIcon", "decorText",
        "distanceTimeline", "elevationChart", "intervalHUDBar", "intervalTimeline",
        "zoneEdgeBar", "routeMap", "weatherWidget"
    ]

    var id: String { rawValue }

    var label: String {
        switch self {
        case .distanceTimeline: "Distance Timeline"
        case .elevationChart: "Elevation Chart"
        case .intervalHUDBar: "Interval HUD Bar"
        case .intervalTimeline: "Interval Timeline"
        case .zoneEdgeBar: "Zone Edge Bar"
        case .routeMap: "Route Map"
        case .weatherWidget: "Weather Widget"
        case .component: "Component"
        }
    }

    var pasteCategory: OverlayPasteCategory {
        switch self {
        case .distanceTimeline:
            return .distanceTimeline
        case .elevationChart:
            return .elevationChart
        case .intervalHUDBar:
            return .intervalHUDBar
        case .intervalTimeline:
            return .intervalTimeline
        case .zoneEdgeBar:
            return .zoneEdgeBar
        case .routeMap:
            return .routeMap
        case .weatherWidget:
            return .weather
        case .component:
            return .component
        }
    }
}

enum OverlayUnitOption: String, CaseIterable, Identifiable, Codable {
    case bpm
    case paceMetric
    case paceImperial
    case paceRowing
    case distanceKilometers
    case distanceMiles
    case distanceMeters
    case elevationMeters
    case elevationFeet
    case watts
    case spm
    case kcal
    case durationHMS
    case durationMS
    case durationSeconds
    case clock24Hour
    case clock12Hour
    case dateYMDHyphen
    case dateYMDSlash
    case dateMDYSlash
    case dateMDHyphen
    case dateMDSlash
    case dateMonthDay
    case oscillationMillimeters
    case oscillationCentimeters
    case contactTimeMilliseconds
    case strideLengthMeters
    case verticalRatioPercent
    case balancePercent
    case temperatureCelsius
    case temperatureFahrenheit
    case gradePercent
    case speedKilometersPerHour
    case speedMilesPerHour
    case speedKnots
    case speedMetersPerSecond
    case verticalSpeedMetersPerMinute
    case verticalSpeedFeetPerMinute
    case verticalSpeedMetersPerHour
    case courseDegrees
    case courseCardinal

    var id: String { rawValue }

    var label: String {
        switch self {
        case .bpm: "bpm"
        case .paceMetric: "Metric (min/km)"
        case .paceImperial: "Imperial (min/mi)"
        case .paceRowing: "Rowing (min/500m)"
        case .distanceKilometers: "Metric (km)"
        case .distanceMiles: "Imperial (mi)"
        case .distanceMeters: "Meters (m)"
        case .elevationMeters: "Metric (m)"
        case .elevationFeet: "Imperial (ft)"
        case .watts: "watts"
        case .spm: "spm"
        case .kcal: "kcal"
        case .durationHMS: "hh:mm:ss"
        case .durationMS: "mm:ss"
        case .durationSeconds: "seconds"
        case .clock24Hour: "24-hour"
        case .clock12Hour: "12-hour"
        case .dateYMDHyphen: "YYYY-MM-DD"
        case .dateYMDSlash: "YYYY/MM/DD"
        case .dateMDYSlash: "MM/DD/YYYY"
        case .dateMDHyphen: "MM-DD"
        case .dateMDSlash: "MM/DD"
        case .dateMonthDay: "Month D"
        case .oscillationMillimeters: "Millimeters (mm)"
        case .oscillationCentimeters: "Centimeters (cm)"
        case .contactTimeMilliseconds: "Milliseconds (ms)"
        case .strideLengthMeters: "Meters (m)"
        case .verticalRatioPercent: "Percent (%)"
        case .balancePercent: "L/R %"
        case .temperatureCelsius: "Celsius (°C)"
        case .temperatureFahrenheit: "Fahrenheit (°F)"
        case .gradePercent: "Percent (%)"
        case .speedKilometersPerHour: "Metric (km/h)"
        case .speedMilesPerHour: "Imperial (mph)"
        case .speedKnots: "Knots (kn)"
        case .speedMetersPerSecond: "Meters per second (m/s)"
        case .verticalSpeedMetersPerMinute: "Meters per minute (m/min)"
        case .verticalSpeedFeetPerMinute: "Feet per minute (ft/min)"
        case .verticalSpeedMetersPerHour: "Meters per hour (m/h)"
        case .courseDegrees: "Degrees (°)"
        case .courseCardinal: "Compass (N, NE…)"
        }
    }

}

enum OverlayTextAlignment: String, CaseIterable, Identifiable, Codable {
    case leading
    case center
    case trailing

    var id: String { rawValue }

    var label: String {
        switch self {
        case .leading: "Left"
        case .center: "Center"
        case .trailing: "Right"
        }
    }

    var systemImage: String {
        switch self {
        case .leading: "text.alignleft"
        case .center: "text.aligncenter"
        case .trailing: "text.alignright"
        }
    }
}

struct OverlayStyle: Equatable, Codable {
    var routeMapShape: OverlayRouteMapShape = .square
    var routeMapEdgeFade: OverlayRouteMapEdgeFade = .solid
    var routeMapFadeAmount: Double = 0.22
    var routeMapColorMode: OverlayRouteMapColorMode = .solid
    var routeMapGradientStart: OverlayColor = .green
    var routeMapGradientMiddle: OverlayColor = .yellow
    var routeMapGradientEnd: OverlayColor = .red
    var routeMapStartMarkerStyle: OverlayRouteMapMarkerStyle = .dot
    var routeMapEndMarkerStyle: OverlayRouteMapMarkerStyle = .dot
    var routeMapRunnerMarkerStyle: OverlayRouteMapMarkerStyle = .dot
    var routeMapStartMarkerColor: OverlayColor = .green
    var routeMapEndMarkerColor: OverlayColor = .routeMapEndCheckerboard
    var routeMapRunnerDotColor: OverlayColor = .white
    var routeMapBackgroundStyle: OverlayRouteMapBackgroundStyle = .dark
    /// Alpha applied to the map snapshot only (route line and markers
    /// stay opaque). 0.0 hides the map background, 1.0 draws it at
    /// full opacity.
    var routeMapMapOpacity: Double = 0.72
    /// Zoom multiplier for the MapKit snapshot region. `1` uses the original
    /// route-fit region; larger values zoom in and show less surrounding
    /// detail.
    var routeMapZoom: Double = 1
    /// Whether MapKit draws points of interest (shops, stations, and other
    /// labeled places) on the snapshot. Street names are unaffected.
    var routeMapShowsPointsOfInterest: Bool = true
    /// Container width in design units (before `element.scale` and project
    /// DPR multipliers are applied). Used by both shapes; for `.circle` the
    /// renderer takes the smaller of width / height as the diameter.
    var routeMapWidth: Double = 320
    /// Container height in design units (before `element.scale` and project
    /// DPR multipliers are applied).
    var routeMapHeight: Double = 240
    /// Corner radius for `.square` containers in design units. `0` = sharp
    /// corners. Circle containers ignore this value.
    var routeMapCornerRadius: Double = 12
    var fontName: String = FontLibraryManager.currentDefaultFamily
    var fontSize: Double = 28
    var fontWeight: OverlayFontWeight = .semibold
    var foregroundColor: OverlayColor = .white
    var labelColor: OverlayColor = .white
    var unitColor: OverlayColor = .white
    var backgroundOpacity: Double = 0.22
    var shadowOpacity: Double = 0.35
    var shadowRadius: Double = 4

    var useFITTemperature: Bool = true
    var manualTemperatureCelsius: Double? = nil
    var showLabel: Bool = false
    var labelFontName: String = FontLibraryManager.currentDefaultFamily
    var labelFontSize: Double = 16
    var labelFontWeight: OverlayFontWeight = .medium
    var iconSize: Double = 22
    var accentColor: OverlayColor = .blue
    /// Divider styling shared by the overlays that draw one; follows the
    /// project-wide divider quad convention.
    var dividerEnabled: Bool = true
    var dividerColor: OverlayColor = .white
    var dividerThickness: Double = 2
    var dividerOpacity: Double = 0.85
    var backgroundEnabled: Bool = true
    var backgroundColor: OverlayColor = .black
    var backgroundRadius: Double = 6
    var backgroundPaddingX: Double = 10
    var backgroundPaddingY: Double = 6
    var backgroundFadeOutEnabled: Bool = false
    var backgroundFadeOutAmount: Double = 0.22
    var borderEnabled: Bool = false
    var borderColor: OverlayColor = .white
    var borderOpacity: Double = 0.22
    var borderWidth: Double = 1
    var shadowEnabled: Bool = true
    var shadowColor: OverlayColor = .black
    var shadowOffsetX: Double = 0
    var shadowOffsetY: Double = 2
    var shadowThickness: Double = 1
    var glowEnabled: Bool = false
    var glowColor: OverlayColor = .white
    var glowIntensity: Double = 0

    /// Distance Timeline configuration. Used only by `.distanceTimeline`.
    /// See `docs/overlay-modules/distance-timeline-overlay.md`.
    var distanceTimeline: DistanceTimelineStyle = .default

    /// Elevation Chart configuration. Used only by `.elevationChart`.
    /// See `docs/design/overlays/elevation-chart/elevation-chart-overlay-ui.md`.
    var elevationChart: ElevationChartStyle = .default

    /// Retained for project serialization. Only standalone components render stats bars.
    var routeMapStatsBar: OverlayRouteMapStatsBarConfig = .default

    /// Weather Widget configuration. Used only by `.weatherWidget`.
    var weatherWidget: WeatherWidgetStyle = .simpleCard

    /// Interval HUD Bar configuration. Used only by `.intervalHUDBar`.
    var intervalHUDBar: IntervalHUDBarStyle = .default

    /// Interval Timeline configuration. Used only by `.intervalTimeline`.
    var intervalTimeline: IntervalTimelineStyle = .default

    /// Zone Edge Bar configuration. Used only by `.zoneEdgeBar`.
    var zoneEdgeBar: ZoneEdgeBarStyle = .default

    static let `default` = OverlayStyle()
}

extension OverlayStyle {
    private enum LegacyCodingKeys: String, CodingKey {
        case routeMapMarkerStyle
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let legacy = try decoder.container(keyedBy: LegacyCodingKeys.self)
        let defaults = Self.default
        routeMapShape = try container.decodeIfPresent(OverlayRouteMapShape.self, forKey: .routeMapShape) ?? defaults.routeMapShape
        routeMapEdgeFade = try container.decodeIfPresent(OverlayRouteMapEdgeFade.self, forKey: .routeMapEdgeFade) ?? defaults.routeMapEdgeFade
        routeMapFadeAmount = min(max(try container.decodeIfPresent(Double.self, forKey: .routeMapFadeAmount) ?? defaults.routeMapFadeAmount, 0), 0.45)
        routeMapColorMode = try container.decodeIfPresent(OverlayRouteMapColorMode.self, forKey: .routeMapColorMode) ?? defaults.routeMapColorMode
        routeMapGradientStart = try container.decodeIfPresent(OverlayColor.self, forKey: .routeMapGradientStart) ?? defaults.routeMapGradientStart
        routeMapGradientMiddle = try container.decodeIfPresent(OverlayColor.self, forKey: .routeMapGradientMiddle) ?? defaults.routeMapGradientMiddle
        routeMapGradientEnd = try container.decodeIfPresent(OverlayColor.self, forKey: .routeMapGradientEnd) ?? defaults.routeMapGradientEnd
        let legacyMarkerStyle = try legacy.decodeIfPresent(OverlayRouteMapMarkerStyle.self, forKey: .routeMapMarkerStyle) ?? defaults.routeMapStartMarkerStyle
        routeMapStartMarkerStyle = try container.decodeIfPresent(OverlayRouteMapMarkerStyle.self, forKey: .routeMapStartMarkerStyle) ?? legacyMarkerStyle
        routeMapEndMarkerStyle = try container.decodeIfPresent(OverlayRouteMapMarkerStyle.self, forKey: .routeMapEndMarkerStyle) ?? legacyMarkerStyle
        routeMapRunnerMarkerStyle = try container.decodeIfPresent(OverlayRouteMapMarkerStyle.self, forKey: .routeMapRunnerMarkerStyle) ?? defaults.routeMapRunnerMarkerStyle
        routeMapStartMarkerColor = try container.decodeIfPresent(OverlayColor.self, forKey: .routeMapStartMarkerColor) ?? defaults.routeMapStartMarkerColor
        routeMapEndMarkerColor = try container.decodeIfPresent(OverlayColor.self, forKey: .routeMapEndMarkerColor) ?? defaults.routeMapEndMarkerColor
        routeMapBackgroundStyle = try container.decodeIfPresent(OverlayRouteMapBackgroundStyle.self, forKey: .routeMapBackgroundStyle) ?? defaults.routeMapBackgroundStyle
        routeMapMapOpacity = min(max(try container.decodeIfPresent(Double.self, forKey: .routeMapMapOpacity) ?? defaults.routeMapMapOpacity, 0), 1)
        routeMapZoom = min(max(try container.decodeIfPresent(Double.self, forKey: .routeMapZoom) ?? defaults.routeMapZoom, 0.5), 3)
        routeMapShowsPointsOfInterest = try container.decodeIfPresent(Bool.self, forKey: .routeMapShowsPointsOfInterest) ?? defaults.routeMapShowsPointsOfInterest
        routeMapWidth = min(max(try container.decodeIfPresent(Double.self, forKey: .routeMapWidth) ?? defaults.routeMapWidth, 80), 1200)
        routeMapHeight = min(max(try container.decodeIfPresent(Double.self, forKey: .routeMapHeight) ?? defaults.routeMapHeight, 80), 1200)
        routeMapCornerRadius = min(max(try container.decodeIfPresent(Double.self, forKey: .routeMapCornerRadius) ?? defaults.routeMapCornerRadius, 0), 120)
        fontName = try container.decodeIfPresent(String.self, forKey: .fontName) ?? defaults.fontName
        fontSize = try container.decodeIfPresent(Double.self, forKey: .fontSize) ?? defaults.fontSize
        fontWeight = try container.decodeIfPresent(OverlayFontWeight.self, forKey: .fontWeight) ?? defaults.fontWeight
        foregroundColor = try container.decodeIfPresent(OverlayColor.self, forKey: .foregroundColor) ?? defaults.foregroundColor
        routeMapRunnerDotColor = try container.decodeIfPresent(OverlayColor.self, forKey: .routeMapRunnerDotColor) ?? foregroundColor
        labelColor = try container.decodeIfPresent(OverlayColor.self, forKey: .labelColor) ?? foregroundColor
        unitColor = try container.decodeIfPresent(OverlayColor.self, forKey: .unitColor) ?? foregroundColor
        backgroundOpacity = try container.decodeIfPresent(Double.self, forKey: .backgroundOpacity) ?? defaults.backgroundOpacity
        shadowOpacity = try container.decodeIfPresent(Double.self, forKey: .shadowOpacity) ?? defaults.shadowOpacity
        shadowRadius = try container.decodeIfPresent(Double.self, forKey: .shadowRadius) ?? defaults.shadowRadius
        useFITTemperature = try container.decodeIfPresent(Bool.self, forKey: .useFITTemperature) ?? defaults.useFITTemperature
        manualTemperatureCelsius = try container.decodeIfPresent(Double.self, forKey: .manualTemperatureCelsius)
        showLabel = try container.decodeIfPresent(Bool.self, forKey: .showLabel) ?? defaults.showLabel
        labelFontName = try container.decodeIfPresent(String.self, forKey: .labelFontName) ?? defaults.labelFontName
        labelFontSize = try container.decodeIfPresent(Double.self, forKey: .labelFontSize) ?? defaults.labelFontSize
        labelFontWeight = try container.decodeIfPresent(OverlayFontWeight.self, forKey: .labelFontWeight) ?? defaults.labelFontWeight
        iconSize = min(max(try container.decodeIfPresent(Double.self, forKey: .iconSize) ?? defaults.iconSize, 8), 96)
        accentColor = try container.decodeIfPresent(OverlayColor.self, forKey: .accentColor) ?? defaults.accentColor
        dividerEnabled = try container.decodeIfPresent(Bool.self, forKey: .dividerEnabled) ?? defaults.dividerEnabled
        dividerColor = try container.decodeIfPresent(OverlayColor.self, forKey: .dividerColor) ?? defaults.dividerColor
        dividerThickness = min(max(try container.decodeIfPresent(Double.self, forKey: .dividerThickness) ?? defaults.dividerThickness, 0), 16)
        dividerOpacity = min(max(try container.decodeIfPresent(Double.self, forKey: .dividerOpacity) ?? defaults.dividerOpacity, 0), 1)
        backgroundEnabled = try container.decodeIfPresent(Bool.self, forKey: .backgroundEnabled) ?? defaults.backgroundEnabled
        backgroundColor = try container.decodeIfPresent(OverlayColor.self, forKey: .backgroundColor) ?? defaults.backgroundColor
        backgroundRadius = try container.decodeIfPresent(Double.self, forKey: .backgroundRadius) ?? defaults.backgroundRadius
        backgroundPaddingX = try container.decodeIfPresent(Double.self, forKey: .backgroundPaddingX) ?? defaults.backgroundPaddingX
        backgroundPaddingY = try container.decodeIfPresent(Double.self, forKey: .backgroundPaddingY) ?? defaults.backgroundPaddingY
        backgroundFadeOutEnabled = try container.decodeIfPresent(Bool.self, forKey: .backgroundFadeOutEnabled) ?? defaults.backgroundFadeOutEnabled
        backgroundFadeOutAmount = min(max(try container.decodeIfPresent(Double.self, forKey: .backgroundFadeOutAmount) ?? defaults.backgroundFadeOutAmount, 0), 1)
        borderEnabled = try container.decodeIfPresent(Bool.self, forKey: .borderEnabled) ?? defaults.borderEnabled
        borderColor = try container.decodeIfPresent(OverlayColor.self, forKey: .borderColor) ?? defaults.borderColor
        borderOpacity = min(max(try container.decodeIfPresent(Double.self, forKey: .borderOpacity) ?? defaults.borderOpacity, 0), 1)
        borderWidth = min(max(try container.decodeIfPresent(Double.self, forKey: .borderWidth) ?? defaults.borderWidth, 0.5), 12)
        shadowEnabled = try container.decodeIfPresent(Bool.self, forKey: .shadowEnabled) ?? defaults.shadowEnabled
        shadowColor = try container.decodeIfPresent(OverlayColor.self, forKey: .shadowColor) ?? defaults.shadowColor
        shadowOffsetX = try container.decodeIfPresent(Double.self, forKey: .shadowOffsetX) ?? defaults.shadowOffsetX
        shadowOffsetY = try container.decodeIfPresent(Double.self, forKey: .shadowOffsetY) ?? defaults.shadowOffsetY
        shadowThickness = min(max(try container.decodeIfPresent(Double.self, forKey: .shadowThickness) ?? defaults.shadowThickness, 1), 4)
        glowEnabled = try container.decodeIfPresent(Bool.self, forKey: .glowEnabled) ?? defaults.glowEnabled
        glowColor = try container.decodeIfPresent(OverlayColor.self, forKey: .glowColor) ?? defaults.glowColor
        glowIntensity = min(max(try container.decodeIfPresent(Double.self, forKey: .glowIntensity) ?? defaults.glowIntensity, 0), 1)
        distanceTimeline = try container.decodeIfPresent(DistanceTimelineStyle.self, forKey: .distanceTimeline) ?? .default
        elevationChart = try container.decodeIfPresent(ElevationChartStyle.self, forKey: .elevationChart) ?? .default
        routeMapStatsBar = try container.decodeIfPresent(OverlayRouteMapStatsBarConfig.self, forKey: .routeMapStatsBar) ?? .default
        weatherWidget = try container.decodeIfPresent(WeatherWidgetStyle.self, forKey: .weatherWidget) ?? .simpleCard
        intervalHUDBar = try container.decodeIfPresent(IntervalHUDBarStyle.self, forKey: .intervalHUDBar) ?? .default
        intervalTimeline = try container.decodeIfPresent(IntervalTimelineStyle.self, forKey: .intervalTimeline) ?? .default
        zoneEdgeBar = try container.decodeIfPresent(ZoneEdgeBarStyle.self, forKey: .zoneEdgeBar) ?? .default
    }
}

enum DistanceTimelinePreset: String, CaseIterable, Identifiable, Codable {
    case minimal
    case dense
    case sport
    case splits
    case glass
    case neon
    case lowerThird
    case route

    var id: String { rawValue }

    var label: String {
        switch self {
        case .minimal: "Minimal"
        case .dense: "Dense"
        case .sport: "Sport"
        case .splits: "Splits"
        case .glass: "Glass"
        case .neon: "Neon"
        case .lowerThird: "Lower Third"
        case .route: "Route"
        }
    }

    var supportsMediaSlot: Bool {
        self == .sport || self == .lowerThird
    }
}

// MARK: - Elevation Chart

enum ElevationChartPreset: String, CaseIterable, Identifiable, Codable {
    case gradientArea
    case dualArea
    case techGlow
    case minimalWhite
    case bigNumbers

    var id: String { rawValue }

    var label: String {
        switch self {
        case .gradientArea: "Premium Gradient"
        case .dualArea: "Dark Terrain"
        case .techGlow: "Tech Glow"
        case .minimalWhite: "Minimal White"
        case .bigNumbers: "Big Elevation"
        }
    }
}

enum ElevationChartRenderStyle: String, CaseIterable, Identifiable, Codable {
    case area
    case lineOnly

    var id: String { rawValue }

    var label: String {
        switch self {
        case .area: "Area"
        case .lineOnly: "Line"
        }
    }
}

enum ElevationChartProgressMode: String, CaseIterable, Identifiable, Codable {
    case fullProfile
    case progressToCurrent

    var id: String { rawValue }

    var label: String {
        switch self {
        case .fullProfile: "Full"
        case .progressToCurrent: "Progress"
        }
    }
}

enum ElevationChartBigMetric: String, CaseIterable, Identifiable, Codable {
    case currentElevation
    case elevationGain
    case maxElevation
    case minElevation

    var id: String { rawValue }

    var label: String {
        switch self {
        case .currentElevation: "Current"
        case .elevationGain: "Gain"
        case .maxElevation: "Max"
        case .minElevation: "Min"
        }
    }
}

struct ElevationChartStyle: Equatable, Codable {
    static let widthRange: ClosedRange<Double> = 220...1200
    static let heightRange: ClosedRange<Double> = 72...320

    var preset: ElevationChartPreset
    var width: Double
    var height: Double
    var chartStyle: ElevationChartRenderStyle
    var smoothingEnabled: Bool
    var smoothingAmount: Double
    var progressMode: ElevationChartProgressMode
    var chartPaddingX: Double
    var chartPaddingY: Double
    var lineColor: OverlayColor
    var lineWidth: Double
    var lineOpacity: Double
    var fillEnabled: Bool
    var fillStartColor: OverlayColor
    var fillEndColor: OverlayColor
    var fillOpacity: Double
    var dualAreaEnabled: Bool
    var upperFillColor: OverlayColor
    var lowerFillColor: OverlayColor
    var currentMarkerEnabled: Bool
    var markerColor: OverlayColor
    var markerSizeMultiplier: Double
    var markerPlayheadLineEnabled: Bool
    var markerLabelEnabled: Bool
    var gridEnabled: Bool
    var axisLineEnabled: Bool
    var axisLabelsEnabled: Bool
    var bigNumbersEnabled: Bool
    var bigNumberMetric: ElevationChartBigMetric
    var bigNumberFontSize: Double
    var bigNumberFontName: String
    var bigNumberFontWeight: OverlayFontWeight
    var backgroundEnabled: Bool
    var backgroundColor: OverlayColor
    var backgroundOpacity: Double
    var cornerRadius: Double
    var borderEnabled: Bool
    var borderOpacity: Double
    var shadowEnabled: Bool
    var shadowOpacity: Double
    var shadowRadius: Double
    var glowEnabled: Bool
    var glowOpacity: Double
    /// Retained for project serialization. Only standalone components render stats bars.
    var statsBar: DistanceTimelineStatsBarConfig

    static let `default` = ElevationChartStyle.preset(.gradientArea)

    static func preset(_ preset: ElevationChartPreset) -> ElevationChartStyle {
        var style = ElevationChartStyle(
            preset: preset,
            width: 420,
            height: preset == .bigNumbers ? 190 : 178,
            chartStyle: .area,
            smoothingEnabled: true,
            smoothingAmount: 0.85,
            progressMode: .fullProfile,
            chartPaddingX: 18,
            chartPaddingY: 16,
            lineColor: .white,
            lineWidth: preset == .bigNumbers ? 2.2 : 2.5,
            lineOpacity: 0.96,
            fillEnabled: true,
            fillStartColor: .green,
            fillEndColor: .blue,
            fillOpacity: preset == .bigNumbers ? 0.34 : 0.40,
            dualAreaEnabled: false,
            upperFillColor: .orange,
            lowerFillColor: .cyan,
            currentMarkerEnabled: true,
            markerColor: .blue,
            markerSizeMultiplier: 1,
            markerPlayheadLineEnabled: true,
            markerLabelEnabled: true,
            gridEnabled: false,
            axisLineEnabled: true,
            axisLabelsEnabled: true,
            bigNumbersEnabled: preset == .bigNumbers,
            bigNumberMetric: .currentElevation,
            bigNumberFontSize: preset == .bigNumbers ? 58 : 42,
            bigNumberFontName: FontLibraryManager.currentDefaultFamily,
            bigNumberFontWeight: .semibold,
            backgroundEnabled: true,
            backgroundColor: .black,
            backgroundOpacity: 0.42,
            cornerRadius: 18,
            borderEnabled: true,
            borderOpacity: 0.10,
            shadowEnabled: true,
            shadowOpacity: 0.28,
            shadowRadius: 18,
            glowEnabled: false,
            glowOpacity: 0.25,
            statsBar: ElevationChartStyle.defaultStatsBar
        )
        switch preset {
        case .gradientArea:
            break
        case .dualArea:
            style.dualAreaEnabled = true
            style.fillStartColor = OverlayColor.orange
            style.fillEndColor = OverlayColor(red: 0.18, green: 0.26, blue: 0.34, alpha: 1)
            style.upperFillColor = OverlayColor.green
            style.lowerFillColor = OverlayColor.orange
            style.markerColor = OverlayColor.orange
            style.backgroundOpacity = 0.50
            style.shadowOpacity = 0.30
        case .techGlow:
            style.lineColor = OverlayColor.cyan
            style.fillStartColor = OverlayColor.cyan
            style.fillEndColor = OverlayColor.blue
            style.markerColor = OverlayColor.cyan
            style.gridEnabled = true
            style.glowEnabled = true
            style.glowOpacity = 0.45
            style.backgroundOpacity = 0.46
            style.borderOpacity = 0.12
            style.shadowOpacity = 0.32
            style.shadowRadius = 20
            style.statsBar.backgroundOpacity = 0.50
        case .minimalWhite:
            style.chartStyle = .lineOnly
            style.fillEnabled = false
            style.markerColor = .white
            style.markerLabelEnabled = false
            style.markerPlayheadLineEnabled = false
            style.axisLineEnabled = false
            style.axisLabelsEnabled = false
            style.gridEnabled = false
            style.statsBar.visible = false
            style.backgroundOpacity = 0.28
            style.borderEnabled = false
            style.shadowOpacity = 0.22
            style.shadowRadius = 14
        case .bigNumbers:
            style.statsBar.visible = true
            style.statsBar.height = 46
            style.statsBar.backgroundOpacity = 0.38
            style.statsBar.valueFontSize = 18
            style.statsBar.labelFontSize = 9
            style.statsBar.slots = [
                DistanceTimelineStatsBarSlot(metric: .distance, visible: true, customLabel: ""),
                DistanceTimelineStatsBarSlot(metric: .elapsedTime, visible: true, customLabel: ""),
                DistanceTimelineStatsBarSlot(metric: .elevation, visible: false, customLabel: "ELEV"),
                DistanceTimelineStatsBarSlot(metric: .grade, visible: false, customLabel: ""),
            ]
            style.markerLabelEnabled = false
            style.axisLineEnabled = false
            style.axisLabelsEnabled = false
            style.backgroundOpacity = 0.44
            style.shadowOpacity = 0.30
            style.chartPaddingX = 18
            style.chartPaddingY = 14
        }
        return style
    }

    private static let defaultStatsBar = DistanceTimelineStatsBarConfig(
        visible: true,
        placement: .bottomAttached,
        inside: false,
        layoutMode: .equalColumns,
        width: 0,
        height: 56,
        offsetX: 0,
        offsetY: 0,
        itemSpacing: 0,
        backgroundOpacity: 0.48,
        dividerOpacity: 0.12,
        cornerRadius: 10,
        valueFontSize: 22,
        labelFontSize: 10,
        slots: [
            DistanceTimelineStatsBarSlot(metric: .distance, visible: true, customLabel: ""),
            DistanceTimelineStatsBarSlot(metric: .elevation, visible: true, customLabel: "ELEV"),
            DistanceTimelineStatsBarSlot(metric: .elapsedTime, visible: true, customLabel: ""),
            DistanceTimelineStatsBarSlot(metric: .grade, visible: false, customLabel: ""),
        ]
    )
}

extension ElevationChartStyle {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedPreset = try container.decodeIfPresent(ElevationChartPreset.self, forKey: .preset) ?? .gradientArea
        let defaults = ElevationChartStyle.preset(decodedPreset)

        preset = decodedPreset
        width = min(
            max(try container.decodeIfPresent(Double.self, forKey: .width) ?? defaults.width, Self.widthRange.lowerBound),
            Self.widthRange.upperBound
        )
        height = min(
            max(try container.decodeIfPresent(Double.self, forKey: .height) ?? defaults.height, Self.heightRange.lowerBound),
            Self.heightRange.upperBound
        )
        chartStyle = try container.decodeIfPresent(ElevationChartRenderStyle.self, forKey: .chartStyle) ?? defaults.chartStyle
        smoothingEnabled = try container.decodeIfPresent(Bool.self, forKey: .smoothingEnabled) ?? defaults.smoothingEnabled
        smoothingAmount = min(max(try container.decodeIfPresent(Double.self, forKey: .smoothingAmount) ?? defaults.smoothingAmount, 0), 1)
        progressMode = try container.decodeIfPresent(ElevationChartProgressMode.self, forKey: .progressMode) ?? defaults.progressMode
        chartPaddingX = try container.decodeIfPresent(Double.self, forKey: .chartPaddingX) ?? defaults.chartPaddingX
        chartPaddingY = try container.decodeIfPresent(Double.self, forKey: .chartPaddingY) ?? defaults.chartPaddingY
        lineColor = try container.decodeIfPresent(OverlayColor.self, forKey: .lineColor) ?? defaults.lineColor
        lineWidth = try container.decodeIfPresent(Double.self, forKey: .lineWidth) ?? defaults.lineWidth
        lineOpacity = try container.decodeIfPresent(Double.self, forKey: .lineOpacity) ?? defaults.lineOpacity
        fillEnabled = try container.decodeIfPresent(Bool.self, forKey: .fillEnabled) ?? defaults.fillEnabled
        fillStartColor = try container.decodeIfPresent(OverlayColor.self, forKey: .fillStartColor) ?? defaults.fillStartColor
        fillEndColor = try container.decodeIfPresent(OverlayColor.self, forKey: .fillEndColor) ?? defaults.fillEndColor
        fillOpacity = try container.decodeIfPresent(Double.self, forKey: .fillOpacity) ?? defaults.fillOpacity
        dualAreaEnabled = try container.decodeIfPresent(Bool.self, forKey: .dualAreaEnabled) ?? defaults.dualAreaEnabled
        upperFillColor = try container.decodeIfPresent(OverlayColor.self, forKey: .upperFillColor) ?? defaults.upperFillColor
        lowerFillColor = try container.decodeIfPresent(OverlayColor.self, forKey: .lowerFillColor) ?? defaults.lowerFillColor
        currentMarkerEnabled = try container.decodeIfPresent(Bool.self, forKey: .currentMarkerEnabled) ?? defaults.currentMarkerEnabled
        markerColor = try container.decodeIfPresent(OverlayColor.self, forKey: .markerColor) ?? defaults.markerColor
        markerSizeMultiplier = min(max(try container.decodeIfPresent(Double.self, forKey: .markerSizeMultiplier) ?? defaults.markerSizeMultiplier, 0.25), 4)
        markerPlayheadLineEnabled = try container.decodeIfPresent(Bool.self, forKey: .markerPlayheadLineEnabled) ?? defaults.markerPlayheadLineEnabled
        markerLabelEnabled = try container.decodeIfPresent(Bool.self, forKey: .markerLabelEnabled) ?? defaults.markerLabelEnabled
        gridEnabled = try container.decodeIfPresent(Bool.self, forKey: .gridEnabled) ?? defaults.gridEnabled
        axisLineEnabled = try container.decodeIfPresent(Bool.self, forKey: .axisLineEnabled) ?? defaults.axisLineEnabled
        axisLabelsEnabled = try container.decodeIfPresent(Bool.self, forKey: .axisLabelsEnabled) ?? defaults.axisLabelsEnabled
        bigNumbersEnabled = try container.decodeIfPresent(Bool.self, forKey: .bigNumbersEnabled) ?? defaults.bigNumbersEnabled
        bigNumberMetric = try container.decodeIfPresent(ElevationChartBigMetric.self, forKey: .bigNumberMetric) ?? defaults.bigNumberMetric
        bigNumberFontSize = try container.decodeIfPresent(Double.self, forKey: .bigNumberFontSize) ?? defaults.bigNumberFontSize
        bigNumberFontName = try container.decodeIfPresent(String.self, forKey: .bigNumberFontName) ?? defaults.bigNumberFontName
        bigNumberFontWeight = try container.decodeIfPresent(OverlayFontWeight.self, forKey: .bigNumberFontWeight) ?? defaults.bigNumberFontWeight
        backgroundEnabled = try container.decodeIfPresent(Bool.self, forKey: .backgroundEnabled) ?? defaults.backgroundEnabled
        backgroundColor = try container.decodeIfPresent(OverlayColor.self, forKey: .backgroundColor) ?? defaults.backgroundColor
        backgroundOpacity = try container.decodeIfPresent(Double.self, forKey: .backgroundOpacity) ?? defaults.backgroundOpacity
        cornerRadius = try container.decodeIfPresent(Double.self, forKey: .cornerRadius) ?? defaults.cornerRadius
        borderEnabled = try container.decodeIfPresent(Bool.self, forKey: .borderEnabled) ?? defaults.borderEnabled
        borderOpacity = try container.decodeIfPresent(Double.self, forKey: .borderOpacity) ?? defaults.borderOpacity
        shadowEnabled = try container.decodeIfPresent(Bool.self, forKey: .shadowEnabled) ?? defaults.shadowEnabled
        shadowOpacity = try container.decodeIfPresent(Double.self, forKey: .shadowOpacity) ?? defaults.shadowOpacity
        shadowRadius = try container.decodeIfPresent(Double.self, forKey: .shadowRadius) ?? defaults.shadowRadius
        glowEnabled = try container.decodeIfPresent(Bool.self, forKey: .glowEnabled) ?? defaults.glowEnabled
        glowOpacity = try container.decodeIfPresent(Double.self, forKey: .glowOpacity) ?? defaults.glowOpacity
        statsBar = try container.decodeIfPresent(DistanceTimelineStatsBarConfig.self, forKey: .statsBar) ?? defaults.statsBar
    }
}

enum DistanceTimelineMediaSlotMode: String, CaseIterable, Identifiable, Codable {
    case none
    case systemIcon
    case staticSVG
    case animatedSVG
    case image

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: "None"
        case .systemIcon: "System Icon"
        case .staticSVG: "Static SVG"
        case .animatedSVG: "Animated SVG"
        case .image: "Image"
        }
    }
}

enum OverlayIconTintMode: String, CaseIterable, Identifiable, Codable {
    case original
    case accent
    case text

    var id: String { rawValue }

    var label: String {
        switch self {
        case .original: "Original"
        case .accent: "Accent"
        case .text: "Text"
        }
    }
}

struct OverlayIconSlot: Equatable, Codable {
    var mode: DistanceTimelineMediaSlotMode
    var systemImage: String
    var assetName: String
    var svgSource: String
    var tintMode: OverlayIconTintMode
    var animationDuration: Double
    var animationSpeed: Double
    var loop: Bool

    static let `default` = OverlayIconSlot(
        mode: .systemIcon,
        systemImage: "figure.run",
        assetName: "",
        svgSource: "",
        tintMode: .accent,
        animationDuration: 1.2,
        animationSpeed: 1,
        loop: true
    )

    var hasEmbeddedSVG: Bool {
        !svgSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

enum DistanceTimelineFadeEdge: String, CaseIterable, Identifiable, Codable {
    case left
    case right
    case both
    case vertical
    case all

    var id: String { rawValue }

    var label: String {
        switch self {
        case .left: "Left"
        case .right: "Right"
        case .both: "Both"
        case .vertical: "Vertical"
        case .all: "All"
        }
    }
}

enum DistanceTimelineUnitSystem: String, CaseIterable, Identifiable, Codable {
    case metric
    case imperial

    var id: String { rawValue }

    var label: String {
        switch self {
        case .metric: "Metric"
        case .imperial: "Imperial"
        }
    }
}

enum DistanceTimelineAxisLabelMode: String, CaseIterable, Identifiable, Codable {
    case startFinish
    case distance

    var id: String { rawValue }

    var label: String {
        switch self {
        case .startFinish: "Start / Finish"
        case .distance: "Distance"
        }
    }
}

/// Vertical placement of distance timeline axis text relative to the progress track (+Y is downward).
enum DistanceTimelineAxisLabelTrackPlacement: String, CaseIterable, Identifiable, Codable, Sendable {
    case below
    case above

    var id: String { rawValue }

    var label: String {
        switch self {
        case .below: "Below"
        case .above: "Above"
        }
    }
}

enum DistanceTimelineMarkerStyle: String, CaseIterable, Identifiable, Codable {
    case dot
    case pill
    case triangle

    var id: String { rawValue }

    var label: String {
        switch self {
        case .dot: "Dot"
        case .pill: "Pill"
        case .triangle: "Triangle"
        }
    }
}

struct DistanceTimelineCustomValue: Equatable, Codable {
    var visible: Bool
    var metric: RouteMapStatsMetric
    var label: String
    var value: String

    static let empty = DistanceTimelineCustomValue(visible: false, metric: .distance, label: "", value: "")

    init(visible: Bool, metric: RouteMapStatsMetric, label: String = "", value: String = "") {
        self.visible = visible
        self.metric = metric
        self.label = label
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        visible = try c.decodeIfPresent(Bool.self, forKey: .visible) ?? false
        metric = try c.decodeIfPresent(RouteMapStatsMetric.self, forKey: .metric) ?? .distance
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
        value = try c.decodeIfPresent(String.self, forKey: .value) ?? ""
    }
}

struct DistanceTimelineStatsBarSlot: Equatable, Codable {
    var metric: RouteMapStatsMetric
    var visible: Bool
    var customLabel: String
}

struct DistanceTimelineStatsBarConfig: Equatable, Codable {
    var visible: Bool = false
    var placement: RouteMapStatsBarPlacement = .bottomAttached
    var inside: Bool = false
    var layoutMode: RouteMapStatsBarLayoutMode = .equalColumns
    var width: Double = 0
    var height: Double = 42
    var offsetX: Double = 0
    var offsetY: Double = 0
    var itemSpacing: Double = 0
    var backgroundOpacity: Double = 0.72
    var dividerOpacity: Double = 0.12
    var cornerRadius: Double = 8
    var valueFontName: String = FontLibraryManager.currentDefaultFamily
    var valueFontSize: Double = 30
    var valueFontWeight: OverlayFontWeight = .semibold
    var valueColor: OverlayColor = .white
    var labelFontName: String = FontLibraryManager.currentDefaultFamily
    var labelFontSize: Double = 10
    var labelFontWeight: OverlayFontWeight = .medium
    var labelColor: OverlayColor = OverlayColor(red: 1, green: 1, blue: 1, alpha: 0.58)
    var slots: [DistanceTimelineStatsBarSlot] = [
        DistanceTimelineStatsBarSlot(metric: .distance, visible: true, customLabel: ""),
        DistanceTimelineStatsBarSlot(metric: .pace, visible: true, customLabel: ""),
        DistanceTimelineStatsBarSlot(metric: .elapsedTime, visible: false, customLabel: ""),
        DistanceTimelineStatsBarSlot(metric: .heartRate, visible: false, customLabel: ""),
    ]

    static let `default` = DistanceTimelineStatsBarConfig()
}

extension DistanceTimelineStatsBarConfig {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let base = Self.default
        visible = try c.decodeIfPresent(Bool.self, forKey: .visible) ?? base.visible
        let decodedPlacement = try c.decodeIfPresent(RouteMapStatsBarPlacement.self, forKey: .placement) ?? base.placement
        placement = decodedPlacement.attachedDistanceTimelinePlacement
        inside = try c.decodeIfPresent(Bool.self, forKey: .inside) ?? decodedPlacement.isInside
        layoutMode = try c.decodeIfPresent(RouteMapStatsBarLayoutMode.self, forKey: .layoutMode) ?? base.layoutMode
        width = try c.decodeIfPresent(Double.self, forKey: .width) ?? base.width
        height = try c.decodeIfPresent(Double.self, forKey: .height) ?? base.height
        offsetX = try c.decodeIfPresent(Double.self, forKey: .offsetX) ?? base.offsetX
        offsetY = try c.decodeIfPresent(Double.self, forKey: .offsetY) ?? base.offsetY
        itemSpacing = try c.decodeIfPresent(Double.self, forKey: .itemSpacing) ?? base.itemSpacing
        backgroundOpacity = try c.decodeIfPresent(Double.self, forKey: .backgroundOpacity) ?? base.backgroundOpacity
        dividerOpacity = try c.decodeIfPresent(Double.self, forKey: .dividerOpacity) ?? base.dividerOpacity
        cornerRadius = try c.decodeIfPresent(Double.self, forKey: .cornerRadius) ?? base.cornerRadius
        valueFontName = try c.decodeIfPresent(String.self, forKey: .valueFontName) ?? base.valueFontName
        valueFontSize = try c.decodeIfPresent(Double.self, forKey: .valueFontSize) ?? base.valueFontSize
        valueFontWeight = try c.decodeIfPresent(OverlayFontWeight.self, forKey: .valueFontWeight) ?? base.valueFontWeight
        valueColor = try c.decodeIfPresent(OverlayColor.self, forKey: .valueColor) ?? base.valueColor
        labelFontName = try c.decodeIfPresent(String.self, forKey: .labelFontName) ?? base.labelFontName
        labelFontSize = try c.decodeIfPresent(Double.self, forKey: .labelFontSize) ?? base.labelFontSize
        labelFontWeight = try c.decodeIfPresent(OverlayFontWeight.self, forKey: .labelFontWeight) ?? base.labelFontWeight
        labelColor = try c.decodeIfPresent(OverlayColor.self, forKey: .labelColor) ?? base.labelColor
        slots = try c.decodeIfPresent([DistanceTimelineStatsBarSlot].self, forKey: .slots) ?? base.slots
    }
}

struct DistanceTimelineStyle: Equatable, Codable {
    var preset: DistanceTimelinePreset = .minimal
    var width: Double = 280
    var height: Double = 68
    var showValue: Bool = true
    var showTotalDistance: Bool = true
    var valueUnitSystem: DistanceTimelineUnitSystem = .metric
    var customValuesEnabled: Bool = false
    var customValues: [DistanceTimelineCustomValue] = Array(repeating: .empty, count: 4)
    var customValueFontSize: Double = 12
    var customValuesGroupSpacing: Double = 12
    var customValueSpacing: Double = 10
    var customValueColor: OverlayColor = .white
    var customValueOpacity: Double = 0.70
    var valueProgressSpacing: Double = 8
    var showLabel: Bool = false
    var label: String = "Distance"
    var labelFontName: String = FontLibraryManager.currentDefaultFamily
    var labelFontSize: Double = 12
    var labelFontWeight: OverlayFontWeight = .medium
    var labelColor: OverlayColor = .white
    var labelValueSpacing: Double = 2
    /// Start / finish axis text (START/FINISH or distance endpoints).
    var showAxisLabels: Bool = false
    var axisLabelMode: DistanceTimelineAxisLabelMode = .startFinish
    var axisLabelOffset: Double = 14
    var axisLabelFontName: String = FontLibraryManager.currentDefaultFamily
    var axisLabelFontSize: Double = 11
    var axisLabelFontWeight: OverlayFontWeight = .medium
    var axisLabelColor: OverlayColor = .white
    /// Intermediate distance tick labels along the track.
    var showDistancePoints: Bool = false
    var distancePointCount: Int = 3
    /// Vertical gap from the track edge for start/finish axis labels (same key as legacy `distancePointOffset` in JSON).
    var distancePointOffset: Double = 34
    var midpointAxisLabelOffset: Double = 34
    var axisEndpointLabelPlacement: DistanceTimelineAxisLabelTrackPlacement = .below
    var axisMidpointLabelPlacement: DistanceTimelineAxisLabelTrackPlacement = .below
    var markerDistanceLabelEnabled: Bool = false
    var markerDistanceLabelPlacement: DistanceTimelineAxisLabelTrackPlacement = .above
    var markerDistanceLabelOffset: Double = 12
    var currentMarkerSizeMultiplier: Double = 1
    /// Retained for project serialization. Only standalone components render stats bars.
    var statsBar: DistanceTimelineStatsBarConfig = .default
    var backgroundEnabled: Bool = true
    var backgroundColor: OverlayColor = .black
    var backgroundOpacity: Double = 0.70
    var borderEnabled: Bool = false
    var borderColor: OverlayColor = .white
    var borderOpacity: Double = 0.18
    var borderWidth: Double = 1
    var cornerRadius: Double = 9
    var paddingX: Double = 14
    var paddingY: Double = 10
    var trackHeight: Double = 6
    var trackOpacity: Double = 0.24
    var fillColor: OverlayColor = .green
    var tickMarksEnabled: Bool = false
    var tickDensity: Int = 16
    var currentMarkerEnabled: Bool = false
    var currentMarkerStyle: DistanceTimelineMarkerStyle = .dot
    var currentMarkerColor: OverlayColor = .green
    var glowEnabled: Bool = false
    var fadeEnabled: Bool = false
    var fadeEdge: DistanceTimelineFadeEdge = .right
    var fadeAmount: Double = 0.22
    var mediaSlotEnabled: Bool = false
    var mediaSlotMode: DistanceTimelineMediaSlotMode = .none
    var mediaSystemImage: String = "figure.run"
    var mediaSlotSize: Double = 30
    var mediaSlot: OverlayIconSlot = .default
    var elevationProfileVisible: Bool = false

    static let `default` = preset(.minimal)

    private static let legacyProgressBar: DistanceTimelineStatsBarConfig = {
        var bar = DistanceTimelineStatsBarConfig.default
        bar.visible = true
        bar.placement = .rightAttached
        bar.layoutMode = .compact
        bar.height = 58
        bar.slots = [
            DistanceTimelineStatsBarSlot(metric: .progress, visible: true, customLabel: ""),
            DistanceTimelineStatsBarSlot(metric: .pace, visible: false, customLabel: ""),
            DistanceTimelineStatsBarSlot(metric: .elapsedTime, visible: false, customLabel: ""),
            DistanceTimelineStatsBarSlot(metric: .heartRate, visible: false, customLabel: ""),
        ]
        return bar
    }()

    static func preset(_ presetValue: DistanceTimelinePreset) -> DistanceTimelineStyle {
        switch presetValue {
        case .minimal:
            return DistanceTimelineStyle()
        case .dense:
            var style = preset(.minimal)
            style.preset = presetValue
            style.width = 320
            style.height = 92
            style.showLabel = true
            style.showAxisLabels = true
            style.axisLabelMode = .startFinish
            style.showDistancePoints = true
            style.distancePointCount = 3
            style.backgroundOpacity = 0.82
            style.borderEnabled = true
            style.borderOpacity = 0.18
            style.cornerRadius = 6
            style.trackHeight = 8
            style.tickMarksEnabled = true
            style.tickDensity = 16
            style.currentMarkerEnabled = true
            return style
        case .sport:
            var style = preset(.minimal)
            style.preset = presetValue
            style.width = 340
            style.height = 86
            style.showLabel = true
            style.statsBar = legacyProgressBar
            style.backgroundOpacity = 0.76
            style.cornerRadius = 14
            style.paddingX = 16
            style.trackHeight = 8
            style.currentMarkerEnabled = true
            style.mediaSlotEnabled = true
            style.mediaSlotMode = .systemIcon
            style.mediaSlotSize = 34
            style.mediaSlot = .default
            return style
        case .splits:
            var style = preset(.minimal)
            style.preset = presetValue
            style.width = 360
            style.height = 78
            style.showAxisLabels = true
            style.axisLabelMode = .distance
            style.showDistancePoints = true
            style.distancePointCount = 4
            style.backgroundOpacity = 0.65
            style.borderEnabled = true
            style.borderOpacity = 0.20
            style.tickMarksEnabled = true
            style.tickDensity = 10
            style.currentMarkerEnabled = true
            return style
        case .glass:
            var style = preset(.minimal)
            style.preset = presetValue
            style.width = 320
            style.height = 76
            style.showLabel = true
            style.backgroundEnabled = false
            style.backgroundOpacity = 0
            style.borderEnabled = true
            style.borderOpacity = 0.34
            style.cornerRadius = 16
            style.fadeEnabled = true
            style.fadeEdge = .both
            style.fadeAmount = 0.24
            return style
        case .neon:
            var style = preset(.minimal)
            style.preset = presetValue
            style.width = 330
            style.height = 72
            style.statsBar = legacyProgressBar
            style.backgroundOpacity = 0.60
            style.fillColor = .cyan
            style.trackOpacity = 0.18
            style.trackHeight = 5
            style.currentMarkerEnabled = true
            style.glowEnabled = true
            return style
        case .lowerThird:
            var style = preset(.minimal)
            style.preset = presetValue
            style.width = 460
            style.height = 82
            style.showLabel = true
            style.statsBar = legacyProgressBar
            style.statsBar.height = 72
            style.backgroundOpacity = 0.62
            style.cornerRadius = 7
            style.paddingX = 18
            style.mediaSlotEnabled = true
            style.mediaSlotMode = .systemIcon
            style.mediaSlotSize = 36
            style.mediaSlot = .default
            style.fadeEnabled = true
            style.fadeEdge = .right
            style.fadeAmount = 0.28
            return style
        case .route:
            var style = preset(.minimal)
            style.preset = presetValue
            style.width = 370
            style.height = 102
            style.showLabel = true
            style.showAxisLabels = true
            style.showDistancePoints = false
            style.axisLabelMode = .startFinish
            style.backgroundOpacity = 0.58
            style.borderEnabled = true
            style.borderOpacity = 0.16
            style.trackHeight = 5
            style.currentMarkerEnabled = true
            style.elevationProfileVisible = true
            style.fadeEnabled = true
            style.fadeEdge = .both
            style.fadeAmount = 0.24
            return style
        }
    }
}

extension DistanceTimelineStyle {
    private enum LegacyCodingKeys: String, CodingKey {
        case showPercent
        case showStartFinishLabels
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let legacy = try decoder.container(keyedBy: LegacyCodingKeys.self)
        let presetValue = try c.decodeIfPresent(DistanceTimelinePreset.self, forKey: .preset) ?? .minimal
        let base = DistanceTimelineStyle.preset(presetValue)

        preset = presetValue
        width = try c.decodeIfPresent(Double.self, forKey: .width) ?? base.width
        height = try c.decodeIfPresent(Double.self, forKey: .height) ?? base.height
        showValue = try c.decodeIfPresent(Bool.self, forKey: .showValue) ?? true
        showTotalDistance = try c.decodeIfPresent(Bool.self, forKey: .showTotalDistance) ?? true
        valueUnitSystem = try c.decodeIfPresent(DistanceTimelineUnitSystem.self, forKey: .valueUnitSystem) ?? .metric
        customValuesEnabled = try c.decodeIfPresent(Bool.self, forKey: .customValuesEnabled) ?? false
        let decodedCustomValues = try c.decodeIfPresent([DistanceTimelineCustomValue].self, forKey: .customValues) ?? base.customValues
        customValues = Array(decodedCustomValues.prefix(4)) + Array(repeating: .empty, count: max(0, 4 - decodedCustomValues.count))
        customValueFontSize = try c.decodeIfPresent(Double.self, forKey: .customValueFontSize) ?? base.customValueFontSize
        customValuesGroupSpacing = try c.decodeIfPresent(Double.self, forKey: .customValuesGroupSpacing) ?? base.customValuesGroupSpacing
        customValueSpacing = try c.decodeIfPresent(Double.self, forKey: .customValueSpacing) ?? base.customValueSpacing
        customValueColor = try c.decodeIfPresent(OverlayColor.self, forKey: .customValueColor) ?? base.customValueColor
        customValueOpacity = try c.decodeIfPresent(Double.self, forKey: .customValueOpacity) ?? base.customValueOpacity
        valueProgressSpacing = try c.decodeIfPresent(Double.self, forKey: .valueProgressSpacing) ?? base.valueProgressSpacing
        showLabel = try c.decodeIfPresent(Bool.self, forKey: .showLabel) ?? base.showLabel
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? base.label
        labelFontName = try c.decodeIfPresent(String.self, forKey: .labelFontName) ?? base.labelFontName
        labelFontSize = try c.decodeIfPresent(Double.self, forKey: .labelFontSize) ?? base.labelFontSize
        labelFontWeight = try c.decodeIfPresent(OverlayFontWeight.self, forKey: .labelFontWeight) ?? base.labelFontWeight
        labelColor = try c.decodeIfPresent(OverlayColor.self, forKey: .labelColor) ?? base.labelColor
        labelValueSpacing = try c.decodeIfPresent(Double.self, forKey: .labelValueSpacing) ?? base.labelValueSpacing
        showAxisLabels = try c.decodeIfPresent(Bool.self, forKey: .showAxisLabels)
            ?? legacy.decodeIfPresent(Bool.self, forKey: .showStartFinishLabels)
            ?? base.showAxisLabels
        showDistancePoints = try c.decodeIfPresent(Bool.self, forKey: .showDistancePoints) ?? base.showDistancePoints

        axisLabelMode = try c.decodeIfPresent(DistanceTimelineAxisLabelMode.self, forKey: .axisLabelMode) ?? base.axisLabelMode
        axisLabelOffset = try c.decodeIfPresent(Double.self, forKey: .axisLabelOffset) ?? base.axisLabelOffset
        axisLabelFontName = try c.decodeIfPresent(String.self, forKey: .axisLabelFontName) ?? base.axisLabelFontName
        axisLabelFontSize = try c.decodeIfPresent(Double.self, forKey: .axisLabelFontSize) ?? base.axisLabelFontSize
        axisLabelFontWeight = try c.decodeIfPresent(OverlayFontWeight.self, forKey: .axisLabelFontWeight) ?? base.axisLabelFontWeight
        axisLabelColor = try c.decodeIfPresent(OverlayColor.self, forKey: .axisLabelColor) ?? base.axisLabelColor

        distancePointCount = min(max(try c.decodeIfPresent(Int.self, forKey: .distancePointCount) ?? base.distancePointCount, 0), 12)
        let legacySharedGap = try c.decodeIfPresent(Double.self, forKey: .distancePointOffset) ?? base.distancePointOffset
        distancePointOffset = legacySharedGap
        midpointAxisLabelOffset = try c.decodeIfPresent(Double.self, forKey: .midpointAxisLabelOffset) ?? legacySharedGap
        axisEndpointLabelPlacement = try c.decodeIfPresent(DistanceTimelineAxisLabelTrackPlacement.self, forKey: .axisEndpointLabelPlacement) ?? base.axisEndpointLabelPlacement
        axisMidpointLabelPlacement = try c.decodeIfPresent(DistanceTimelineAxisLabelTrackPlacement.self, forKey: .axisMidpointLabelPlacement) ?? base.axisMidpointLabelPlacement
        markerDistanceLabelEnabled = try c.decodeIfPresent(Bool.self, forKey: .markerDistanceLabelEnabled) ?? base.markerDistanceLabelEnabled
        markerDistanceLabelPlacement = try c.decodeIfPresent(DistanceTimelineAxisLabelTrackPlacement.self, forKey: .markerDistanceLabelPlacement) ?? base.markerDistanceLabelPlacement
        markerDistanceLabelOffset = try c.decodeIfPresent(Double.self, forKey: .markerDistanceLabelOffset) ?? base.markerDistanceLabelOffset
        let decodedMarkerScale = try c.decodeIfPresent(Double.self, forKey: .currentMarkerSizeMultiplier) ?? base.currentMarkerSizeMultiplier
        currentMarkerSizeMultiplier = min(max(decodedMarkerScale, 0.25), 4)
        statsBar = try c.decodeIfPresent(DistanceTimelineStatsBarConfig.self, forKey: .statsBar) ?? base.statsBar
        backgroundEnabled = try c.decodeIfPresent(Bool.self, forKey: .backgroundEnabled) ?? base.backgroundEnabled
        backgroundColor = try c.decodeIfPresent(OverlayColor.self, forKey: .backgroundColor) ?? base.backgroundColor
        backgroundOpacity = try c.decodeIfPresent(Double.self, forKey: .backgroundOpacity) ?? base.backgroundOpacity
        borderEnabled = try c.decodeIfPresent(Bool.self, forKey: .borderEnabled) ?? base.borderEnabled
        borderColor = try c.decodeIfPresent(OverlayColor.self, forKey: .borderColor) ?? base.borderColor
        borderOpacity = try c.decodeIfPresent(Double.self, forKey: .borderOpacity) ?? base.borderOpacity
        borderWidth = try c.decodeIfPresent(Double.self, forKey: .borderWidth) ?? base.borderWidth
        cornerRadius = try c.decodeIfPresent(Double.self, forKey: .cornerRadius) ?? base.cornerRadius
        paddingX = try c.decodeIfPresent(Double.self, forKey: .paddingX) ?? base.paddingX
        paddingY = try c.decodeIfPresent(Double.self, forKey: .paddingY) ?? base.paddingY
        trackHeight = try c.decodeIfPresent(Double.self, forKey: .trackHeight) ?? base.trackHeight
        trackOpacity = try c.decodeIfPresent(Double.self, forKey: .trackOpacity) ?? base.trackOpacity
        fillColor = try c.decodeIfPresent(OverlayColor.self, forKey: .fillColor) ?? base.fillColor
        tickMarksEnabled = try c.decodeIfPresent(Bool.self, forKey: .tickMarksEnabled) ?? base.tickMarksEnabled
        tickDensity = min(max(try c.decodeIfPresent(Int.self, forKey: .tickDensity) ?? base.tickDensity, 2), 40)
        currentMarkerEnabled = try c.decodeIfPresent(Bool.self, forKey: .currentMarkerEnabled) ?? base.currentMarkerEnabled
        currentMarkerStyle = try c.decodeIfPresent(DistanceTimelineMarkerStyle.self, forKey: .currentMarkerStyle) ?? base.currentMarkerStyle
        currentMarkerColor = try c.decodeIfPresent(OverlayColor.self, forKey: .currentMarkerColor) ?? base.currentMarkerColor
        glowEnabled = try c.decodeIfPresent(Bool.self, forKey: .glowEnabled) ?? base.glowEnabled
        fadeEnabled = try c.decodeIfPresent(Bool.self, forKey: .fadeEnabled) ?? base.fadeEnabled
        fadeEdge = try c.decodeIfPresent(DistanceTimelineFadeEdge.self, forKey: .fadeEdge) ?? base.fadeEdge
        fadeAmount = try c.decodeIfPresent(Double.self, forKey: .fadeAmount) ?? base.fadeAmount
        mediaSlotEnabled = try c.decodeIfPresent(Bool.self, forKey: .mediaSlotEnabled) ?? base.mediaSlotEnabled
        mediaSlotMode = try c.decodeIfPresent(DistanceTimelineMediaSlotMode.self, forKey: .mediaSlotMode) ?? base.mediaSlotMode
        mediaSystemImage = try c.decodeIfPresent(String.self, forKey: .mediaSystemImage) ?? base.mediaSystemImage
        mediaSlotSize = try c.decodeIfPresent(Double.self, forKey: .mediaSlotSize) ?? base.mediaSlotSize
        mediaSlot = try c.decodeIfPresent(OverlayIconSlot.self, forKey: .mediaSlot) ?? base.mediaSlot
        elevationProfileVisible = try c.decodeIfPresent(Bool.self, forKey: .elevationProfileVisible) ?? base.elevationProfileVisible

        if (try legacy.decodeIfPresent(Bool.self, forKey: .showPercent) ?? false), !statsBar.visible {
            statsBar.visible = true
            statsBar.placement = .rightAttached
            statsBar.inside = false
            statsBar.layoutMode = .compact
            if statsBar.slots.isEmpty {
                statsBar.slots = DistanceTimelineStatsBarConfig.default.slots
            }
            statsBar.slots[0] = DistanceTimelineStatsBarSlot(metric: .progress, visible: true, customLabel: "")
        }
    }

    /// Top edge Y of the axis label text band (layout coordinates, +Y downward), aligned with export `drawPlainText` rects.
    func distanceTimelineAxisLabelTextTopY(
        trackRect: CGRect,
        placement: DistanceTimelineAxisLabelTrackPlacement,
        scaledGap: CGFloat,
        textLineHeight: CGFloat
    ) -> CGFloat {
        switch placement {
        case .below:
            trackRect.maxY + scaledGap
        case .above:
            trackRect.minY - scaledGap - textLineHeight
        }
    }
}

enum OverlayRouteMapProvider: String, CaseIterable, Identifiable, Codable {
    case none
    case mapKit
    case customStaticAPI

    var id: String { rawValue }
}

enum OverlayRouteMapShape: String, CaseIterable, Identifiable, Codable {
    case square
    case circle

    var id: String { rawValue }

    var label: String {
        switch self {
        case .square: "Square"
        case .circle: "Circle"
        }
    }
}

enum OverlayRouteMapEdgeFade: String, CaseIterable, Identifiable, Codable {
    case solid
    case fadeOut

    var id: String { rawValue }

    var label: String {
        switch self {
        case .solid: "Solid Edge"
        case .fadeOut: "Fade Out"
        }
    }
}

enum OverlayRouteMapColorMode: String, CaseIterable, Identifiable, Codable {
    case solid
    case gradient

    var id: String { rawValue }

    var label: String {
        switch self {
        case .solid: "Solid"
        case .gradient: "Gradient"
        }
    }
}

enum OverlayRouteMapMarkerStyle: String, CaseIterable, Identifiable, Codable {
    case hidden
    case dot
    case pin
    case flag

    var id: String { rawValue }

    var label: String {
        switch self {
        case .hidden: "Hidden"
        case .dot: "Dot"
        case .pin: "Pin"
        case .flag: "Flag"
        }
    }
}

enum OverlayRouteMapBackgroundStyle: String, CaseIterable, Identifiable, Codable {
    case none
    case dark
    case light
    case terrain
    case satellite

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: "None"
        case .dark: "Dark"
        case .light: "Light"
        case .terrain: "Terrain"
        case .satellite: "Satellite"
        }
    }
}

enum RouteMapStatsMetric: String, CaseIterable, Identifiable, Codable {
    case progress
    case heartRate
    case pace
    case avgPace
    case lapPace
    case calories
    case elapsedTime
    case realTime
    case distance
    case elevation
    case cadence
    case power
    case verticalOscillation
    case groundContactTime
    case strideLength
    case verticalRatio
    case groundContactBalance
    case temperature
    case grade

    var id: String { rawValue }

    var label: String {
        switch self {
        case .progress: "Progress"
        case .heartRate: "Heart Rate"
        case .pace: "Pace"
        case .avgPace: "Avg Pace"
        case .lapPace: "Lap Pace"
        case .calories: "Calories"
        case .elapsedTime: "Time"
        case .realTime: "Real Time"
        case .distance: "Distance"
        case .elevation: "Elevation"
        case .cadence: "Cadence"
        case .power: "Power"
        case .verticalOscillation: "Vertical Oscillation"
        case .groundContactTime: "Ground Contact Time"
        case .strideLength: "Stride Length"
        case .verticalRatio: "Vertical Ratio"
        case .groundContactBalance: "GCT Balance"
        case .temperature: "Temperature"
        case .grade: "Grade"
        }
    }

    var overlayMetric: OverlayMetric {
        switch self {
        case .progress: .distance
        case .heartRate: .heartRate
        case .pace: .pace
        case .avgPace: .avgPace
        case .lapPace: .lapPace
        case .calories: .calories
        case .elapsedTime: .elapsedTime
        case .realTime: .realTime
        case .distance: .distance
        case .elevation: .elevation
        case .cadence: .cadence
        case .power: .power
        case .verticalOscillation: .verticalOscillation
        case .groundContactTime: .groundContactTime
        case .strideLength: .strideLength
        case .verticalRatio: .verticalRatio
        case .groundContactBalance: .groundContactBalance
        case .temperature: .temperature
        case .grade: .grade
        }
    }

    static var selectableCases: [RouteMapStatsMetric] {
        [.progress] + ActivityMetricCatalog.selectableMetrics.compactMap(Self.init(metric:))
    }

    init?(metric: OverlayMetric) {
        switch metric {
        case .heartRate: self = .heartRate
        case .pace: self = .pace
        case .avgPace: self = .avgPace
        case .lapPace: self = .lapPace
        case .calories: self = .calories
        case .elapsedTime: self = .elapsedTime
        case .realTime: self = .realTime
        case .distance: self = .distance
        case .elevation: self = .elevation
        case .cadence: self = .cadence
        case .power: self = .power
        case .verticalOscillation: self = .verticalOscillation
        case .groundContactTime: self = .groundContactTime
        case .strideLength: self = .strideLength
        case .verticalRatio: self = .verticalRatio
        case .groundContactBalance: self = .groundContactBalance
        case .temperature: self = .temperature
        case .grade: self = .grade
        default: return nil
        }
    }
}

// MARK: - Stats Bar enums

enum RouteMapStatsBarPlacement: String, Codable {
    case bottomAttached
    case topAttached
    case leftAttached
    case rightAttached
    case insideBottom
    case insideTop

    var isInside: Bool   { self == .insideBottom || self == .insideTop }

    var attachedDistanceTimelinePlacement: RouteMapStatsBarPlacement {
        switch self {
        case .insideTop: .topAttached
        case .insideBottom: .bottomAttached
        default: self
        }
    }
}

enum RouteMapStatsBarLayoutMode: String, Codable {
    /// All slots the same width, horizontal.
    case equalColumns
    /// First slot prominent (wider, larger font), rest equal.
    case emphasis
    /// Two rows × two columns (up to 4 slots).
    case grid2x2
    /// Slots stacked vertically — ideal for left/right placement.
    case stack
    /// Single dense row with inline value+unit and tiny label.
    case compact
}

// MARK: - Stats Bar model

struct RouteMapStatsBarSlot: Equatable, Codable {
    var metric: RouteMapStatsMetric
    var visible: Bool
    var customLabel: String
}

struct OverlayRouteMapStatsBarConfig: Equatable, Codable {
    var visible: Bool = false
    var placement: RouteMapStatsBarPlacement = .bottomAttached
    var inside: Bool = false
    var layoutMode: RouteMapStatsBarLayoutMode = .equalColumns
    /// Bar thickness in design units. For bottom/top this is height;
    /// for left/right this is the horizontal width. Range 32...160.
    var height: Double = 64
    /// Long-side span in design units. 0 = auto (fills map edge span).
    var width: Double = 0
    var offsetX: Double = 0
    var offsetY: Double = 0
    var itemSpacing: Double = 0
    var backgroundOpacity: Double = 0.88
    /// Gaussian blur radius applied to the bar background (design units). 0 = off.
    var blurRadius: Double = 0
    /// Opacity of the 1 pt divider lines between slots.
    var dividerOpacity: Double = 0.12
    /// Corner radius of the bar background shape (design units).
    var cornerRadius: Double = 0
    var valueFontName: String = FontLibraryManager.currentDefaultFamily
    var valueFontSize: Double = 30
    var valueFontWeight: OverlayFontWeight = .semibold
    var valueColor: OverlayColor = .white
    var labelFontName: String = FontLibraryManager.currentDefaultFamily
    var labelFontSize: Double = 10
    var labelFontWeight: OverlayFontWeight = .medium
    var labelColor: OverlayColor = OverlayColor(red: 1, green: 1, blue: 1, alpha: 0.58)
    var slots: [RouteMapStatsBarSlot] = [
        RouteMapStatsBarSlot(metric: .distance,    visible: true,  customLabel: ""),
        RouteMapStatsBarSlot(metric: .pace,        visible: true,  customLabel: ""),
        RouteMapStatsBarSlot(metric: .elapsedTime, visible: true,  customLabel: ""),
        RouteMapStatsBarSlot(metric: .heartRate,   visible: false, customLabel: ""),
    ]

    static let `default` = OverlayRouteMapStatsBarConfig()
}

extension OverlayRouteMapStatsBarConfig {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        visible           = try c.decodeIfPresent(Bool.self,                        forKey: .visible)           ?? false
        placement         = try c.decodeIfPresent(RouteMapStatsBarPlacement.self,   forKey: .placement)         ?? .bottomAttached
        inside            = try c.decodeIfPresent(Bool.self,                        forKey: .inside)            ?? false
        layoutMode        = try c.decodeIfPresent(RouteMapStatsBarLayoutMode.self,  forKey: .layoutMode)        ?? .equalColumns
        height            = min(max(try c.decodeIfPresent(Double.self,              forKey: .height)            ?? 64,   32), 160)
        width             = max(try c.decodeIfPresent(Double.self,                  forKey: .width)             ?? 0,    0)
        offsetX           = try c.decodeIfPresent(Double.self,                      forKey: .offsetX)           ?? 0
        offsetY           = try c.decodeIfPresent(Double.self,                      forKey: .offsetY)           ?? 0
        itemSpacing       = min(max(try c.decodeIfPresent(Double.self,              forKey: .itemSpacing)       ?? 0,    0),  32)
        backgroundOpacity = min(max(try c.decodeIfPresent(Double.self,              forKey: .backgroundOpacity) ?? 0.88, 0),  1)
        blurRadius        = min(max(try c.decodeIfPresent(Double.self,              forKey: .blurRadius)        ?? 0,    0),  32)
        dividerOpacity    = min(max(try c.decodeIfPresent(Double.self,              forKey: .dividerOpacity)    ?? 0.12, 0),  1)
        cornerRadius      = min(max(try c.decodeIfPresent(Double.self,              forKey: .cornerRadius)      ?? 0,    0),  40)
        valueFontName     = try c.decodeIfPresent(String.self,                      forKey: .valueFontName)     ?? Self.default.valueFontName
        valueFontSize     = try c.decodeIfPresent(Double.self,                      forKey: .valueFontSize)     ?? Self.default.valueFontSize
        valueFontWeight   = try c.decodeIfPresent(OverlayFontWeight.self,           forKey: .valueFontWeight)   ?? Self.default.valueFontWeight
        valueColor        = try c.decodeIfPresent(OverlayColor.self,                forKey: .valueColor)        ?? Self.default.valueColor
        labelFontName     = try c.decodeIfPresent(String.self,                      forKey: .labelFontName)     ?? Self.default.labelFontName
        labelFontSize     = try c.decodeIfPresent(Double.self,                      forKey: .labelFontSize)     ?? Self.default.labelFontSize
        labelFontWeight   = try c.decodeIfPresent(OverlayFontWeight.self,           forKey: .labelFontWeight)   ?? Self.default.labelFontWeight
        labelColor        = try c.decodeIfPresent(OverlayColor.self,                forKey: .labelColor)        ?? Self.default.labelColor
        slots             = try c.decodeIfPresent([RouteMapStatsBarSlot].self,      forKey: .slots)             ?? Self.default.slots
    }
}

enum OverlayGaugePreset: String, CaseIterable, Identifiable, Codable {
    case minimalSport
    case highContrast
    case roadRun
    case trailAdventure
    case techFuture
    case retroDigital
    case premiumGlass

    var id: String { rawValue }

    var label: String {
        switch self {
        case .minimalSport: "Minimal Sport"
        case .highContrast: "High Contrast Sport"
        case .roadRun: "Road Run"
        case .trailAdventure: "Trail Adventure"
        case .techFuture: "Future Tech"
        case .retroDigital: "Retro Digital"
        case .premiumGlass: "Premium Glass"
        }
    }
}

enum OverlayFontWeight: String, CaseIterable, Identifiable, Codable {
    case regular
    case medium
    case semibold
    case bold

    var id: String { rawValue }

    var label: String {
        switch self {
        case .regular: "Regular"
        case .medium: "Medium"
        case .semibold: "Semibold"
        case .bold: "Bold"
        }
    }
}

struct OverlayColor: Equatable, Hashable, Codable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double

    static let white = OverlayColor(red: 1, green: 1, blue: 1, alpha: 1)
    static let black = OverlayColor(red: 0, green: 0, blue: 0, alpha: 1)
    static let red = OverlayColor(red: 1, green: 0.24, blue: 0.2, alpha: 1)
    static let orange = OverlayColor(red: 1, green: 0.54, blue: 0.12, alpha: 1)
    static let yellow = OverlayColor(red: 1, green: 0.82, blue: 0.18, alpha: 1)
    static let green = OverlayColor(red: 0.25, green: 0.82, blue: 0.38, alpha: 1)
    static let blue = OverlayColor(red: 0.22, green: 0.58, blue: 1, alpha: 1)
    static let cyan = OverlayColor(red: 0.25, green: 0.75, blue: 1, alpha: 1)
    static let purple = OverlayColor(red: 0.56, green: 0.28, blue: 1, alpha: 1)
    static let pink = OverlayColor(red: 1, green: 0.28, blue: 0.43, alpha: 1)
    static let routeMapEndCheckerboard = OverlayColor(red: -1, green: -1, blue: -1, alpha: 1)

    var isRouteMapEndCheckerboard: Bool {
        self == .routeMapEndCheckerboard
    }
}

// MARK: - Weather Widget

enum WeatherCondition: String, CaseIterable, Identifiable, Equatable, Codable {
    case sunny
    case clearNight
    case partlyCloudy
    case cloudy
    case rain
    case heavyRain
    case thunder
    case snow
    case fog
    case wind

    var id: String { rawValue }

    var label: String {
        switch self {
        case .sunny: "Sunny"
        case .clearNight: "Clear Night"
        case .partlyCloudy: "Partly Cloudy"
        case .cloudy: "Cloudy"
        case .rain: "Rain"
        case .heavyRain: "Heavy Rain"
        case .thunder: "Thunderstorm"
        case .snow: "Snow"
        case .fog: "Fog"
        case .wind: "Wind"
        }
    }

    var sfSymbolName: String {
        switch self {
        case .sunny: "sun.max.fill"
        case .clearNight: "moon.stars.fill"
        case .partlyCloudy: "cloud.sun.fill"
        case .cloudy: "cloud.fill"
        case .rain: "cloud.drizzle.fill"
        case .heavyRain: "cloud.heavyrain.fill"
        case .thunder: "cloud.bolt.fill"
        case .snow: "snowflake"
        case .fog: "cloud.fog.fill"
        case .wind: "wind"
        }
    }

    var bundledImageName: String {
        switch self {
        case .sunny: "weather-sunny"
        case .clearNight: "weather-clear-night"
        case .partlyCloudy: "weather-partly-cloudy"
        case .cloudy: "weather-cloudy"
        case .rain: "weather-rain"
        case .heavyRain: "weather-heavy-rain"
        case .thunder: "weather-thunder"
        case .snow: "weather-snow"
        case .fog: "weather-fog"
        case .wind: "weather-wind"
        }
    }

    var iconTint: OverlayColor {
        switch self {
        case .sunny: OverlayColor(red: 1, green: 0.8, blue: 0.2, alpha: 1)
        case .clearNight: OverlayColor(red: 0.4, green: 0.5, blue: 1, alpha: 1)
        case .partlyCloudy: OverlayColor(red: 0.55, green: 0.55, blue: 0.55, alpha: 1)
        case .cloudy: OverlayColor(red: 0.45, green: 0.45, blue: 0.45, alpha: 1)
        case .rain: OverlayColor(red: 0.3, green: 0.6, blue: 1, alpha: 1)
        case .heavyRain: OverlayColor(red: 0.2, green: 0.4, blue: 0.9, alpha: 1)
        case .thunder: OverlayColor(red: 0.8, green: 0.6, blue: 0.1, alpha: 1)
        case .snow: OverlayColor(red: 0.75, green: 0.85, blue: 1, alpha: 1)
        case .fog: OverlayColor(red: 0.55, green: 0.55, blue: 0.6, alpha: 1)
        case .wind: OverlayColor(red: 0.5, green: 0.7, blue: 0.75, alpha: 1)
        }
    }

    static func fromWMO(_ code: Int) -> WeatherCondition {
        switch code {
        case 0, 1: .sunny
        case 2: .partlyCloudy
        case 3: .cloudy
        case 45, 48: .fog
        case 51, 53, 55, 56, 57, 61, 63, 65: .rain
        case 66, 67, 80, 81, 82: .heavyRain
        case 71, 73, 75, 77, 85, 86: .snow
        case 95, 96, 99: .thunder
        default: .cloudy
        }
    }

    static func fromOpenWeather(id: Int, icon: String?) -> WeatherCondition {
        switch id {
        case 200..<300:
            .thunder
        case 300..<400:
            .rain
        case 500, 501, 520, 521:
            .rain
        case 502, 503, 504, 511, 522, 531:
            .heavyRain
        case 600..<700:
            .snow
        case 701, 711, 721, 731, 741, 751, 761, 762:
            .fog
        case 771, 781:
            .wind
        case 800:
            icon?.hasSuffix("n") == true ? .clearNight : .sunny
        case 801:
            .partlyCloudy
        case 802...804:
            .cloudy
        default:
            .cloudy
        }
    }
}

enum WeatherTemperatureUnit: String, CaseIterable, Identifiable, Equatable, Codable {
    case celsius
    case fahrenheit

    var id: String { rawValue }

    var label: String {
        switch self {
        case .celsius: "Celsius (°C)"
        case .fahrenheit: "Fahrenheit (°F)"
        }
    }

    var shortLabel: String {
        switch self {
        case .celsius: "°C"
        case .fahrenheit: "°F"
        }
    }

    static func systemDefault() -> WeatherTemperatureUnit {
        Locale.current.measurementSystem == .us ? .fahrenheit : .celsius
    }

    func formatted(_ celsiusValue: Double) -> String {
        switch self {
        case .celsius: return "\(Int(celsiusValue.rounded()))°C"
        case .fahrenheit: return "\(Int((celsiusValue * 9 / 5 + 32).rounded()))°F"
        }
    }
}

enum WeatherDataSource: String, Identifiable, Equatable, Codable {
    case fitTemperature
    case manual
    case openMeteo
    case openWeather

    var id: String { rawValue }

    var label: String {
        switch self {
        case .fitTemperature: "Activity Temperature"
        case .manual: "Manual"
        case .openMeteo: "Open-Meteo API"
        case .openWeather: "OpenWeather API"
        }
    }

    var isAPI: Bool {
        switch self {
        case .openMeteo, .openWeather:
            true
        case .fitTemperature, .manual:
            false
        }
    }
}

enum WeatherMetricSlotValue: String, CaseIterable, Identifiable, Equatable, Hashable, Codable {
    case none
    case humidity
    case highLow
    case wind
    case feelsLike

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: "-"
        case .humidity: "Humidity"
        case .highLow: "High / Low"
        case .wind: "Wind"
        case .feelsLike: "Feels Like"
        }
    }

    var compactLabel: String {
        switch self {
        case .none: "-"
        case .humidity: "RH"
        case .highLow: "H/L"
        case .wind: "Wind"
        case .feelsLike: "Feels"
        }
    }
}

enum WeatherWidgetPalette: String, CaseIterable, Identifiable, Equatable, Codable {
    case presetDefault
    case blueGlass
    case lightGlass
    case graphite
    case minimalWhite

    var id: String { rawValue }

    var label: String {
        switch self {
        case .presetDefault: "Preset Default"
        case .blueGlass: "Blue Glass"
        case .lightGlass: "Light Glass"
        case .graphite: "Graphite"
        case .minimalWhite: "Minimal White"
        }
    }
}

struct WeatherPayload: Equatable, Codable {
    var condition: WeatherCondition
    var temperatureCelsius: Double
    var humidity: Double?
    var highTemperatureCelsius: Double?
    var lowTemperatureCelsius: Double?
    var windKph: Double?
    var feelsLikeCelsius: Double?
    var resolvedLocation: String?
    var sourceDate: Date?
    var fetchLocationMode: WeatherFetchLocationMode?

    init(
        condition: WeatherCondition,
        temperatureCelsius: Double,
        humidity: Double?,
        highTemperatureCelsius: Double?,
        lowTemperatureCelsius: Double?,
        windKph: Double?,
        feelsLikeCelsius: Double?,
        resolvedLocation: String?,
        sourceDate: Date?,
        fetchLocationMode: WeatherFetchLocationMode? = nil
    ) {
        self.condition = condition
        self.temperatureCelsius = temperatureCelsius
        self.humidity = humidity
        self.highTemperatureCelsius = highTemperatureCelsius
        self.lowTemperatureCelsius = lowTemperatureCelsius
        self.windKph = windKph
        self.feelsLikeCelsius = feelsLikeCelsius
        self.resolvedLocation = resolvedLocation
        self.sourceDate = sourceDate
        self.fetchLocationMode = fetchLocationMode
    }
}

/// Typography for a single piece of text inside a weather widget
/// (location, condition, temperature, slot title, slot label).
/// `fontSize` is the design-time size at the preset's reference width;
/// views scale it proportionally to the rendered width.
struct WeatherTextStyle: Equatable, Codable {
    var fontName: String
    var fontSize: Double
    var fontWeight: OverlayFontWeight
    var color: OverlayColor

    init(fontName: String = FontLibraryManager.currentDefaultFamily,
         fontSize: Double,
         fontWeight: OverlayFontWeight,
         color: OverlayColor) {
        self.fontName = fontName
        self.fontSize = fontSize
        self.fontWeight = fontWeight
        self.color = color
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        fontName = try c.decodeIfPresent(String.self, forKey: .fontName) ?? FontLibraryManager.currentDefaultFamily
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? 14
        fontWeight = try c.decodeIfPresent(OverlayFontWeight.self, forKey: .fontWeight) ?? .medium
        color = try c.decodeIfPresent(OverlayColor.self, forKey: .color) ?? .white
    }

    private enum CodingKeys: String, CodingKey {
        case fontName, fontSize, fontWeight, color
    }
}

struct WeatherWidgetStyle: Equatable, Codable {
    var dataSource: WeatherDataSource
    var useFITTemperature: Bool = false
    var manualCondition: WeatherCondition
    var manualTemperatureCelsius: Double
    var manualHumidity: Double
    var manualHigh: Double
    var manualLow: Double
    var manualWind: Double
    var manualFeelsLike: Double
    var conditionLabelOverride: String
    var humiditySuffix: String
    var humidityMetricLabel: String
    var windMetricLabel: String
    var feelsLikeMetricLabel: String
    var temperatureUnit: WeatherTemperatureUnit
    var locationText: String
    var showLocation: Bool
    var showWeekday: Bool
    var showHumidity: Bool
    var showHighLow: Bool
    var showWind: Bool
    var showFeelsLike: Bool
    var metricSlots: [WeatherMetricSlotValue]
    var cardBackgroundColor: OverlayColor
    var cardBackgroundOpacity: Double
    var cardCornerRadius: Double
    var dividerEnabled: Bool
    var dividerColor: OverlayColor
    var dividerThickness: Double
    var dividerOpacity: Double
    var palette: WeatherWidgetPalette
    var iconSize: Double
    var showIcon: Bool
    var showConditionLabel: Bool
    var width: Double
    var height: Double
    var slotBackgroundColor: OverlayColor
    var slotBackgroundOpacity: Double
    var slotSpacing: Double
    var locationTextStyle: WeatherTextStyle
    var conditionTextStyle: WeatherTextStyle
    var temperatureTextStyle: WeatherTextStyle
    var slotTitleTextStyle: WeatherTextStyle
    var slotLabelTextStyle: WeatherTextStyle
    var cachedWeather: WeatherPayload?

    static let `default` = WeatherWidgetStyle.simpleCard

    static let simpleCard = WeatherWidgetStyle(
        dataSource: .openMeteo,
        manualCondition: .sunny, manualTemperatureCelsius: 13,
        manualHumidity: 87, manualHigh: 16, manualLow: 11,
        manualWind: 12, manualFeelsLike: 21,
        conditionLabelOverride: "", humiditySuffix: "RH",
        humidityMetricLabel: "RH", windMetricLabel: "Wind", feelsLikeMetricLabel: "Feels",
        temperatureUnit: .systemDefault(), locationText: "",
        showLocation: true, showWeekday: true, showHumidity: true,
        showHighLow: false, showWind: false, showFeelsLike: false,
        metricSlots: [.humidity],
        cardBackgroundColor: OverlayColor(red: 0.30, green: 0.62, blue: 1.0, alpha: 1),
        cardBackgroundOpacity: 0.92, cardCornerRadius: 10,
        dividerEnabled: true, dividerColor: .white, dividerThickness: 1, dividerOpacity: 0.34,
        palette: .blueGlass, iconSize: 54, showIcon: true,
        showConditionLabel: true, width: 300, height: 110,
        slotBackgroundColor: .white, slotBackgroundOpacity: 0.16, slotSpacing: 10,
        locationTextStyle: WeatherTextStyle(fontSize: 19, fontWeight: .bold, color: .white),
        conditionTextStyle: WeatherTextStyle(fontSize: 26, fontWeight: .semibold, color: .white),
        temperatureTextStyle: WeatherTextStyle(fontSize: 33, fontWeight: .bold, color: .white),
        slotTitleTextStyle: WeatherTextStyle(fontSize: 15, fontWeight: .semibold, color: OverlayColor(red: 1, green: 1, blue: 1, alpha: 0.72)),
        slotLabelTextStyle: WeatherTextStyle(fontSize: 15, fontWeight: .semibold, color: OverlayColor(red: 1, green: 1, blue: 1, alpha: 0.72)),
        cachedWeather: nil
    )

    func normalizedMetricSlots() -> [WeatherMetricSlotValue] {
        Self.normalizedMetricSlots(metricSlots)
    }

    /// The single card renders one inline metric.
    static func normalizedMetricSlots(_ slots: [WeatherMetricSlotValue]) -> [WeatherMetricSlotValue] {
        [slots.first ?? .humidity]
    }

    private static func legacyMetricSlots(
        showHumidity: Bool,
        showHighLow: Bool,
        showWind: Bool,
        showFeelsLike: Bool,
        fallback: [WeatherMetricSlotValue]
    ) -> [WeatherMetricSlotValue] {
        var slots: [WeatherMetricSlotValue] = []
        if showHumidity { slots.append(.humidity) }
        if showHighLow { slots.append(.highLow) }
        if showWind { slots.append(.wind) }
        if showFeelsLike { slots.append(.feelsLike) }
        return slots.isEmpty ? fallback : slots
    }
}

extension WeatherWidgetStyle {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = WeatherWidgetStyle.simpleCard
        let decodedDataSource = try c.decodeIfPresent(WeatherDataSource.self, forKey: .dataSource) ?? defaults.dataSource
        switch decodedDataSource {
        case .fitTemperature:
            dataSource = .manual
        default:
            dataSource = decodedDataSource
        }
        useFITTemperature = try c.decodeIfPresent(Bool.self, forKey: .useFITTemperature)
            ?? (decodedDataSource == .fitTemperature)
        manualCondition = try c.decodeIfPresent(WeatherCondition.self, forKey: .manualCondition) ?? defaults.manualCondition
        manualTemperatureCelsius = try c.decodeIfPresent(Double.self, forKey: .manualTemperatureCelsius) ?? defaults.manualTemperatureCelsius
        manualHumidity = try c.decodeIfPresent(Double.self, forKey: .manualHumidity) ?? defaults.manualHumidity
        manualHigh = try c.decodeIfPresent(Double.self, forKey: .manualHigh) ?? defaults.manualHigh
        manualLow = try c.decodeIfPresent(Double.self, forKey: .manualLow) ?? defaults.manualLow
        manualWind = try c.decodeIfPresent(Double.self, forKey: .manualWind) ?? defaults.manualWind
        manualFeelsLike = try c.decodeIfPresent(Double.self, forKey: .manualFeelsLike) ?? defaults.manualFeelsLike
        conditionLabelOverride = try c.decodeIfPresent(String.self, forKey: .conditionLabelOverride) ?? defaults.conditionLabelOverride
        humiditySuffix = try c.decodeIfPresent(String.self, forKey: .humiditySuffix) ?? defaults.humiditySuffix
        humidityMetricLabel = try c.decodeIfPresent(String.self, forKey: .humidityMetricLabel) ?? defaults.humidityMetricLabel
        windMetricLabel = try c.decodeIfPresent(String.self, forKey: .windMetricLabel) ?? defaults.windMetricLabel
        feelsLikeMetricLabel = try c.decodeIfPresent(String.self, forKey: .feelsLikeMetricLabel) ?? defaults.feelsLikeMetricLabel
        temperatureUnit = try c.decodeIfPresent(WeatherTemperatureUnit.self, forKey: .temperatureUnit) ?? defaults.temperatureUnit
        locationText = try c.decodeIfPresent(String.self, forKey: .locationText) ?? defaults.locationText
        showLocation = try c.decodeIfPresent(Bool.self, forKey: .showLocation) ?? defaults.showLocation
        showWeekday = try c.decodeIfPresent(Bool.self, forKey: .showWeekday) ?? defaults.showWeekday
        showHumidity = try c.decodeIfPresent(Bool.self, forKey: .showHumidity) ?? defaults.showHumidity
        showHighLow = try c.decodeIfPresent(Bool.self, forKey: .showHighLow) ?? defaults.showHighLow
        showWind = try c.decodeIfPresent(Bool.self, forKey: .showWind) ?? defaults.showWind
        showFeelsLike = try c.decodeIfPresent(Bool.self, forKey: .showFeelsLike) ?? defaults.showFeelsLike
        metricSlots = Self.normalizedMetricSlots(
            try c.decodeIfPresent([WeatherMetricSlotValue].self, forKey: .metricSlots)
                ?? Self.legacyMetricSlots(showHumidity: showHumidity, showHighLow: showHighLow, showWind: showWind, showFeelsLike: showFeelsLike, fallback: defaults.metricSlots)
        )
        cardBackgroundColor = try c.decodeIfPresent(OverlayColor.self, forKey: .cardBackgroundColor) ?? defaults.cardBackgroundColor
        cardBackgroundOpacity = try c.decodeIfPresent(Double.self, forKey: .cardBackgroundOpacity) ?? defaults.cardBackgroundOpacity
        cardCornerRadius = try c.decodeIfPresent(Double.self, forKey: .cardCornerRadius) ?? defaults.cardCornerRadius
        dividerEnabled = try c.decodeIfPresent(Bool.self, forKey: .dividerEnabled) ?? defaults.dividerEnabled
        dividerColor = try c.decodeIfPresent(OverlayColor.self, forKey: .dividerColor) ?? defaults.dividerColor
        dividerThickness = try c.decodeIfPresent(Double.self, forKey: .dividerThickness) ?? defaults.dividerThickness
        dividerOpacity = try c.decodeIfPresent(Double.self, forKey: .dividerOpacity) ?? defaults.dividerOpacity
        palette = try c.decodeIfPresent(WeatherWidgetPalette.self, forKey: .palette) ?? defaults.palette
        iconSize = try c.decodeIfPresent(Double.self, forKey: .iconSize) ?? defaults.iconSize
        showIcon = try c.decodeIfPresent(Bool.self, forKey: .showIcon) ?? true
        showConditionLabel = try c.decodeIfPresent(Bool.self, forKey: .showConditionLabel) ?? defaults.showConditionLabel
        width = try c.decodeIfPresent(Double.self, forKey: .width) ?? defaults.width
        height = try c.decodeIfPresent(Double.self, forKey: .height) ?? defaults.height
        slotBackgroundColor = try c.decodeIfPresent(OverlayColor.self, forKey: .slotBackgroundColor) ?? defaults.slotBackgroundColor
        slotBackgroundOpacity = try c.decodeIfPresent(Double.self, forKey: .slotBackgroundOpacity) ?? defaults.slotBackgroundOpacity
        slotSpacing = try c.decodeIfPresent(Double.self, forKey: .slotSpacing) ?? defaults.slotSpacing
        locationTextStyle = try c.decodeIfPresent(WeatherTextStyle.self, forKey: .locationTextStyle) ?? defaults.locationTextStyle
        conditionTextStyle = try c.decodeIfPresent(WeatherTextStyle.self, forKey: .conditionTextStyle) ?? defaults.conditionTextStyle
        temperatureTextStyle = try c.decodeIfPresent(WeatherTextStyle.self, forKey: .temperatureTextStyle) ?? defaults.temperatureTextStyle
        slotTitleTextStyle = try c.decodeIfPresent(WeatherTextStyle.self, forKey: .slotTitleTextStyle) ?? defaults.slotTitleTextStyle
        slotLabelTextStyle = try c.decodeIfPresent(WeatherTextStyle.self, forKey: .slotLabelTextStyle) ?? defaults.slotLabelTextStyle
        cachedWeather = try c.decodeIfPresent(WeatherPayload.self, forKey: .cachedWeather)
    }
}
