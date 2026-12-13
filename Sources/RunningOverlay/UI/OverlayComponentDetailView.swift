import AppKit
import SwiftUI

/// Organizes visible component parameters into progressive Inspector groups:
/// top-level presets first, primary content/appearance sections next, host
/// layout additions, and a single collapsed Advanced group at the bottom.
struct OverlayComponentInspectorSections: Equatable {
    struct Section: Equatable {
        let title: String
        let parameters: [OverlayComponentParam]
    }

    static let defaultCollapsedSections: Set<String> = ["Advanced", "Component"]
    private static let presetParameterIDs: Set<String> = ["stylePreset", "layoutPreset"]

    let presetParameters: [OverlayComponentParam]
    let primarySections: [Section]
    let layoutParameters: [OverlayComponentParam]
    let advancedParameters: [OverlayComponentParam]

    static func organize(
        visibleParameters: [OverlayComponentParam],
        language: String = OverlayComponentInstance.hostLanguage
    ) -> OverlayComponentInspectorSections {
        var preset: [OverlayComponentParam] = []
        var layout: [OverlayComponentParam] = []
        var advanced: [OverlayComponentParam] = []
        var sectionOrder: [String] = []
        var sectionBuckets: [String: [OverlayComponentParam]] = [:]

        for parameter in visibleParameters {
            if presetParameterIDs.contains(parameter.id) {
                preset.append(parameter)
            } else if parameter.isAdvanced {
                advanced.append(parameter)
            } else if isLayoutSection(parameter) {
                layout.append(parameter)
            } else {
                let title = sectionTitle(for: parameter, language: language)
                if sectionBuckets[title] == nil {
                    sectionOrder.append(title)
                }
                sectionBuckets[title, default: []].append(parameter)
            }
        }

        let primary = sectionOrder.compactMap { title -> Section? in
            guard let params = sectionBuckets[title], !params.isEmpty else { return nil }
            return Section(title: title, parameters: params)
        }
        return OverlayComponentInspectorSections(
            presetParameters: preset,
            primarySections: primary,
            layoutParameters: layout,
            advancedParameters: advanced
        )
    }

    private static func sectionTitle(for parameter: OverlayComponentParam, language: String) -> String {
        if let section = parameter.section {
            return section.resolve(language: language)
        }
        return "Parameters"
    }

    private static func isLayoutSection(_ parameter: OverlayComponentParam) -> Bool {
        guard let section = parameter.section else { return false }
        return section.values.values.contains { value in
            let name = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return name.caseInsensitiveCompare("Layout") == .orderedSame || name == "布局"
        }
    }
}

/// Inspector detail panel for declarative overlay components.
///
/// Controls are generated from the definition's typed params and organized
/// progressively: Preset, primary sections, Layout, Effects, Advanced
/// (collapsed by default), Component info (collapsed by default), and an AI
/// customization shortcut.
struct OverlayComponentDetailView: View {
    @EnvironmentObject private var project: ProjectDocument
    @EnvironmentObject private var componentDrafts: ComponentDraftLibrary
    let elementID: OverlayElement.ID

    @State private var collapsedSections: Set<String> = OverlayComponentInspectorSections.defaultCollapsedSections

