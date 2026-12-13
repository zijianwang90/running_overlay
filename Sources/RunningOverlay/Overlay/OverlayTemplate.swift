import Foundation

struct OverlayTemplate: Identifiable, Codable, Equatable {
    var schemaVersion: Int
    var id: UUID
    var name: String
    var createdAt: Date
    var updatedAt: Date
    var referenceResolution: OverlayTemplateResolution?
    var elements: [OverlayTemplateElement]
    /// Embedded asset blobs for self-contained template export (Phase E6).
    var assets: [TemplateAsset]
    /// Elements of removed native numeric types skipped while decoding
    /// (ADR 0014). Not persisted.
    var droppedLegacyElementCount = 0

    init(
        schemaVersion: Int = 2,
        id: UUID = UUID(),
        name: String,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        referenceResolution: OverlayTemplateResolution? = nil,
        elements: [OverlayTemplateElement],
        assets: [TemplateAsset] = []
    ) {
        self.schemaVersion = schemaVersion
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.referenceResolution = referenceResolution
        // Draft links are editor-session state of one project; a saved
        // template is reusable and must not follow anyone's drafts.
        self.elements = elements.map(\.withoutDraftLink)
        self.assets = assets
    }

    init(
        name: String,
        layout: OverlayLayout,
        referenceResolution: OverlayTemplateResolution? = nil,
        now: Date = Date()
    ) {
        self.init(
            name: name,
            createdAt: now,
            updatedAt: now,
            referenceResolution: referenceResolution,
            elements: layout.elements.map(OverlayTemplateElement.init(element:))
        )
    }

    var layout: OverlayLayout {
        OverlayLayout(elements: elements.map(\.overlayElement))
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, id, name, createdAt, updatedAt, referenceResolution, elements, assets
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decode(Int.self, forKey: .schemaVersion)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        updatedAt = try c.decode(Date.self, forKey: .updatedAt)
        referenceResolution = try c.decodeIfPresent(OverlayTemplateResolution.self, forKey: .referenceResolution)
        let list = try c.decode(OverlayTemplateElementList.self, forKey: .elements)
        elements = list.elements
        droppedLegacyElementCount = list.droppedLegacyCount
        assets = try c.decodeIfPresent([TemplateAsset].self, forKey: .assets) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(schemaVersion, forKey: .schemaVersion)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encode(updatedAt, forKey: .updatedAt)
        try c.encodeIfPresent(referenceResolution, forKey: .referenceResolution)
        try c.encode(elements, forKey: .elements)
        if !assets.isEmpty {
            try c.encode(assets, forKey: .assets)
        }
    }
}

struct OverlayTemplateResolution: Codable, Equatable {
    var width: Int
    var height: Int
}

struct BuiltInOverlayTemplate: Identifiable, Equatable {
    struct Element: Equatable {
        var type: OverlayElementType
        var positionX: Double
        var positionY: Double
        var scale: Double
    }

    var id: String
    var name: String
    var elements: [Element]
    var resourceName: String? = nil

    static let all: [BuiltInOverlayTemplate] = [
        BuiltInOverlayTemplate(
            id: "easyRun",
            name: "Easy Run",
            elements: [],
            resourceName: "EasyRun"
        ),
        BuiltInOverlayTemplate(
            id: "intervalWorkout",
            name: "Interval Workout",
            elements: [],
            resourceName: "IntervalWorkout"
        ),
        BuiltInOverlayTemplate(
            id: "race",
            name: "Race",
            elements: [],
            resourceName: "Race"
        )
    ]

    static var defaultTemplate: BuiltInOverlayTemplate? {
        all.first { $0.id == "easyRun" }
    }

    /// Loads this template's bundled `.rotemplate` resource. Shared by the app
    /// and the headless `--render-job` resolver so both read the same bytes.
    func loadResourceTemplate() throws -> OverlayTemplate {
        guard let resourceName else {
            throw BuiltInOverlayTemplateError.missingResource(id)
        }

        let bundle = Bundle.runningOverlayResources
        let url = bundle.url(
                forResource: resourceName,
                withExtension: OverlayTemplateStore.fileExtension,
                subdirectory: "Templates"
              )
            ?? bundle.url(
                forResource: resourceName,
                withExtension: OverlayTemplateStore.fileExtension
            )

        guard let url else {
            throw BuiltInOverlayTemplateError.missingResource(id)
        }
        return try OverlayTemplateStore().loadTemplateFile(from: url)
    }
}

enum BuiltInOverlayTemplateError: LocalizedError, Equatable {
    case missingResource(String)

    var errorDescription: String? {
        switch self {
        case .missingResource(let id):
            "Built-in template resource is missing: \(id)."
        }
    }
}

struct OverlayTemplateElement: Codable, Equatable {
    var type: OverlayElementType
    var positionX: Double
    var positionY: Double
    var scale: Double
    var opacity: Double
    var isVisible: Bool
    var isLocked: Bool
    var style: OverlayStyle
    /// Component reference, persisted as `component`. Nil for native types.
    var componentReference: OverlayComponentReference?
    /// Component parameter values, persisted beside `component` as `params`.
    var componentParameters: [String: OverlayJSONValue]

    init(
        type: OverlayElementType,
        positionX: Double,
        positionY: Double,
        scale: Double,
        opacity: Double = 1,
        isVisible: Bool = true,
        isLocked: Bool = false,
        style: OverlayStyle,
        componentReference: OverlayComponentReference? = nil,
        componentParameters: [String: OverlayJSONValue] = [:]
    ) {
        self.type = type
        self.positionX = positionX
        self.positionY = positionY
        self.scale = scale
        self.opacity = min(max(opacity, 0), 1)
        self.isVisible = isVisible
        self.isLocked = isLocked
        self.style = style
        self.componentReference = componentReference
        self.componentParameters = componentParameters
    }

