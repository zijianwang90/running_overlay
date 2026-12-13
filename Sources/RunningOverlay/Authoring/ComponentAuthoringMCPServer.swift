import CoreGraphics
import Foundation

/// Authoring documents bundled with the app so an AI client gets the exact
/// protocol this build validates, without reading the repository.
enum ComponentAuthoringGuide {
    enum Topic: String, CaseIterable {
        case workflow
        case guide
        case spec
        case schema

        var resourceName: String {
            switch self {
            case .workflow: "authoring-skill"
            case .guide: "authoring-guide"
            case .spec: "authoring-spec"
            case .schema: "authoring-schema"
            }
        }

        var resourceExtension: String { self == .schema ? "json" : "md" }
    }

    struct Example {
        var name: String
        var summary: String
    }

    static let examples: [Example] = [
        Example(name: "metric-card", summary: "Content-sized card with one metric value, unit and label."),
        Example(name: "hr-pill", summary: "Heart-rate pill with a sparkline from a time series."),
        Example(name: "lap-splits", summary: "List of lap rows built with repeat."),
        Example(name: "running-gauge", summary: "Circular dial with configurable metric regions."),
        Example(name: "weather-card", summary: "Host-drawn weatherWidget node with a data-source param.")
    ]

    static func text(for topic: Topic) -> String? {
        resource(named: topic.resourceName, extension: topic.resourceExtension)
    }

    static func example(named name: String) -> String? {
        guard examples.contains(where: { $0.name == name }) else { return nil }
        return resource(named: "authoring-example-\(name)", extension: "json")
    }

    private static func resource(named name: String, extension fileExtension: String) -> String? {
        let bundle = Bundle.runningOverlayResources
        let url = bundle.url(forResource: name, withExtension: fileExtension, subdirectory: "Authoring")
            ?? bundle.url(forResource: name, withExtension: fileExtension)
        return url.flatMap { try? String(contentsOf: $0, encoding: .utf8) }
    }
}

/// A Model Context Protocol server for AI-assisted component authoring.
///
/// Started as `RunningOverlay --mcp` by an AI client (Claude Code, Codex,
/// Claude Desktop) over stdio, newline-delimited JSON-RPC 2.0. It exposes the
/// bundled authoring guides, validation, synthetic-data previews and the
/// drafts folder that the running app shows live. It never reads the user's
/// projects or activities and never reaches the network.
@MainActor
final class ComponentAuthoringMCPServer {
    typealias JSONObject = [String: Any]

    static let serverName = "running-overlay-studio"
    static let supportedProtocolVersions = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
    static let defaultPreviewTime: TimeInterval = 150

    static var isSkiaPreviewAvailable: Bool {
        #if canImport(CSkiaBridge)
        true
        #else
        false
        #endif
    }

    struct SelfTestResult: Equatable, Sendable {
        var passed: Bool
        var toolCount: Int
        var skiaPreviewAvailable: Bool
        var previewPixelSize: CGSize?
        var summary: String
    }

    let store: ComponentDraftStore
    private let recordActivity: Bool
    private let processID: Int32
    private var connectedClientName: String?
    private var connectedClientVersion: String?

    init(
        store: ComponentDraftStore = ComponentDraftStore(),
        recordActivity: Bool = true,
        processID: Int32 = ProcessInfo.processInfo.processIdentifier
    ) {
        self.store = store
        self.recordActivity = recordActivity
        self.processID = processID
    }

    // MARK: - Transport

    /// Serves requests from stdin until it closes. Stdout carries protocol
    /// messages only; diagnostics go to stderr.
    static func runStdio() -> Int32 {
        let server = ComponentAuthoringMCPServer()
        defer { server.recordDisconnect() }
        while let line = readLine(strippingNewline: true) {
            guard let reply = server.handle(line: line) else { continue }
            FileHandle.standardOutput.write(Data((reply + "\n").utf8))
        }
        return 0
    }

