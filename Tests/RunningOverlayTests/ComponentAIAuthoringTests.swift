import AppKit
import Foundation
import Testing
@testable import RunningOverlay

/// Drafts folder, live reload and the `--mcp` authoring server.
@MainActor
@Suite(.serialized, .skiaSerialized)
struct ComponentAIAuthoringTests {
    private static func metricCard(version: String = "1.0.0") throws -> String {
        let json = try #require(ComponentAuthoringGuide.example(named: "metric-card"))
        return json.replacingOccurrences(of: "\"version\": \"1.0.0\"", with: "\"version\": \"\(version)\"")
    }

    private static func temporaryStore() throws -> ComponentDraftStore {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("component-drafts-\(UUID().uuidString)", isDirectory: true)
        let store = ComponentDraftStore(directory: directory)
        try store.ensureDirectory()
        return store
    }

    private static func removing(_ store: ComponentDraftStore) {
        try? FileManager.default.removeItem(at: store.directory)
    }

    // MARK: - Draft store

    @Test func slugKeepsLettersDigitsAndSingleHyphens() {
        #expect(ComponentDraftStore.slug("  HR Ring / v2!! ") == "hr-ring-v2")
        #expect(ComponentDraftStore.slug("---") == "")
        #expect(ComponentDraftStore.slug("心率") == "")
    }