    init(element: OverlayElement) {
        self.init(
            type: element.type,
            positionX: element.position.x,
            positionY: element.position.y,
            scale: element.scale,
            opacity: element.opacity,
            isVisible: element.isVisible,
            isLocked: element.isLocked,
            style: element.style,
            componentReference: element.component?.reference,
            componentParameters: element.component?.parameters ?? [:]
        )
    }

    var withoutDraftLink: OverlayTemplateElement {
        var copy = self
        copy.componentReference = componentReference?.withoutDraftLink
        return copy
    }

    var overlayElement: OverlayElement {
        let component = componentReference.map { reference in
            // Projects and templates authored against an older app build keep
            // their id and version; refresh a bundled reference the host no
            // longer ships so the element keeps rendering with the current
            // definition. Imported and project definitions never refresh.
            let current = reference.source == .bundled
                && OverlayComponentRegistry.definition(for: reference) == nil
                ? OverlayComponentLibrary.currentBundledReference(matching: reference)
                : nil
            return OverlayComponentInstance(
                reference: current ?? reference,
                parameters: componentParameters
            )
        }
        return OverlayElement(
            type: type,
            position: CGPoint(x: positionX, y: positionY),
            scale: scale,
            opacity: opacity,
            isVisible: isVisible,
            isLocked: isLocked,
            style: style,
            component: component
        )
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case positionX
        case positionY
        case scale
        case opacity
        case isVisible
        case isLocked
        case style
        case component
        case params
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(positionX, forKey: .positionX)
        try container.encode(positionY, forKey: .positionY)
        try container.encode(scale, forKey: .scale)
        try container.encode(opacity, forKey: .opacity)
        try container.encode(isVisible, forKey: .isVisible)
        try container.encode(isLocked, forKey: .isLocked)
        try container.encode(style, forKey: .style)
        try container.encodeIfPresent(componentReference, forKey: .component)
        if !componentParameters.isEmpty {
            try container.encode(componentParameters, forKey: .params)
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        type = try container.decode(OverlayElementType.self, forKey: .type)
        positionX = try container.decode(Double.self, forKey: .positionX)
        positionY = try container.decode(Double.self, forKey: .positionY)
        scale = try container.decode(Double.self, forKey: .scale)
        opacity = min(max(try container.decodeIfPresent(Double.self, forKey: .opacity) ?? 1, 0), 1)
        isVisible = try container.decodeIfPresent(Bool.self, forKey: .isVisible) ?? true
        isLocked = try container.decodeIfPresent(Bool.self, forKey: .isLocked) ?? false
        style = try container.decode(OverlayStyle.self, forKey: .style)
        componentReference = try container.decodeIfPresent(OverlayComponentReference.self, forKey: .component)
        componentParameters = try container.decodeIfPresent(
            [String: OverlayJSONValue].self,
            forKey: .params
        ) ?? [:]
        if type == .component, componentReference == nil {
            throw DecodingError.dataCorruptedError(
                forKey: .component,
                in: container,
                debugDescription: "component element requires a component reference"
            )
        }
    }
}

/// Persisted overlay elements for projects and templates. Decoding skips the
/// native numeric element types removed without migration (ADR 0014) and
/// counts them so the caller can tell the user; every other element decodes
/// strictly. Encodes as a plain array.
struct OverlayTemplateElementList: Codable, Equatable {
    var elements: [OverlayTemplateElement]
    var droppedLegacyCount = 0

    init(_ elements: [OverlayTemplateElement]) {
        self.elements = elements
    }

    private struct TypeProbe: Decodable {
        var type: String
    }

    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var elements: [OverlayTemplateElement] = []
        while !container.isAtEnd {
            let elementDecoder = try container.superDecoder()
            let probe = try TypeProbe(from: elementDecoder)
            if OverlayElementType.removedRawValues.contains(probe.type) {
                droppedLegacyCount += 1
                continue
            }
            elements.append(try OverlayTemplateElement(from: elementDecoder))
        }
        self.elements = elements
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(elements)
    }
}

/// A base64-encoded asset blob embedded inside a `.rotemplate` file so
/// standalone template export/import is self-contained.
struct TemplateAsset: Codable, Equatable {
    var id: UUID
    var kind: UserAsset.Kind
    var originalName: String
    var sha256: String
    var fileExtension: String
    var base64Data: String
}

struct OverlayTemplateStore {
    static let fileExtension = "rotemplate"
    var fileURL: URL

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultFileURL()
    }

    func load() throws -> [OverlayTemplate] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return []
        }

        let data = try Data(contentsOf: fileURL)
        return try JSONDecoder().decode([OverlayTemplate].self, from: data)
    }

    func save(_ templates: [OverlayTemplate]) throws {
        let directoryURL = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(templates)
        try data.write(to: fileURL, options: .atomic)
    }

    func loadTemplateFile(from url: URL) throws -> OverlayTemplate {
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(OverlayTemplate.self, from: data)
    }

    func exportTemplate(_ template: OverlayTemplate, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(template)
        try data.write(to: url, options: .atomic)
    }

    private static func defaultFileURL() -> URL {
        let baseURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return baseURL
            .appendingPathComponent("RunningOverlay", isDirectory: true)
            .appendingPathComponent("OverlayTemplates.json")
    }
}