    /// Runs an in-process JSON-RPC smoke test against the server (initialize,
    /// tool discovery, validation, and PNG rendering when Skia is built). Uses
    /// an isolated temp folder so it never touches the user's drafts or live
    /// client telemetry.
    static func runSelfTest() -> SelfTestResult {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ros-mcp-selftest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let server = ComponentAuthoringMCPServer(
            store: ComponentDraftStore(directory: tempDir),
            recordActivity: false
        )

        guard let initReply = server.handle([
            "jsonrpc": "2.0",
            "id": 1,
            "method": "initialize",
            "params": ["protocolVersion": supportedProtocolVersions[1]]
        ]), initReply["result"] != nil else {
            return SelfTestResult(
                passed: false,
                toolCount: 0,
                skiaPreviewAvailable: isSkiaPreviewAvailable,
                previewPixelSize: nil,
                summary: "MCP initialize handshake failed."
            )
        }

        let listReply = server.handle(["jsonrpc": "2.0", "id": 2, "method": "tools/list"])
        let listedTools = ((listReply?["result"] as? JSONObject)?["tools"] as? [JSONObject]) ?? []
        guard listedTools.count == tools.count else {
            return SelfTestResult(
                passed: false,
                toolCount: listedTools.count,
                skiaPreviewAvailable: isSkiaPreviewAvailable,
                previewPixelSize: nil,
                summary: "Expected \(tools.count) MCP tools, found \(listedTools.count)."
            )
        }

        guard let sample = ComponentAuthoringGuide.example(named: "metric-card"),
              let validateResult = server.callTool("validate_component", arguments: ["component": sample]),
              (validateResult["isError"] as? Bool) == false else {
            return SelfTestResult(
                passed: false,
                toolCount: listedTools.count,
                skiaPreviewAvailable: isSkiaPreviewAvailable,
                previewPixelSize: nil,
                summary: "Bundled example validation failed."
            )
        }

        if isSkiaPreviewAvailable {
            guard let renderResult = server.callTool("render_component", arguments: [
                "component": sample,
                "scale": 1
            ]), (renderResult["isError"] as? Bool) == false,
                  let content = renderResult["content"] as? [JSONObject],
                  let imageBlock = content.first(where: { ($0["type"] as? String) == "image" }),
                  let encoded = imageBlock["data"] as? String,
                  let png = Data(base64Encoded: encoded),
                  png.starts(with: [0x89, 0x50, 0x4E, 0x47]) else {
                return SelfTestResult(
                    passed: false,
                    toolCount: listedTools.count,
                    skiaPreviewAvailable: true,
                    previewPixelSize: nil,
                    summary: "Skia PNG preview render failed."
                )
            }
            let sizeText = content.compactMap { $0["text"] as? String }.first ?? ""
            let previewSize = Self.parsePixelSize(from: sizeText)
            let sizeDetail = previewSize.map { " · PNG \(Int($0.width))×\(Int($0.height)) px" } ?? " · PNG preview OK"
            return SelfTestResult(
                passed: true,
                toolCount: listedTools.count,
                skiaPreviewAvailable: true,
                previewPixelSize: previewSize,
                summary: "MCP ready · \(listedTools.count) tools · validator OK\(sizeDetail)"
            )
        }

        return SelfTestResult(
            passed: true,
            toolCount: listedTools.count,
            skiaPreviewAvailable: false,
            previewPixelSize: nil,
            summary: "MCP ready · \(listedTools.count) tools · validator OK (PNG preview requires Skia build)"
        )
    }

    private static func parsePixelSize(from text: String) -> CGSize? {
        guard let match = text.firstMatch(of: /(\d+)x(\d+) px/),
              let width = Double(match.1),
              let height = Double(match.2) else {
            return nil
        }
        return CGSize(width: width, height: height)
    }

    func recordDisconnect() {
        guard recordActivity else { return }
        guard let current = store.mcpActivity(), current.pid == processID else { return }
        var ended = current
        ended.state = .disconnected
        ended.lastAction = "Session ended"
        ended.updatedAt = Date()
        store.writeMCPActivity(ended)
    }

    private func record(
        state: ComponentMCPActivity.State = .connected,
        tool: String? = nil,
        action: String,
        draftName: String? = nil
    ) {
        guard recordActivity else { return }
        let activity = ComponentMCPActivity(
            state: state,
            pid: processID,
            clientName: connectedClientName,
            clientVersion: connectedClientVersion,
            skiaPreviewAvailable: Self.isSkiaPreviewAvailable,
            lastTool: tool,
            lastAction: action,
            lastDraftName: draftName,
            updatedAt: Date()
        )
        store.writeMCPActivity(activity)
    }