    @Test func savesValidDraftsAndRejectsInvalidOrReservedOnes() throws {
        let store = try Self.temporaryStore()
        defer { Self.removing(store) }

        let draft = try store.save(name: "Metric Card", data: Data(try Self.metricCard().utf8))
        #expect(draft.id == "metric-card")
        #expect(draft.reference?.id == "examples.metric-card")
        #expect(store.drafts().map(\.id) == ["metric-card"])

        #expect(throws: OverlayComponentValidationError.self) {
            try store.save(name: "broken", data: Data(#"{"spec":"ros.component/0.1"}"#.utf8))
        }
        let reserved = try Self.metricCard().replacingOccurrences(
            of: "\"examples.metric-card\"", with: "\"studio.metric-card\""
        )
        #expect(throws: ComponentDraftError.reservedID("studio.metric-card")) {
            try store.save(name: "reserved", data: Data(reserved.utf8))
        }
        #expect(throws: ComponentDraftError.invalidName("!!")) {
            try store.save(name: "!!", data: Data(try Self.metricCard().utf8))
        }
        #expect(store.drafts().count == 1)
    }

    @Test func listsHandWrittenInvalidDraftsWithDiagnostics() throws {
        let store = try Self.temporaryStore()
        defer { Self.removing(store) }
        try Data(#"{"spec":"ros.component/0.1"}"#.utf8)
            .write(to: store.directory.appendingPathComponent("broken.json"))
        try Data("ignored".utf8).write(to: store.directory.appendingPathComponent("notes.txt"))

        let drafts = store.drafts()
        #expect(drafts.map(\.id) == ["broken"])
        guard case let .invalid(diagnostics) = drafts.first?.status else {
            Issue.record("Expected an invalid draft")
            return
        }
        #expect(!diagnostics.isEmpty)
    }

    @Test func pastedRepliesSaveTheFencedComponent() throws {
        let store = try Self.temporaryStore()
        defer { Self.removing(store) }
        let reply = "Here is your card:\n```json\n\(try Self.metricCard())\n```\nEnjoy!"

        let draft = try store.saveDraft(fromPastedText: reply)
        #expect(draft.id == "metric-card")
        #expect(throws: ComponentDraftError.noComponentJSON) {
            try store.saveDraft(fromPastedText: "no json here")
        }
    }

    @Test func deleteRefusesFilesOutsideTheDraftsFolder() throws {
        let store = try Self.temporaryStore()
        defer { Self.removing(store) }
        let outside = ComponentDraft(
            id: "elsewhere",
            url: FileManager.default.temporaryDirectory.appendingPathComponent("elsewhere.json"),
            modified: Date(),
            status: .invalid([])
        )
        #expect(throws: ComponentDraftError.outsideDraftsFolder) {
            try store.delete(outside)
        }
    }

    // MARK: - Live reload

    @Test func changedDraftReloadsPlacedInstancesAsOneUndoPoint() throws {
        let store = try Self.temporaryStore()
        defer { Self.removing(store) }
        let first = try store.save(name: "card", data: Data(try Self.metricCard().utf8))
        let project = ProjectDocument()
        let library = ComponentDraftLibrary(store: store)
        library.start(project: project, interval: 3600)
        defer { library.stop() }
        #expect(library.drafts.map(\.id) == ["card"])

        let elementID = try #require(project.addComponentFromDraft(first))
        project.setComponentParameter(elementID, parameterID: "title", value: .string("Pulse"))

        let second = try store.save(name: "card", data: Data(try Self.metricCard(version: "1.1.0").utf8))
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(5)],
            ofItemAtPath: second.url.path
        )
        library.refresh()

        let reloaded = try #require(project.overlayLayout.elements.first { $0.id == elementID }?.component)
        #expect(reloaded.reference.version == "1.1.0")
        #expect(reloaded.parameters["title"] == .string("Pulse"))

        project.undo()
        let restored = try #require(project.overlayLayout.elements.first { $0.id == elementID }?.component)
        #expect(restored.reference.version == "1.0.0")
        #expect(restored.parameters["title"] == .string("Pulse"))
    }

    @Test func firstScanDoesNotRewriteExistingInstances() throws {
        let store = try Self.temporaryStore()
        defer { Self.removing(store) }
        let project = ProjectDocument()
        let original = try OverlayComponentReference(
            definitionData: Data(try Self.metricCard().utf8),
            source: .imported
        )
        let elementID = project.addComponentElement(reference: original)
        try store.save(name: "card", data: Data(try Self.metricCard(version: "2.0.0").utf8))

        let library = ComponentDraftLibrary(store: store)
        library.start(project: project, interval: 3600)
        defer { library.stop() }
        let component = try #require(project.overlayLayout.elements.first { $0.id == elementID }?.component)
        #expect(component.reference.version == "1.0.0")
    }

    @Test func reloadLeavesBundledAndOtherComponentsAlone() throws {
        let store = try Self.temporaryStore()
        defer { Self.removing(store) }
        let project = ProjectDocument()
        let item = try #require(OverlayComponentLibraryItem.all.first { $0.id == "studio.numeric#pace" })
        let bundledID = try #require(project.addComponentFromLibrary(item))
        let bundledDigest = project.overlayLayout.elements.first { $0.id == bundledID }?.component?.reference.digest
        let draft = try store.save(name: "card", data: Data(try Self.metricCard(version: "3.0.0").utf8))
        project.reloadComponentDefinition(from: draft)
        #expect(project.overlayLayout.elements.first { $0.id == bundledID }?.component?.reference.digest == bundledDigest)
        #expect(project.statusMessage != "Reloaded Metric Card from draft.")
    }

    /// ADR 0020: a draft that shares an id with an imported or installed
    /// Marketplace component reloads only the instances added from it.
    @Test func draftReloadSkipsImportedAndMarketplaceInstancesWithSameID() throws {
        let store = try Self.temporaryStore()
        defer { Self.removing(store) }
        let project = ProjectDocument()
        var installed = try OverlayComponentReference(
            definitionData: Data(try Self.metricCard().utf8),
            source: .imported
        )
        installed.distribution = OverlayComponentDistribution(
            listingId: "examples.metric-card",
            version: "1.0.0",
            sha256: String(repeating: "a", count: 64)
        )
        let installedID = project.addComponentElement(reference: installed)
        let importedID = project.addComponentElement(
            reference: try OverlayComponentReference(definitionData: Data(try Self.metricCard().utf8), source: .imported)
        )
        let first = try store.save(name: "card", data: Data(try Self.metricCard().utf8))
        let library = ComponentDraftLibrary(store: store)
        library.start(project: project, interval: 3600)
        defer { library.stop() }
        #expect(library.hasConflictingComponent(first, in: project))
        #expect(!library.isDraftOnCanvas(first, in: project))
        let draftID = try #require(project.addComponentFromDraft(first))
        #expect(library.isDraftOnCanvas(first, in: project))

        let second = try store.save(name: "card", data: Data(try Self.metricCard(version: "1.1.0").utf8))
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(5)],
            ofItemAtPath: second.url.path
        )
        library.refresh()

        func reference(_ id: OverlayElement.ID) -> OverlayComponentReference? {
            project.overlayLayout.elements.first { $0.id == id }?.component?.reference
        }
        #expect(reference(draftID)?.version == "1.1.0")
        #expect(reference(draftID)?.draft == "card")
        #expect(reference(installedID) == installed)
        #expect(reference(importedID)?.version == "1.0.0")
        #expect(reference(importedID)?.draft == nil)

        project.undo()
        #expect(reference(draftID)?.version == "1.0.0")
        #expect(reference(installedID) == installed)
    }

    @Test func autoAddSkipsNewDraftWhoseIDIsAlreadyInProject() throws {
        let store = try Self.temporaryStore()
        defer { Self.removing(store) }
        let project = ProjectDocument()
        project.addComponentElement(
            reference: try OverlayComponentReference(definitionData: Data(try Self.metricCard().utf8), source: .imported)
        )
        let library = ComponentDraftLibrary(store: store, autoAddNewDrafts: true)
        library.start(project: project, interval: 3600)
        defer { library.stop() }

        let created = try store.save(name: "remix", data: Data(try Self.metricCard(version: "2.0.0").utf8))
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(5)],
            ofItemAtPath: created.url.path
        )
        library.refresh()

        #expect(project.overlayLayout.elements.count == 1)
        #expect(project.overlayLayout.elements.first?.component?.reference.version == "1.0.0")
        #expect(library.hasConflictingComponent(created, in: project))
    }

    @Test func draftLinkAndDistributionPersistAndStayAdditive() throws {
        var reference = try OverlayComponentReference(
            definitionData: Data(try Self.metricCard().utf8),
            source: .imported
        )
        let plain = try JSONSerialization.jsonObject(with: JSONEncoder().encode(reference)) as? [String: Any]
        #expect(plain?["draft"] == nil)
        #expect(plain?["distribution"] == nil)

        reference.draft = "card"
        reference.distribution = OverlayComponentDistribution(
            listingId: "examples.metric-card",
            version: "1.0.0",
            sha256: String(repeating: "b", count: 64)
        )
        let element = OverlayTemplateElement(
            type: .component,
            positionX: 0.5,
            positionY: 0.5,
            scale: 1,
            style: OverlayStyle(),
            componentReference: reference
        )
        let decoded = try JSONDecoder().decode(OverlayTemplateElement.self, from: JSONEncoder().encode(element))
        #expect(decoded.componentReference == reference)

        var object = try #require(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(reference)) as? [String: Any]
        )
        object["futureField"] = ["nested": true]
        let tolerant = try JSONDecoder().decode(
            OverlayComponentReference.self,
            from: JSONSerialization.data(withJSONObject: object)
        )
        #expect(tolerant == reference)
    }

    @Test func savedTemplatesDropDraftLinks() throws {
        let store = try Self.temporaryStore()
        defer { Self.removing(store) }
        let draft = try store.save(name: "card", data: Data(try Self.metricCard().utf8))
        let project = ProjectDocument()
        try #require(project.addComponentFromDraft(draft))
        #expect(project.overlayLayout.elements.first?.component?.reference.draft == "card")

        project.saveOverlayTemplate(named: "Draft Layout")
        let template = try #require(project.overlayTemplates.first { $0.name == "Draft Layout" })
        #expect(template.elements.first?.componentReference?.draft == nil)
        #expect(project.overlayLayout.elements.first?.component?.reference.draft == "card")
    }

    @Test func reopenedProjectReloadsOnlyDraftLinkedInstances() throws {
        let store = try Self.temporaryStore()
        defer { Self.removing(store) }
        let first = try store.save(name: "card", data: Data(try Self.metricCard().utf8))
        let original = ProjectDocument()
        try #require(original.addComponentFromDraft(first))
        original.addComponentElement(
            reference: try OverlayComponentReference(definitionData: Data(try Self.metricCard().utf8), source: .imported)
        )
        let url = store.directory.appendingPathComponent("reopen.roproj")
        try original.writeProject(to: url)

        let reopened = ProjectDocument()
        _ = try reopened.loadProject(from: url)
        let references = reopened.overlayLayout.elements.compactMap { $0.component?.reference }
        #expect(references.map(\.draft) == ["card", nil])

        let library = ComponentDraftLibrary(store: store)
        library.start(project: reopened, interval: 3600)
        defer { library.stop() }
        let second = try store.save(name: "card", data: Data(try Self.metricCard(version: "1.2.0").utf8))
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(5)],
            ofItemAtPath: second.url.path
        )
        library.refresh()

        let versions = reopened.overlayLayout.elements.compactMap { $0.component?.reference.version }
        #expect(versions == ["1.2.0", "1.0.0"])
    }

    // MARK: - MCP server

    private func call(
        _ server: ComponentAuthoringMCPServer,
        _ method: String,
        id: Int = 1,
        params: [String: Any] = [:]
    ) throws -> [String: Any] {
        let request: [String: Any] = ["jsonrpc": "2.0", "id": id, "method": method, "params": params]
        let line = String(decoding: try JSONSerialization.data(withJSONObject: request), as: UTF8.self)
        let reply = try #require(server.handle(line: line))
        return try #require(try JSONSerialization.jsonObject(with: Data(reply.utf8)) as? [String: Any])
    }

    private func tool(
        _ server: ComponentAuthoringMCPServer,
        _ name: String,
        _ arguments: [String: Any]
    ) throws -> (isError: Bool, content: [[String: Any]]) {
        let reply = try call(server, "tools/call", params: ["name": name, "arguments": arguments])
        let result = try #require(reply["result"] as? [String: Any])
        return (
            result["isError"] as? Bool ?? false,
            try #require(result["content"] as? [[String: Any]])
        )
    }

    @Test func initializeNegotiatesProtocolAndListsTools() throws {
        let server = ComponentAuthoringMCPServer(store: try Self.temporaryStore())
        defer { Self.removing(server.store) }

        let known = try call(server, "initialize", params: ["protocolVersion": "2025-06-18"])
        let result = try #require(known["result"] as? [String: Any])
        #expect(result["protocolVersion"] as? String == "2025-06-18")
        #expect((result["serverInfo"] as? [String: Any])?["name"] as? String == "running-overlay-studio")

        let future = try call(server, "initialize", params: ["protocolVersion": "2099-01-01"])
        #expect((future["result"] as? [String: Any])?["protocolVersion"] as? String == "2025-06-18")

        let list = try call(server, "tools/list")
        let names = ((list["result"] as? [String: Any])?["tools"] as? [[String: Any]])?
            .compactMap { $0["name"] as? String }
        #expect(names == [
            "get_authoring_guide", "list_examples", "get_example",
            "list_builtin_components", "list_component_presets", "get_builtin_component", "fork_component",
            "list_metrics", "validate_component", "render_component", "render_component_states",
            "render_component_variants", "save_draft", "list_drafts", "get_draft"
        ])
    }

    @Test func notificationsAndUnknownMethodsFollowJSONRPC() throws {
        let server = ComponentAuthoringMCPServer(store: try Self.temporaryStore())
        defer { Self.removing(server.store) }
        #expect(server.handle(line: #"{"jsonrpc":"2.0","method":"notifications/initialized"}"#) == nil)
        #expect(server.handle(line: "   ") == nil)

        let parse = try #require(server.handle(line: "{not json"))
        #expect(parse.contains("-32700"))

        let unknown = try call(server, "resources/list")
        #expect((unknown["error"] as? [String: Any])?["code"] as? Int == -32601)

        let badTool = try call(server, "tools/call", params: ["name": "nope"])
        #expect((badTool["error"] as? [String: Any])?["code"] as? Int == -32602)
    }

    @Test func guidesExamplesAndValidationTools() throws {
        let server = ComponentAuthoringMCPServer(store: try Self.temporaryStore())
        defer { Self.removing(server.store) }

        for topic in ComponentAuthoringGuide.Topic.allCases {
            let guide = try tool(server, "get_authoring_guide", ["topic": topic.rawValue])
            #expect(!guide.isError)
            #expect(((guide.content.first?["text"] as? String)?.count ?? 0) > 500)
        }
        let example = try tool(server, "get_example", ["name": "lap-splits"])
        #expect((example.content.first?["text"] as? String)?.contains("ros.component/0.1") == true)
        #expect(try tool(server, "get_example", ["name": "../authoring-spec"]).isError)

        let valid = try tool(server, "validate_component", ["component": try Self.metricCard()])
        #expect(!valid.isError)
        #expect((valid.content.first?["text"] as? String)?.contains("examples.metric-card") == true)

        let object = try #require(
            try JSONSerialization.jsonObject(with: Data(try Self.metricCard().utf8)) as? [String: Any]
        )
        #expect(try tool(server, "validate_component", ["component": object]).isError == false)

        let invalid = try tool(server, "validate_component", ["component": #"{"spec":"ros.component/0.1"}"#])
        #expect(invalid.isError)
        #expect((invalid.content.first?["text"] as? String)?.contains("Invalid component") == true)
        #expect(try tool(server, "validate_component", [:]).isError)
    }

    @Test func catalogRoundTripsAllDefinitionsAndPresets() throws {
        let server = ComponentAuthoringMCPServer(store: try Self.temporaryStore())
        defer { Self.removing(server.store) }

        for (name, count) in [("list_builtin_components", 14), ("list_component_presets", 21)] {
            let response = try tool(server, name, [:])
            let json = try #require(response.content.first?["text"] as? String)
            let entries = try #require(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [[String: Any]])
            #expect(entries.count == count)
            for entry in entries {
                let id = try #require(entry["id"] as? String)
                let result = try tool(server, "get_builtin_component", ["id": id])
                let text = try #require(result.content.first?["text"] as? String)
                let reference = try OverlayComponentReference(definitionData: Data(text.utf8), source: .imported)
                #expect(reference.id == String(id.prefix { $0 != "#" }))
                if let params = entry["params"] as? [String: String] {
                    let definition = try #require(OverlayComponentRegistry.definition(for: reference))
                    #expect(definition.parameter(named: "metricId")?.defaultValue.string == params["metricId"])
                }
            }
        }
        for id in ["../numeric", "studio.running-gauge", "studio.numeric#missing"] {
            #expect(try tool(server, "get_builtin_component", ["id": id]).isError)
        }
        #expect(server.store.drafts().isEmpty)
    }

    @Test func forkCreatesEditablePresetWithoutReplacingDrafts() throws {
        let server = ComponentAuthoringMCPServer(store: try Self.temporaryStore())
        defer { Self.removing(server.store) }
        let args = ["id": "studio.numeric#pace", "name": "My Pace"]
        let result = try tool(server, "fork_component", args)
        #expect(!result.isError)
        let draft = try #require(server.store.draft(named: "my-pace"))
        let reference = try #require(draft.reference)
        #expect(reference.id.hasPrefix("user."))
        #expect(draft.displayName == "My Pace")
        let definition = try #require(OverlayComponentRegistry.definition(for: reference))
        #expect(definition.parameter(named: "metricId")?.defaultValue.string == "pace")
        let json = try #require(result.content.first?["text"] as? String)
        let returned = try OverlayComponentReference(definitionData: Data(json.utf8), source: .imported)
        #expect(returned.digest == reference.digest)
        #expect(try tool(server, "fork_component", ["id": "studio.route-map", "name": "my-pace"]).isError)
        #expect(try tool(server, "fork_component", ["id": "../secret", "name": "new"]).isError)
        #expect(server.store.drafts() == [draft])

        let package = server.store.directory.appendingPathComponent("custom.rocomponent")
        try FileManager.default.createDirectory(at: package, withIntermediateDirectories: false)
        #expect(try tool(server, "fork_component", ["id": "studio.route-map", "name": "Custom"]).isError)
        #expect(!FileManager.default.fileExists(atPath: server.store.directory.appendingPathComponent("custom.json").path))
    }

    @Test func batchPreviewsRejectInvalidInputs() throws {
        let server = ComponentAuthoringMCPServer(store: try Self.temporaryStore())
        defer { Self.removing(server.store) }
        for times: [Any] in [[], [true], [-1], [721], [1, 2, 3, 4, 5, 6, 7]] {
            let result = try tool(server, "render_component_states", ["component": try Self.metricCard(), "times": times])
            #expect(result.isError)
            #expect((result.content.first?["text"] as? String)?.contains("Skia build") == false)
        }
        #expect(try tool(server, "render_component_variants", ["variants": []]).isError)
    }

    @Test func draftToolsWriteIntoTheSharedFolder() throws {
        let store = try Self.temporaryStore()
        defer { Self.removing(store) }
        let server = ComponentAuthoringMCPServer(store: store)

        let saved = try tool(server, "save_draft", ["name": "HR Card", "component": try Self.metricCard()])
        #expect(!saved.isError)
        #expect(store.drafts().map(\.id) == ["hr-card"])

        let rejected = try tool(server, "save_draft", [
            "name": "broken", "component": #"{"spec":"ros.component/0.1"}"#
        ])
        #expect(rejected.isError)
        #expect(store.drafts().count == 1)

        let listed = try tool(server, "list_drafts", [:])
        #expect((listed.content.first?["text"] as? String)?.contains("hr-card") == true)
        let fetched = try tool(server, "get_draft", ["name": "hr-card"])
        #expect((fetched.content.first?["text"] as? String)?.contains("examples.metric-card") == true)
        #expect(try tool(server, "get_draft", ["name": "missing"]).isError)
    }

    #if canImport(CSkiaBridge)
    @Test func batchPreviewsReturnOrderedDistinctPNGs() throws {
        let server = ComponentAuthoringMCPServer(store: try Self.temporaryStore())
        defer { Self.removing(server.store) }
        let states = try tool(server, "render_component_states", [
            "component": try Self.metricCard(), "times": [320, 150]
        ])
        let variants = try tool(server, "render_component_variants", [
            "component": try Self.metricCard(), "variants": [["title": "A"], ["title": "B"]]
        ])
        for result in [states, variants] {
            #expect(!result.isError)
            let images = result.content.compactMap { $0["data"] as? String }
            #expect(Set(images).count == 2)
            #expect(result.content.count == 4)
        }
        let labels = states.content.compactMap { $0["text"] as? String }
        #expect(labels.first?.contains("320.0 s") == true)
        #expect(labels.last?.contains("150.0 s") == true)
        let defaults = try tool(server, "render_component_states", ["component": try Self.metricCard()])
        #expect(defaults.content.count == 10)
        #expect(try tool(server, "render_component_variants", [
            "component": try Self.metricCard(), "variants": [["unknown": 1]]
        ]).isError)
    }

    @Test func renderReturnsAPNGFromSyntheticData() throws {
        let server = ComponentAuthoringMCPServer(store: try Self.temporaryStore())
        defer { Self.removing(server.store) }
        let rendered = try tool(server, "render_component", [
            "component": try Self.metricCard(),
            "params": ["title": "Pulse"],
            "elapsedSeconds": 200,
            "scale": 1
        ])
        #expect(!rendered.isError)
        let image = try #require(rendered.content.first { $0["type"] as? String == "image" })
        #expect(image["mimeType"] as? String == "image/png")
        let encoded = try #require(image["data"] as? String)
        let data = try #require(Data(base64Encoded: encoded))
        #expect(data.starts(with: [0x89, 0x50, 0x4E, 0x47]))
        // A valid but transparent PNG is useless to the authoring client.
        let bitmap = try #require(NSBitmapImageRep(data: data))
        let hasVisiblePixels = (0..<bitmap.pixelsHigh).contains { y in
            (0..<bitmap.pixelsWide).contains { x in
                (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0
            }
        }
        #expect(hasVisiblePixels)

        let badParams = try tool(server, "render_component", [
            "component": try Self.metricCard(), "params": ["nope": 1]
        ])
        #expect(badParams.isError)
    }
    #endif

    // MARK: - Bundled guides and app guidance

    /// The MCP server must hand AI clients the protocol this build validates,
    /// so bundled copies must match the canonical documents.
    @Test func bundledGuidesMatchCanonicalDocs() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let canonical: [(ComponentAuthoringGuide.Topic, String)] = [
            (.workflow, "docs/overlay-components/skills/overlay-component-authoring/SKILL.md"),
            (.guide, "docs/overlay-components/authoring.md"),
            (.spec, "docs/overlay-components/spec-v0.1.md"),
            (.schema, "docs/overlay-components/schema/ros-component-0.1.schema.json")
        ]
        for (topic, path) in canonical {
            let expected = try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
            #expect(ComponentAuthoringGuide.text(for: topic) == expected, "\(path) drifted from its bundled copy")
        }
        for example in ComponentAuthoringGuide.examples {
            let expected = try String(
                contentsOf: root.appendingPathComponent(
                    "docs/overlay-components/examples/\(example.name).rocomponent.json"
                ),
                encoding: .utf8
            )
            #expect(ComponentAuthoringGuide.example(named: example.name) == expected)
            #expect(throws: Never.self) {
                _ = try OverlayComponentReference(definitionData: Data(expected.utf8), source: .imported)
            }
        }
    }

    @Test func connectCommandsTargetTheRunningExecutable() throws {
        let path = "/Applications/Running Overlay Studio.app/Contents/MacOS/RunningOverlay"
        #expect(ComponentAIClient.claudeCode.connectCommand(executablePath: path)
            == "claude mcp add running-overlay -- \"\(path)\" --mcp")
        #expect(ComponentAIClient.codex.connectCommand(executablePath: path)
            == "codex mcp add running-overlay -- \"\(path)\" --mcp")
        #expect(ComponentAIClient.other.connectCommand(executablePath: path) == nil)

        for jsonClient in [ComponentAIClient.claudeDesktop, ComponentAIClient.cursor] {
            let raw = try #require(jsonClient.connectCommand(executablePath: path))
            let config = try #require(try JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
            let server = (config["mcpServers"] as? [String: Any])?["running-overlay"] as? [String: Any]
            #expect(server?["command"] as? String == path)
            #expect(server?["args"] as? [String] == ["--mcp"])
        }

        let prompt = ComponentAIClient.authoringPrompt()
        #expect(prompt.contains("ros.component/0.1"))
        #expect(prompt.contains("# Specification"))
        #expect(ComponentAIClient.starterPrompts.count == 3)
    }

    @Test func mcpActivityTelemetryTracksConnectionToolsAndDisconnectWithoutPollutingDrafts() throws {
        let store = try Self.temporaryStore()
        defer { Self.removing(store) }
        let server = ComponentAuthoringMCPServer(store: store, recordActivity: true, processID: 4242)

        _ = try call(server, "initialize", params: [
            "protocolVersion": "2025-06-18",
            "clientInfo": ["name": "claude-code", "version": "1.2.3"]
        ])
        let connected = try #require(store.mcpActivity())
        #expect(connected.state == .connected)
        #expect(connected.pid == 4242)
        #expect(connected.clientName == "claude-code")
        #expect(connected.clientVersion == "1.2.3")
        #expect(connected.lastAction == "Connected")
        #expect(store.drafts().isEmpty)

        _ = try tool(server, "save_draft", ["name": "Live Ring", "component": try Self.metricCard()])
        let saved = try #require(store.mcpActivity())
        #expect(saved.lastTool == "save_draft")
        #expect(saved.lastDraftName == "live-ring")
        #expect(store.drafts().map(\.id) == ["live-ring"])

        let project = ProjectDocument()
        let liveLibrary = ComponentDraftLibrary(store: store, processAliveCheck: { $0 == 4242 })
        liveLibrary.start(project: project, interval: 3600)
        defer { liveLibrary.stop() }
        if case let .connected(clientName, _) = liveLibrary.mcpConnectionState {
            #expect(clientName == "claude-code")
        } else {
            Issue.record("Expected connected MCP state while helper PID is alive")
        }

        server.recordDisconnect()
        liveLibrary.refresh()
        if case let .recentlyActive(clientName, lastAction, _) = liveLibrary.mcpConnectionState {
            #expect(clientName == "claude-code")
            #expect(lastAction == "Session ended")
        } else {
            Issue.record("Expected recentlyActive MCP state right after disconnect")
        }
    }

    @Test func selfTestVerifiesHandshakeToolsAndValidation() {
        let result = ComponentAuthoringMCPServer.runSelfTest()
        #expect(result.passed)
        #expect(result.toolCount == ComponentAuthoringMCPServer.tools.count)
        #expect(result.skiaPreviewAvailable == ComponentAuthoringMCPServer.isSkiaPreviewAvailable)
        #if canImport(CSkiaBridge)
        #expect(result.previewPixelSize != nil)
        #endif
    }

    @Test func autoAddNewDraftsPlacesOnlyNewDraftsAfterBaseline() throws {
        let store = try Self.temporaryStore()
        defer { Self.removing(store) }
        _ = try store.save(name: "existing", data: Data(try Self.metricCard().utf8))

        let project = ProjectDocument()
        let library = ComponentDraftLibrary(store: store, autoReloadPlacedDrafts: true, autoAddNewDrafts: true)
        library.start(project: project, interval: 3600)
        defer { library.stop() }

        // Pre-existing draft from baseline scan is not auto-placed.
        #expect(project.overlayLayout.elements.isEmpty)

        let secondJSON = try Self.metricCard().replacingOccurrences(
            of: "\"examples.metric-card\"",
            with: "\"examples.auto-placed-card\""
        )
        let created = try store.save(name: "auto-card", data: Data(secondJSON.utf8))
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(5)],
            ofItemAtPath: created.url.path
        )
        library.refresh()

        #expect(project.overlayLayout.elements.count == 1)
        #expect(project.overlayLayout.elements.first?.component?.reference.id == "examples.auto-placed-card")
        #expect(library.isDraftOnCanvas(created, in: project))

        // Re-saving the same draft updates in place instead of adding a duplicate.
        let updatedJSON = secondJSON.replacingOccurrences(of: "\"1.0.0\"", with: "\"1.1.0\"")
        let updated = try store.save(name: "auto-card", data: Data(updatedJSON.utf8))
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(10)],
            ofItemAtPath: updated.url.path
        )
        library.refresh()

        #expect(project.overlayLayout.elements.count == 1)
        #expect(project.overlayLayout.elements.first?.component?.reference.version == "1.1.0")
    }

    @Test func syntheticFixtureCoversTheAdvertisedSchedule() {
        let activity = ComponentAuthoringFixture.workout()
        #expect(activity.duration == 720)
        #expect(activity.laps.map(\.kind) == [.warmup, .active, .rest, .active, .rest, .cooldown])
        #expect(activity.laps.map(\.startElapsedTime) == [0, 60, 300, 360, 600, 660])
        #expect(!activity.routePoints.isEmpty)
    }
}