    var body: some View {
        if let element = project.selectedOverlay(elementID),
           let instance = element.component,
           let definition = OverlayComponentRegistry.definition(for: instance.reference) {
            let visible = visibleParameters(element: element, definition: definition)
            let organized = OverlayComponentInspectorSections.organize(visibleParameters: visible)
            ScrollView {
                VStack(spacing: NumericTokens.sectionGap) {
                    if !organized.presetParameters.isEmpty {
                        section("Preset") {
                            ForEach(organized.presetParameters, id: \.id) { parameter in
                                parameterControl(parameter, element: element, definition: definition)
                            }
                        }
                    }
                    if definition.usesHostWeather {
                        section("Weather") {
                            componentWeatherRows(element: element, instance: instance)
                        }
                    }
                    ForEach(organized.primarySections, id: \.title) { group in
                        section(group.title) {
                            ForEach(group.parameters, id: \.id) { parameter in
                                parameterControl(parameter, element: element, definition: definition)
                            }
                        }
                    }
                    section("Layout") {
                        OverlayLayoutInspectorRows(elementID: elementID)
                        ForEach(organized.layoutParameters, id: \.id) { parameter in
                            parameterControl(parameter, element: element, definition: definition)
                        }
                    }
                    // Element shadow, glow and opacity are host state, applied
                    // around the whole component outside its clip. Components
                    // do not draw these themselves.
                    OverlayEffectsInspectorModule(
                        elementID: elementID,
                        element: element,
                        showsFadeOutControls: false
                    )
                    if !organized.advancedParameters.isEmpty {
                        section("Advanced") {
                            ForEach(organized.advancedParameters, id: \.id) { parameter in
                                parameterControl(parameter, element: element, definition: definition)
                            }
                        }
                    }
                    section("Component") {
                        componentInfo(element: element, instance: instance, definition: definition)
                    }
                    Button {
                        componentDrafts.showingAIStudio = true
                    } label: {
                        Label("Customize with AI…", systemImage: "sparkles")
                            .font(EditorTheme.bodyStrongFont)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .padding(.horizontal, NumericTokens.panelPaddingX)
                    .help("Open AI Component Studio to fork and customize this component via MCP")
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(.bottom, NumericTokens.sectionGap)
            }
        } else {
            VStack(alignment: .leading, spacing: NumericTokens.space2) {
                Text("Component unavailable")
                    .font(NumericTokens.sectionTitleFont)
                    .foregroundStyle(NumericTokens.textPrimary)
                Text("This component definition could not be resolved.")
                    .font(NumericTokens.bodyFont)
                    .foregroundStyle(NumericTokens.textSecondary)
                Spacer()
            }
            .padding(NumericTokens.panelPaddingX)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    // MARK: - Sections

    private func section<Body: View>(
        _ title: String,
        @ViewBuilder content: () -> Body
    ) -> some View {
        let body = content()
        return InspectorCollapsibleSection(
            title: title,
            isExpanded: Binding(
                get: { !collapsedSections.contains(title) },
                set: { isOpen in
                    if isOpen { collapsedSections.remove(title) } else { collapsedSections.insert(title) }
                }
            )
        ) {
            body
        }
    }

    // MARK: - Component metadata

    @ViewBuilder
    private func componentInfo(
        element: OverlayElement,
        instance: OverlayComponentInstance,
        definition: OverlayComponentDefinition
    ) -> some View {
        InspectorDenseRow(label: "Name") {
            InspectorDenseReadout(text: definition.name.resolve(language: OverlayComponentInstance.hostLanguage))
        }
        InspectorDenseRow(label: "Version") {
            InspectorDenseReadout(text: definition.version, isNumeric: true)
        }
        InspectorDenseRow(label: "Source") {
            InspectorDenseReadout(text: sourceLabel(instance.reference.source))
        }
        InspectorDenseRow(label: "License") {
            InspectorDenseReadout(text: definition.license)
        }
        if let author = definition.author {
            InspectorDenseRow(label: "Author") {
                InspectorDenseReadout(text: author)
            }
        }
        if instance.reference.source == .bundled {
            InspectorDenseRow(label: "Definition") {
                Button("Duplicate to My Components") {
                    project.makeComponentEditable(element.id)
                }
                .controlSize(.small)
                .help("Embed this bundled definition so it can be customized.")
            }
        }
    }

    /// Weather fetched for the activity location is project state, not a
    /// component value: one snapshot serves every host-drawn weather
    /// component. The generated `dataSource` parameter still selects manual
    /// values or an API source.
    @ViewBuilder
    private func componentWeatherRows(
        element: OverlayElement,
        instance: OverlayComponentInstance
    ) -> some View {
        let source = ProjectDocument.componentWeatherSource(instance)
        if let payload = project.weatherPayloadForComponents {
            InspectorDenseRow(label: "Snapshot") {
                InspectorDenseReadout(
                    text: "\(payload.temperatureCelsius.formatted(.number.precision(.fractionLength(0))))°C · \(payload.condition.label)",
                    isNumeric: true
                )
            }
            if let location = payload.resolvedLocation, !location.isEmpty {
                InspectorDenseRow(label: "Location") {
                    InspectorDenseReadout(text: location)
                }
            }
        } else {
            InspectorDenseRow(label: "Snapshot") {
                InspectorDenseReadout(text: source.isAPI ? "Not fetched" : "Manual values")
            }
        }
        if source.isAPI {
            InspectorDenseRow(label: "Fetch") {
                Button("Activity Location") {
                    project.fetchWeatherForComponents(element.id)
                }
                .controlSize(.small)
                .disabled(project.activity.routePoints.isEmpty)
                .help("Fetch weather for the activity start location. Components never fetch weather themselves.")
            }
        }
    }

    private func sourceLabel(_ source: OverlayComponentSource) -> String {
        switch source {
        case .bundled: "Bundled (read-only)"
        case .imported: "Imported"
        case .project: "My Components"
        }
    }

    // MARK: - Parameter values

    private func rawValue(
        _ parameter: OverlayComponentParam,
        element: OverlayElement
    ) -> OverlayJSONValue? {
        element.component?.parameters[parameter.id]
    }

    private func numberValue(_ parameter: OverlayComponentParam, element: OverlayElement) -> Double {
        if case .number(let value)? = rawValue(parameter, element: element) {
            return value
        }
        if case .number(let value) = parameter.defaultValue {
            return value
        }
        return 0
    }

    private func colorValue(_ parameter: OverlayComponentParam, element: OverlayElement) -> OverlayColor {
        if case .string(let text)? = rawValue(parameter, element: element),
           let color = OverlayComponentColorParser.parse(text) {
            return color
        }
        if case .color(let color) = parameter.defaultValue {
            return color
        }
        return .white
    }

    private func stringValue(_ parameter: OverlayComponentParam, element: OverlayElement) -> String {
        if case .string(let text)? = rawValue(parameter, element: element) {
            return text
        }
        return parameter.defaultValue.string ?? ""
    }

    // MARK: - Controls

    @ViewBuilder
    private func parameterControl(
        _ parameter: OverlayComponentParam,
        element: OverlayElement,
        definition: OverlayComponentDefinition
    ) -> some View {
        let label = parameter.label.resolve(language: OverlayComponentInstance.hostLanguage)
        switch parameter.kind {
        case .number(let minimum, let maximum, let step, let unit, let style):
            let value = numberValue(parameter, element: element)
            if style == .field {
                ComponentNumberFieldRow(
                    label: label,
                    unit: unit,
                    value: value,
                    range: minimum...maximum,
                    decimalPlaces: step.map { decimals(for: $0) } ?? 2
                ) { newValue in
                    project.setComponentParameter(
                        elementID,
                        parameterID: parameter.id,
                        value: .number(newValue)
                    )
                }
            } else {
                InspectorDenseSliderRow(
                    label: label,
                    value: Binding(
                        get: { numberValue(parameter, element: element) },
                        set: { newValue in
                            project.setComponentParameter(
                                elementID,
                                parameterID: parameter.id,
                                value: .number(newValue),
                                continuous: true
                            )
                        }
                    ),
                    range: minimum...maximum,
                    displayText: displayText(value, unit: unit, step: step)
                )
            }

        case .boolean:
            let isOn: Bool = {
                if case .boolean(let value)? = rawValue(parameter, element: element) { return value }
                if case .boolean(let value) = parameter.defaultValue { return value }
                return false
            }()
            InspectorDenseRow(label: label) {
                Toggle(label, isOn: Binding(
                    get: {
                        if case .boolean(let value)? = rawValue(parameter, element: element) { return value }
                        if case .boolean(let value) = parameter.defaultValue { return value }
                        return false
                    },
                    set: { newValue in
                        project.setComponentParameter(
                            elementID,
                            parameterID: parameter.id,
                            value: .boolean(newValue)
                        )
                    }
                ))
                .toggleStyle(.checkbox)
                .labelsHidden()
                .accessibilityLabel(label)
                .accessibilityValue(isOn ? "On" : "Off")
            }

        case .color:
            let color = colorValue(parameter, element: element)
            InspectorDenseRow(label: label) {
                Text(color.componentHexString)
                    .font(NumericTokens.captionFont)
                    .monospaced()
                    .foregroundStyle(NumericTokens.textSecondary)
                ColorPicker(
                    label,
                    selection: Binding(
                        get: { Color(numericOverlay: color) },
                        set: { newColor in
                            let resolved = NSColor(newColor).usingColorSpace(.sRGB) ?? NSColor(newColor)
                            let updated = OverlayColor(
                                red: Double(resolved.redComponent),
                                green: Double(resolved.greenComponent),
                                blue: Double(resolved.blueComponent),
                                alpha: color.alpha
                            )
                            project.setComponentParameter(
                                elementID,
                                parameterID: parameter.id,
                                value: .string(updated.componentHexString)
                            )
                        }
                    ),
                    supportsOpacity: true
                )
                .labelsHidden()
                .frame(width: 44, height: NumericTokens.controlHeight)
            }

        case .enumeration(let options):
            let current = stringValue(parameter, element: element)
            InspectorDenseRow(label: label) {
                Menu {
                    ForEach(options, id: \.value) { option in
                        Button {
                            project.setComponentParameter(
                                elementID,
                                parameterID: parameter.id,
                                value: .string(option.value)
                            )
                        } label: {
                            if option.value == current {
                                Label(option.label.resolve(language: OverlayComponentInstance.hostLanguage), systemImage: "checkmark")
                            } else {
                                Text(option.label.resolve(language: OverlayComponentInstance.hostLanguage))
                            }
                        }
                    }
                } label: {
                    InspectorDenseMenuLabel(
                        title: options.first { $0.value == current }?
                            .label.resolve(language: OverlayComponentInstance.hostLanguage) ?? current
                    )
                }
                .inspectorMenuStyle()
                .frame(height: NumericTokens.controlHeight)
            }

        case .string(let maxLength):
            ComponentStringFieldRow(
                label: label,
                value: stringValue(parameter, element: element),
                maxLength: maxLength
            ) { newValue in
                project.setComponentParameter(
                    elementID,
                    parameterID: parameter.id,
                    value: .string(newValue)
                )
            }

        case .font:
            let current = stringValue(parameter, element: element).isEmpty
                ? FontLibraryManager.shared.defaultFamily
                : stringValue(parameter, element: element)
            InspectorDenseRow(label: label) {
                Menu {
                    ForEach(fontFamilies(including: current), id: \.self) { family in
                        Button {
                            project.setComponentParameter(
                                elementID,
                                parameterID: parameter.id,
                                value: .string(family)
                            )
                        } label: {
                            if family == current {
                                Label(family, systemImage: "checkmark")
                            } else {
                                Text(family)
                            }
                        }
                    }
                } label: {
                    InspectorDenseMenuLabel(title: current)
                }
                .inspectorMenuStyle()
                .frame(height: NumericTokens.controlHeight)
            }

        case .metric(let signals, _):
            let current = stringValue(parameter, element: element).isEmpty
                ? (signals.first ?? "")
                : stringValue(parameter, element: element)
            InspectorDenseRow(label: label) {
                Menu {
                    ForEach(signals.sorted(), id: \.self) { signal in
                        Button {
                            project.setComponentParameter(
                                elementID,
                                parameterID: parameter.id,
                                value: .string(signal)
                            )
                        } label: {
                            if signal == current {
                                Label(signal, systemImage: "checkmark")
                            } else {
                                Text(signal)
                            }
                        }
                    }
                } label: {
                    InspectorDenseMenuLabel(title: current)
                }
                .inspectorMenuStyle()
                .frame(height: NumericTokens.controlHeight)
            }
        }
    }

    private func fontFamilies(including current: String) -> [String] {
        var families = InspectorPresets.fontPresets
        if !families.contains(current) { families.insert(current, at: 0) }
        return families
    }

    private func decimals(for step: Double) -> Int {
        if step >= 1 { return 0 }
        if step >= 0.1 { return 1 }
        if step >= 0.01 { return 2 }
        return 3
    }

    private func displayText(_ value: Double, unit: String?, step: Double?) -> String {
        let formatted: String
        if let step {
            formatted = value.formatted(.number.precision(.fractionLength(decimals(for: step))))
        } else {
            formatted = OverlayComponentNumberFormatter.plain(value)
        }
        guard let unit, !unit.isEmpty else { return formatted }
        return "\(formatted) \(unit)"
    }

    // MARK: - Conditions

    private func visibleParameters(
        element: OverlayElement,
        definition: OverlayComponentDefinition
    ) -> [OverlayComponentParam] {
        let data = OverlayComponentActivityData(
            activity: project.activity,
            elapsedTime: project.layerDataSampleTime,
            zoneSnapshot: HeartRateZonePreferences.currentSnapshot(),
            canvasSize: CGSize(
                width: project.settings.resolution.width,
                height: project.settings.resolution.height
            ),
            elementScale: element.scale,
            weatherPayload: project.weatherPayloadForComponents
        )
        return definition.visibleParameters(overrides: element.component?.parameters ?? [:], data: data)
    }
}

/// Number param using a typed field instead of a slider (`style: "field"`).
private struct ComponentNumberFieldRow: View {
    @EnvironmentObject private var project: ProjectDocument
    var label: String
    var unit: String?
    var value: Double
    var range: ClosedRange<Double>
    var decimalPlaces: Int
    var onCommit: (Double) -> Void

    @State private var draft = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        InspectorDenseRow(label: label) {
            HStack(spacing: 4) {
                if let unit {
                    Text(unit)
                        .font(NumericTokens.captionFont)
                        .foregroundStyle(NumericTokens.textMuted)
                }
                TextField(label, text: $draft)
                    .textFieldStyle(.plain)
                    .font(NumericTokens.valueFieldFont)
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .focused($isFocused)
                    .frame(width: NumericTokens.valueFieldWidth)
                    .padding(.horizontal, 6)
                    .frame(height: NumericTokens.controlHeight)
                    .background(NumericTokens.fieldBackground)
                    .clipShape(RoundedRectangle(cornerRadius: NumericTokens.controlRadius))
                    .overlay(
                        RoundedRectangle(cornerRadius: NumericTokens.controlRadius)
                            .stroke(isFocused ? NumericTokens.accentBlue : NumericTokens.borderSubtle, lineWidth: isFocused ? 2 : 1)
                    )
                    .onAppear { draft = displayValue }
                    .onChange(of: displayValue) { _, newText in
                        if !isFocused { draft = newText }
                    }
                    .onChange(of: isFocused) { _, focused in
                        if !focused { commit() }
                    }
                    .onSubmit { commit() }
                    .onExitCommand {
                        draft = displayValue
                        isFocused = false
                    }
                    .accessibilityLabel(label)
            }
        }
    }

    private var displayValue: String {
        value.formatted(.number.precision(.fractionLength(decimalPlaces)))
    }

    private func commit() {
        let normalized = draft.replacingOccurrences(of: ",", with: ".")
        guard let parsed = Double(normalized), parsed.isFinite else {
            draft = displayValue
            return
        }
        draft = displayValue
        onCommit(min(max(parsed, range.lowerBound), range.upperBound))
        project.finishContinuousEdit()
    }
}

/// String param committed on Return or focus loss so typing is one undo point.
private struct ComponentStringFieldRow: View {
    @EnvironmentObject private var project: ProjectDocument
    var label: String
    var value: String
    var maxLength: Int
    var onCommit: (String) -> Void

    @State private var draft = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        InspectorDenseRow(label: label) {
            TextField(label, text: $draft)
                .textFieldStyle(.plain)
                .font(NumericTokens.bodyFont)
                .focused($isFocused)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 6)
                .frame(height: NumericTokens.controlHeight)
                .background(NumericTokens.fieldBackground)
                .clipShape(RoundedRectangle(cornerRadius: NumericTokens.controlRadius))
                .overlay(
                    RoundedRectangle(cornerRadius: NumericTokens.controlRadius)
                        .stroke(isFocused ? NumericTokens.accentBlue : NumericTokens.borderSubtle, lineWidth: isFocused ? 2 : 1)
                )
                .onAppear { draft = value }
                .onChange(of: value) { _, newValue in
                    if !isFocused { draft = newValue }
                }
                .onChange(of: isFocused) { _, focused in
                    if !focused { commit() }
                }
                .onSubmit { commit() }
                .onExitCommand {
                    draft = value
                    isFocused = false
                }
                .accessibilityLabel(label)
        }
    }

    private func commit() {
        let trimmed = String(draft.prefix(maxLength))
        draft = trimmed
        onCommit(trimmed)
        project.finishContinuousEdit()
    }
}