    /// Handles one wire message. Returns the serialized response, or nil for
    /// notifications and blank lines.
    func handle(line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard let object = try? JSONSerialization.jsonObject(with: Data(trimmed.utf8)) else {
            return Self.serialize(Self.error(id: NSNull(), code: -32700, message: "Parse error"))
        }
        if let batch = object as? [Any] {
            let replies = batch.compactMap { ($0 as? JSONObject).flatMap(handle) }
            return replies.isEmpty ? nil : Self.serialize(replies)
        }
        guard let message = object as? JSONObject else {
            return Self.serialize(Self.error(id: NSNull(), code: -32600, message: "Invalid Request"))
        }
        return handle(message).map(Self.serialize)
    }

    /// Handles one decoded JSON-RPC message.
    func handle(_ message: JSONObject) -> JSONObject? {
        guard let method = message["method"] as? String else {
            // Responses to server-initiated requests; this server sends none.
            return nil
        }
        guard let id = message["id"] else {
            // Notifications (`notifications/initialized`, cancellations).
            return nil
        }
        let params = message["params"] as? JSONObject ?? [:]
        switch method {
        case "initialize":
            return Self.result(id: id, initializeResult(params))
        case "ping":
            return Self.result(id: id, [:])
        case "tools/list":
            return Self.result(id: id, ["tools": Self.tools])
        case "tools/call":
            guard let name = params["name"] as? String else {
                return Self.error(id: id, code: -32602, message: "Missing tool name")
            }
            let arguments = params["arguments"] as? JSONObject ?? [:]
            guard let result = callTool(name, arguments: arguments) else {
                return Self.error(id: id, code: -32602, message: "Unknown tool: \(name)")
            }
            return Self.result(id: id, result)
        default:
            return Self.error(id: id, code: -32601, message: "Method not found: \(method)")
        }
    }

    private func initializeResult(_ params: JSONObject) -> JSONObject {
        if let clientInfo = params["clientInfo"] as? JSONObject {
            if let name = clientInfo["name"] as? String, !name.isEmpty {
                connectedClientName = name
            }
            if let version = clientInfo["version"] as? String, !version.isEmpty {
                connectedClientVersion = version
            }
        }
        record(action: "Connected")
        let requested = params["protocolVersion"] as? String
        let version = requested.flatMap { Self.supportedProtocolVersions.contains($0) ? $0 : nil }
            ?? Self.supportedProtocolVersions[1]
        let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        return [
            "protocolVersion": version,
            "capabilities": ["tools": ["listChanged": false]],
            "serverInfo": [
                "name": Self.serverName,
                "title": "Running Overlay Studio",
                "version": appVersion ?? "dev"
            ],
            "instructions": Self.instructions
        ]
    }

    static let instructions = """
    Running Overlay Studio overlay components are declarative JSON documents \
    (spec ros.component/0.1) drawn over running videos. Before authoring, call \
    get_authoring_guide (workflow, then spec for exact vocabulary) and start \
    from list_builtin_components or list_examples. Iterate with validate_component and render_component \
    until the preview matches the request, then save_draft. Saved drafts \
    appear live in the app under Overlay Pool > Components > Drafts, and \
    instances already placed update when the draft is saved again. Previews \
    use synthetic activity and weather data only.
    """

    // MARK: - Tools

    static let tools: [JSONObject] = [
        tool(
            "get_authoring_guide",
            title: "Get authoring guide",
            description: "Returns bundled authoring documentation. 'workflow' is the short authoring procedure; 'guide' covers layout, bindings and CLI; 'spec' is the full ros.component/0.1 specification (node, param and expression vocabulary); 'schema' is the JSON Schema.",
            properties: ["topic": [
                "type": "string",
                "enum": ComponentAuthoringGuide.Topic.allCases.map(\.rawValue),
                "description": "Defaults to workflow."
            ]],
            readOnly: true
        ),
        tool(
            "list_examples",
            title: "List example components",
            description: "Lists example components to start from.",
            properties: [:],
            readOnly: true
        ),
        tool(
            "get_example",
            title: "Get example component",
            description: "Returns the JSON of one example component.",
            properties: ["name": ["type": "string", "description": "Example name from list_examples."]],
            required: ["name"],
            readOnly: true
        ),
        tool(
            "list_builtin_components",
            title: "List built-in components",
            description: "Lists distinct bundled definitions. Use get_builtin_component to read or fork_component to copy.",
            properties: [:], readOnly: true
        ),
        tool(
            "list_component_presets",
            title: "List component presets",
            description: "Lists metric presets with initial parameter values and IDs usable for reading and forking.",
            properties: [:], readOnly: true
        ),
        tool(
            "get_builtin_component",
            title: "Read built-in component",
            description: "Returns component JSON. For a preset, applies its values as parameter defaults.",
            properties: ["id": builtinID], required: ["id"], readOnly: true
        ),
        tool(
            "fork_component",
            title: "Copy built-in to a new draft",
            description: "Creates a new draft with a fresh user ID and returns its editable JSON. Never replaces a draft.",
            properties: [
                "id": builtinID,
                "name": ["type": "string", "description": "New display and file name, including ASCII letters or digits."]
            ],
            required: ["id", "name"], readOnly: false
        ),
        tool(
            "list_metrics",
            title: "List metrics",
            description: "Lists metric ids accepted by metric(id, unit...) and metric parameters.",
            properties: [:],
            readOnly: true
        ),
        tool(
            "validate_component",
            title: "Validate component",
            description: "Validates a component document and returns its id, version and parameters, or JSON-pointer diagnostics.",
            properties: ["component": componentProperty],
            required: ["component"],
            readOnly: true
        ),
        tool(
            "render_component",
            title: "Render component preview",
            description: "Renders a component to a transparent PNG with the app's renderer, using a synthetic 12-minute interval workout (warmup 0-60 s, work 60-300 s, rest 300-360 s, work 360-600 s, rest 600-660 s, cooldown 660-720 s) and synthetic weather. Inspect the image and iterate.",
            properties: [
                "component": componentProperty,
                "params": ["type": "object", "description": "Optional parameter overrides by parameter id."],
                "elapsedSeconds": previewTime,
                "scale": ["type": "number", "minimum": 0.5, "maximum": 4, "description": "Pixels per design unit. Defaults to 2."]
            ],
            required: ["component"],
            readOnly: true
        ),
        tool(
            "render_component_states",
            title: "Preview workout states",
            description: "Returns ordered PNGs at 1–6 activity times. Defaults to warmup, work, summary, rest and cooldown.",
            properties: [
                "component": componentProperty, "params": ["type": "object"],
                "times": ["type": "array", "minItems": 1, "maxItems": 6, "items": previewTime],
                "scale": batchScale
            ],
            required: ["component"], readOnly: true
        ),
        tool(
            "render_component_variants",
            title: "Compare parameter variants",
            description: "Returns ordered PNGs for 1–6 parameter override objects at one activity time (default 150 s).",
            properties: [
                "component": componentProperty, "elapsedSeconds": previewTime,
                "variants": ["type": "array", "minItems": 1, "maxItems": 6, "items": ["type": "object"]],
                "scale": batchScale
            ],
            required: ["component", "variants"], readOnly: true
        ),
        tool(
            "save_draft",
            title: "Save draft to the app",
            description: "Validates and saves a component as a named draft in Running Overlay Studio. It appears under Overlay Pool > Components > Drafts; saving the same name again updates placed instances live. Invalid components are not saved.",
            properties: [
                "name": ["type": "string", "description": "Draft file name, e.g. heart-rate-ring. Saving the same name replaces the draft."],
                "component": componentProperty
            ],
            required: ["name", "component"],
            readOnly: false
        ),
        tool(
            "list_drafts",
            title: "List drafts",
            description: "Lists drafts in the app's drafts folder with their validation status.",
            properties: [:],
            readOnly: true
        ),
        tool(
            "get_draft",
            title: "Get draft",
            description: "Returns the JSON of a saved draft so it can be revised.",
            properties: ["name": ["type": "string"]],
            required: ["name"],
            readOnly: true
        )
    ]

    private static let builtinID: JSONObject = [
        "type": "string", "description": "ID from list_builtin_components or list_component_presets."
    ]
    private static let previewTime: JSONObject = ["type": "number", "minimum": 0, "maximum": 720]
    private static let batchScale: JSONObject = ["type": "number", "minimum": 0.5, "maximum": 2, "default": 1]

    private static let componentProperty: JSONObject = [
        "description": "The component document, as a JSON object or a JSON string.",
        "type": ["object", "string"]
    ]

    private static func tool(
        _ name: String,
        title: String,
        description: String,
        properties: JSONObject,
        required: [String] = [],
        readOnly: Bool
    ) -> JSONObject {
        var schema: JSONObject = ["type": "object", "properties": properties]
        if !required.isEmpty { schema["required"] = required }
        return [
            "name": name,
            "title": title,
            "description": description,
            "inputSchema": schema,
            "annotations": [
                "readOnlyHint": readOnly,
                "destructiveHint": false,
                "idempotentHint": name != "fork_component",
                "openWorldHint": false
            ]
        ]
    }

    /// Runs a tool. Returns nil for an unknown tool; tool failures are
    /// reported in the result with `isError` so the model can correct them.
    func callTool(_ name: String, arguments: JSONObject) -> JSONObject? {
        do {
            switch name {
            case "get_authoring_guide":
                let topicName = arguments["topic"] as? String ?? "workflow"
                guard let topic = ComponentAuthoringGuide.Topic(rawValue: topicName),
                      let text = ComponentAuthoringGuide.text(for: topic) else {
                    return Self.failure("Unknown or missing guide topic '\(topicName)'.")
                }
                record(tool: name, action: "Read authoring \(topic.rawValue)")
                return Self.text(text)
            case "list_examples":
                record(tool: name, action: "Listed examples")
                return Self.text(ComponentAuthoringGuide.examples
                    .map { "- \($0.name): \($0.summary)" }
                    .joined(separator: "\n"))
            case "get_example":
                let exampleName = arguments["name"] as? String ?? ""
                guard let json = ComponentAuthoringGuide.example(named: exampleName) else {
                    return Self.failure("Unknown example '\(exampleName)'. Call list_examples.")
                }
                record(tool: name, action: "Read example '\(exampleName)'")
                return Self.text(json)
            case "list_builtin_components":
                let entries = try OverlayComponentLibrary.uniqueResources.map { item in
                    let reference = try OverlayComponentLibrary.reference(for: item)
                    let name = OverlayComponentRegistry.definition(for: reference)?.name.resolve()
                    return ["id": reference.id, "name": name ?? reference.id]
                }
                return Self.text(Self.serialize(entries))
            case "list_component_presets":
                let presets = try OverlayComponentLibraryItem.all.filter { !$0.parameters.isEmpty }.map { item -> JSONObject in
                    let params = try JSONSerialization.jsonObject(with: JSONEncoder().encode(item.parameters))
                    return ["id": item.id, "name": item.displayName, "params": params]
                }
                return Self.text(Self.serialize(presets))
            case "get_builtin_component", "fork_component":
                return try builtin(arguments, fork: name == "fork_component")
            case "list_metrics":
                record(tool: name, action: "Listed metrics")
                return Self.text(OverlayMetric.allCases
                    .map { "- \($0.rawValue): \($0.displayName)" }
                    .joined(separator: "\n"))
            case "validate_component":
                let reference = try reference(from: arguments)
                record(tool: name, action: "Validated \(reference.id)")
                return Self.text(summary(of: reference, heading: "Valid"))
            case "render_component":
                let rendered = try render(arguments, mode: .single)
                if (rendered["isError"] as? Bool) == false {
                    let refID = (try? reference(from: arguments).id) ?? "component"
                    record(tool: name, action: "Rendered preview (\(refID))")
                }
                return rendered
            case "render_component_states":
                let rendered = try render(arguments, mode: .states)
                if (rendered["isError"] as? Bool) == false {
                    let refID = (try? reference(from: arguments).id) ?? "component"
                    record(tool: name, action: "Rendered state previews (\(refID))")
                }
                return rendered
            case "render_component_variants":
                let rendered = try render(arguments, mode: .variants)
                if (rendered["isError"] as? Bool) == false {
                    let refID = (try? reference(from: arguments).id) ?? "component"
                    record(tool: name, action: "Rendered variant previews (\(refID))")
                }
                return rendered
            case "save_draft":
                let draft = try store.save(
                    name: arguments["name"] as? String ?? "",
                    data: try componentData(from: arguments)
                )
                record(tool: name, action: "Saved draft '\(draft.displayName)'", draftName: draft.id)
                return Self.text("""
                Saved draft '\(draft.id)' (\(draft.displayName)).
                It is listed in Running Overlay Studio under Overlay Pool > Components > Drafts. \
                Instances already placed from this component update automatically.
                """)
            case "list_drafts":
                record(tool: name, action: "Listed drafts")
                let drafts = store.drafts()
                guard !drafts.isEmpty else { return Self.text("No drafts yet.") }
                return Self.text(drafts.map { draft in
                    switch draft.status {
                    case .valid(let reference, let displayName):
                        "- \(draft.id): \(displayName) (\(reference.id) \(reference.version))"
                    case .invalid(let diagnostics):
                        "- \(draft.id): invalid, \(diagnostics.count) error(s)"
                    }
                }.joined(separator: "\n"))
            case "get_draft":
                let draftName = arguments["name"] as? String ?? ""
                guard let draft = store.draft(named: draftName) else {
                    return Self.failure("No draft named '\(draftName)'. Call list_drafts.")
                }
                record(tool: name, action: "Read draft '\(draft.id)'", draftName: draft.id)
                var isDirectory: ObjCBool = false
                FileManager.default.fileExists(atPath: draft.url.path, isDirectory: &isDirectory)
                let url = isDirectory.boolValue
                    ? draft.url.appendingPathComponent("component.json")
                    : draft.url
                return Self.text(try String(contentsOf: url, encoding: .utf8))
            default:
                return nil
            }
        } catch let error as OverlayComponentValidationError {
            return Self.failure("Invalid component:\n" + error.diagnostics
                .map { "\($0.path): \($0.severity == .error ? "error" : "warning"): \($0.message)" }
                .joined(separator: "\n"))
        } catch {
            return Self.failure(error.localizedDescription)
        }
    }

    private func builtin(_ arguments: JSONObject, fork: Bool) throws -> JSONObject {
        let id = arguments["id"] as? String ?? ""
        let preset = OverlayComponentLibraryItem.all.first { $0.id == id && !$0.parameters.isEmpty }
        let item = preset ?? OverlayComponentLibrary.uniqueResources.first { item in
            item.id.split(separator: "#").first == Substring(id)
        }
        guard let item, let data = OverlayComponentLibrary.data(for: item),
              var document = try JSONSerialization.jsonObject(with: data) as? JSONObject else {
            return Self.failure("Unknown built-in ID. Call list_builtin_components or list_component_presets.")
        }
        if let preset, var params = document["params"] as? [JSONObject] {
            for index in params.indices {
                guard let key = params[index]["id"] as? String, let value = preset.parameters[key] else { continue }
                params[index]["default"] = try JSONSerialization.jsonObject(
                    with: JSONEncoder().encode(value), options: .fragmentsAllowed
                )
            }
            document["params"] = params
        }
        if fork {
            let name = arguments["name"] as? String ?? ""
            document["id"] = "user.\(UUID().uuidString.lowercased())"
            document["name"] = name
            document["version"] = "1.0.0"
            try store.save(name: name, data: JSONSerialization.data(withJSONObject: document), replaceExisting: false)
        }
        return Self.text(Self.serialize(document))
    }

    private enum PreviewMode { case single, states, variants }

    private func render(_ arguments: JSONObject, mode: PreviewMode) throws -> JSONObject {
        let scale = try Self.number(
            arguments["scale"], default: mode == .single ? 2 : 1, range: mode == .single ? 0.5...4 : 0.5...2
        )
        let samples: [(time: Double, params: JSONObject)]
        switch mode {
        case .single:
            let time = try Self.number(arguments["elapsedSeconds"], default: Self.defaultPreviewTime, range: 0...720)
            guard let params = (arguments["params"] ?? JSONObject()) as? JSONObject else {
                return Self.failure("Pass a params object.")
            }
            samples = [(time, params)]
        case .variants:
            guard let overrides = arguments["variants"] as? [JSONObject], (1...6).contains(overrides.count) else {
                return Self.failure("Pass 1–6 parameter objects in variants.")
            }
            let time = try Self.number(arguments["elapsedSeconds"], default: Self.defaultPreviewTime, range: 0...720)
            samples = overrides.map { (time, $0) }
        case .states:
            guard let times = (arguments["times"] ?? [30, 150, 302, 330, 690]) as? [Any],
                  (1...6).contains(times.count), let params = (arguments["params"] ?? JSONObject()) as? JSONObject else {
                return Self.failure("Pass 1–6 times and an optional params object.")
            }
            samples = try times.map { (try Self.number($0, default: Self.defaultPreviewTime, range: 0...720), params) }
        }
        #if canImport(CSkiaBridge)
        let reference = try reference(from: arguments)
        guard let definition = OverlayComponentRegistry.definition(for: reference) else {
            throw ComponentCLIError.unresolvedDefinition
        }
        let activity = ComponentAuthoringFixture.workout()
        var content: [JSONObject] = []
        for (index, sample) in samples.enumerated() {
            let data = try JSONSerialization.data(withJSONObject: sample.params)
            let overrides = try JSONDecoder().decode([String: OverlayJSONValue].self, from: data)
            let parameters = try ComponentCommandRunner.validatedParameters(overrides, definition: definition)
            let rendered = try ComponentCommandRunner.renderPNG(
                reference: reference, parameters: parameters, activity: activity,
                elapsedTime: sample.time, weather: ComponentAuthoringFixture.weather, scale: scale
            )
            let label = mode == .variants ? "Variant" : "State"
            let prefix = mode == .single ? "Rendered" : "\(label) \(index + 1):"
            var lines = [
                "\(prefix) \(reference.id) at \(sample.time) s: \(Int(rendered.size.width))x\(Int(rendered.size.height)) px (scale \(scale))."
            ]
            lines += rendered.diagnostics.map { "warning: \($0)" }
            content.append(["type": "image", "data": rendered.png.base64EncodedString(), "mimeType": "image/png"])
            content.append(["type": "text", "text": lines.joined(separator: "\n")])
        }
        return ["content": content, "isError": false]
        #else
        return Self.failure("Rendering needs a Skia build of Running Overlay Studio; validate_component still works.")
        #endif
    }

    private static func number(_ value: Any?, default fallback: Double, range: ClosedRange<Double>) throws -> Double {
        guard let value else { return fallback }
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
              range.contains(number.doubleValue) else {
            throw ComponentCLIError.invalidParameters("Expected a number in \(range).")
        }
        return number.doubleValue
    }

    private func componentData(from arguments: JSONObject) throws -> Data {
        switch arguments["component"] {
        case let text as String:
            return Data(text.utf8)
        case let object as JSONObject:
            return try JSONSerialization.data(
                withJSONObject: object,
                options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            )
        default:
            throw ComponentAuthoringMCPError.missingComponent
        }
    }

    private func reference(from arguments: JSONObject) throws -> OverlayComponentReference {
        try OverlayComponentReference(definitionData: try componentData(from: arguments), source: .imported)
    }

    private func summary(of reference: OverlayComponentReference, heading: String) -> String {
        guard let definition = OverlayComponentRegistry.definition(for: reference) else {
            return "\(heading): \(reference.id) \(reference.version)"
        }
        let language = OverlayComponentInstance.hostLanguage
        var lines = [
            "\(heading): \(reference.id) \(reference.version)",
            "Name: \(definition.name.resolve(language: language))"
        ]
        let parameters = definition.params.map {
            "\($0.id) (\($0.label.resolve(language: language)))"
        }
        lines.append(parameters.isEmpty ? "Parameters: none" : "Parameters: " + parameters.joined(separator: ", "))
        return lines.joined(separator: "\n")
    }

    // MARK: - JSON-RPC helpers

    private static func text(_ text: String) -> JSONObject {
        ["content": [["type": "text", "text": text]], "isError": false]
    }

    private static func failure(_ text: String) -> JSONObject {
        ["content": [["type": "text", "text": text]], "isError": true]
    }

    private static func result(id: Any, _ result: JSONObject) -> JSONObject {
        ["jsonrpc": "2.0", "id": id, "result": result]
    }

    private static func error(id: Any, code: Int, message: String) -> JSONObject {
        ["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message]]
    }

    private static func serialize(_ value: Any) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: value, options: [.withoutEscapingSlashes]))
            ?? Data(#"{"jsonrpc":"2.0","id":null,"error":{"code":-32603,"message":"Internal error"}}"#.utf8)
        return String(decoding: data, as: UTF8.self)
    }
}

enum ComponentAuthoringMCPError: LocalizedError {
    case missingComponent

    var errorDescription: String? {
        switch self {
        case .missingComponent:
            "Pass the component document as 'component' (a JSON object or string)."
        }
    }
}
