import Foundation
import Testing
@testable import RunningOverlay

struct OverlayComponentLoaderTests {
    private func fixtureData(_ name: String) throws -> Data {
        let url = try #require(
            Bundle.module.url(
                forResource: name,
                withExtension: "json",
                subdirectory: "Fixtures/Components"
            )
        )
        return try Data(contentsOf: url)
    }

    private func errors(from data: Data, assets: Set<String> = []) -> [OverlayComponentDiagnostic] {
        do {
            _ = try OverlayComponentLoader.load(data: data, assets: assets)
            return []
        } catch let error as OverlayComponentValidationError {
            return error.errors
        } catch {
            return [OverlayComponentDiagnostic(path: "$", message: "unexpected error")]
        }
    }

    @Test func loadsHeartRatePillExample() throws {
        let data = try fixtureData("hr-pill")
        let package = try OverlayComponentLoader.load(data: data)

        #expect(package.definition.spec == "ros.component/0.1")
        #expect(package.definition.id == "studio.builtin.heart-rate-pill")
        #expect(package.definition.version == "1.0.0")
        #expect(package.definition.license == "MIT")
        #expect(package.definition.size == OverlayComponentSize(width: 240, height: 72))
        #expect(package.definition.params.count == 3)
        #expect(package.definition.bindings.count == 3)
        #expect(package.definition.nodes.count == 4)
        #expect(package.digest.hasPrefix("sha256:"))
        #expect(package.digest.count == "sha256:".count + 64)
    }

    @Test func loadsLapSplitsExampleWithRepeat() throws {
        let data = try fixtureData("lap-splits")
        let package = try OverlayComponentLoader.load(data: data)

        #expect(package.definition.id == "studio.examples.lap-splits")
        #expect(package.definition.nodes.count == 4)

        guard case .repeatNode(_, let itemName, let indexName, _, let children)? =
            package.definition.nodes.last?.kind else {
            Issue.record("expected trailing repeat node")
            return
        }
        #expect(itemName == "lap")
        #expect(indexName == "index")
        #expect(children.count == 5)
    }

    @Test func rejectsUnknownTopLevelFields() throws {
        let original = try fixtureData("hr-pill")
        var text = try #require(String(data: original, encoding: .utf8))
        text = text.replacingOccurrences(of: "{", with: "{\n  \"unexpected\": true,", options: [], range: text.startIndex..<text.index(after: text.startIndex))
        let diagnostics = errors(from: try #require(text.data(using: .utf8)))

        #expect(diagnostics.contains { $0.path == "$.unexpected" })
    }

    @Test func rejectsMissingNodes() throws {
        let json = """
        {
          "spec": "ros.component/0.1",
          "id": "community.test.empty",
          "version": "1.0.0",
          "name": "Empty",
          "license": "MIT",
          "size": [100, 100]
        }
        """
        let diagnostics = errors(from: try #require(json.data(using: .utf8)))
        #expect(diagnostics.contains { $0.path == "$.nodes" })
    }

    @Test func rejectsInvalidExpressionWithPointer() throws {
        let json = """
        {
          "spec": "ros.component/0.1",
          "id": "community.test.bad-expression",
          "version": "1.0.0",
          "name": "Bad",
          "license": "MIT",
          "size": [100, 100],
          "nodes": [
            { "type": "rect", "frame": ["=1 +", 0, 100, 100], "fill": "#000000" }
          ]
        }
        """
        let diagnostics = errors(from: try #require(json.data(using: .utf8)))
        #expect(diagnostics.contains { $0.path == "$.nodes[0].frame[0]" })
    }

    @Test func rejectsNestedRepeat() throws {
        let json = """
        {
          "spec": "ros.component/0.1",
          "id": "community.test.nested-repeat",
          "version": "1.0.0",
          "name": "Nested",
          "license": "MIT",
          "size": [100, 100],
          "bindings": { "values": { "list": "structure.laps" } },
          "nodes": [
            {
              "type": "repeat", "frame": [0, 0, 100, 100], "over": "=values",
              "children": [
                {
                  "type": "repeat", "frame": [0, 0, 100, 100], "over": "=values",
                  "children": [
                    { "type": "rect", "frame": [0, 0, 10, 10], "fill": "#FFFFFF" }
                  ]
                }
              ]
            }
          ]
        }
        """
        let diagnostics = errors(from: try #require(json.data(using: .utf8)))
        #expect(diagnostics.contains { $0.message.contains("nested repeat") })
    }

    @Test func loadsStackWithAutoSizedText() throws {
        let json = """
        {
          "spec": "ros.component/0.1",
          "id": "community.test.stack",
          "version": "1.0.0",
          "name": "Stack",
          "license": "MIT",
          "size": [200, 100],
          "nodes": [
            {
              "type": "stack",
              "direction": "vertical",
              "spacing": 6,
              "crossAlign": "center",
              "children": [
                {
                  "type": "text", "text": "=format(42, \\"integer\\")",
                  "font": { "family": "Helvetica Neue", "size": 20 },
                  "color": "#FFFFFF"
                },
                { "type": "rect", "frame": [0, 0, 40, 4], "fill": "#FFFFFF" }
              ]
            }
          ]
        }
        """
        let package = try OverlayComponentLoader.load(
            data: try #require(json.data(using: .utf8))
        )
        guard case .stack(let direction, _, let crossAlign, let children)? =
            package.definition.nodes.first?.kind else {
            Issue.record("expected stack node")
            return
        }
        #expect(direction == .literal("vertical"))
        #expect(crossAlign == .literal("center"))
        #expect(children.count == 2)
        #expect(children.first?.frame == nil)
        #expect(children.last?.frame != nil)
    }

    @Test func rejectsStackChildWithoutFrame() throws {
        let json = """
        {
          "spec": "ros.component/0.1",
          "id": "community.test.stack-child",
          "version": "1.0.0",
          "name": "Stack Child",
          "license": "MIT",
          "size": [100, 100],
          "nodes": [
            {
              "type": "stack",
              "children": [
                {
                  "type": "group",
                  "children": [
                    { "type": "rect", "frame": [0, 0, 10, 10], "fill": "#FFFFFF" }
                  ]
                }
              ]
            }
          ]
        }
        """
        let diagnostics = errors(from: try #require(json.data(using: .utf8)))
        #expect(diagnostics.contains { $0.path == "$.nodes[0].children[0].frame" })
    }

    @Test func rejectsDuplicateParameterIDs() throws {
        let json = """
        {
          "spec": "ros.component/0.1",
          "id": "community.test.duplicate-param",
          "version": "1.0.0",
          "name": "Duplicate",
          "license": "MIT",
          "size": [100, 100],
          "params": [
            { "id": "accent", "type": "color", "label": "Accent", "default": "#FF0000" },
            { "id": "accent", "type": "bool", "label": "Accent", "default": true }
          ],
          "nodes": [
            { "type": "rect", "frame": [0, 0, 100, 100], "fill": "#000000" }
          ]
        }
        """
        let diagnostics = errors(from: try #require(json.data(using: .utf8)))
        #expect(diagnostics.contains { $0.message.contains("duplicate param id") })
    }

    @Test func rejectsImageAssetMissingFromPackage() throws {
        let json = """
        {
          "spec": "ros.component/0.1",
          "id": "community.test.missing-asset",
          "version": "1.0.0",
          "name": "Missing Asset",
          "license": "MIT",
          "size": [100, 100],
          "nodes": [
            { "type": "image", "frame": [0, 0, 100, 100], "asset": "assets/missing.png" }
          ]
        }
        """
        let diagnostics = errors(
            from: try #require(json.data(using: .utf8)),
            assets: ["assets/present.png"]
        )
        #expect(diagnostics.contains { $0.path == "$.nodes[0].asset" })
    }

    @Test func acceptsImageAssetPresentInPackage() throws {
        let json = """
        {
          "spec": "ros.component/0.1",
          "id": "community.test.present-asset",
          "version": "1.0.0",
          "name": "Present Asset",
          "license": "MIT",
          "size": [100, 100],
          "nodes": [
            { "type": "image", "frame": [0, 0, 100, 100], "asset": "assets/present.png" }
          ]
        }
        """
        let package = try OverlayComponentLoader.load(
            data: try #require(json.data(using: .utf8)),
            assets: ["assets/present.png"]
        )
        #expect(package.assets == ["assets/present.png"])
    }

    @Test func rejectsInvalidParameterDefault() throws {
        let json = """
        {
          "spec": "ros.component/0.1",
          "id": "community.test.bad-default",
          "version": "1.0.0",
          "name": "Bad Default",
          "license": "MIT",
          "size": [100, 100],
          "params": [
            { "id": "size", "type": "number", "label": "Size", "min": 0, "max": 10, "default": 20 }
          ],
          "nodes": [
            { "type": "rect", "frame": [0, 0, 100, 100], "fill": "#000000" }
          ]
        }
        """
        let diagnostics = errors(from: try #require(json.data(using: .utf8)))
        #expect(diagnostics.contains { $0.path == "$.params[0].default" })
    }

    private func document(size: String = "[100, 100]", extra: String = "", nodes: String) -> Data {
        Data("""
        {
          "spec": "ros.component/0.1",
          "id": "community.test.m5a",
          "version": "1.0.0",
          "name": "M5a",
          "license": "MIT",
          "size": \(size),
          \(extra)
          "nodes": [\(nodes)]
        }
        """.utf8)
    }

    @Test func loadsSymbolNodeWithDefaultWeight() throws {
        let package = try OverlayComponentLoader.load(data: document(nodes: """
            { "type": "symbol", "name": "heart.fill", "frame": [0, 0, 22, 22], "color": "#FFFFFF" }
            """))
        guard case .symbol(let name, _, let weight, let scale, let rendering)? = package.definition.nodes.first?.kind else {
            Issue.record("expected symbol node")
            return
        }
        #expect(name == .literal("heart.fill"))
        #expect(weight == .literal("medium"))
        #expect(scale == .literal("medium"))
        #expect(rendering == .glyph)
    }

    @Test func rejectsInvalidSymbolNameAndMissingFrame() throws {
        let diagnostics = errors(from: document(nodes: """
            { "type": "symbol", "name": "Heart Fill", "frame": [0, 0, 22, 22], "color": "#FFFFFF" },
            { "type": "symbol", "name": "heart", "color": "#FFFFFF" }
            """))
        #expect(diagnostics.contains { $0.path == "$.nodes[0].name" })
        #expect(diagnostics.contains { $0.path == "$.nodes[1].frame" })
    }

    @Test func alignSelfIsOnlyValidOnStackChildren() throws {
        let package = try OverlayComponentLoader.load(data: document(nodes: """
            {
              "type": "stack", "direction": "vertical",
              "children": [
                { "type": "rect", "frame": [0, 0, 10, 10], "fill": "#FFFFFF", "alignSelf": "end" }
              ]
            }
            """))
        guard case .stack(_, _, _, let children)? = package.definition.nodes.first?.kind else {
            Issue.record("expected stack node")
            return
        }
        #expect(children.first?.alignSelf == .literal("end"))

        let diagnostics = errors(from: document(nodes: """
            { "type": "rect", "frame": [0, 0, 10, 10], "fill": "#FFFFFF", "alignSelf": "end" }
            """))
        #expect(diagnostics.contains { $0.path == "$.nodes[0].alignSelf" })
    }

    @Test func stackRejectsShapeChildEvenWithFrame() throws {
        let diagnostics = errors(from: document(nodes: """
            {
              "type": "stack",
              "children": [
                {
                  "type": "path", "frame": [0, 0, 10, 10], "fill": "#FFFFFF",
                  "commands": [["M", 0, 0], ["L", 10, 0], ["L", 10, 10], ["Z"]]
                }
              ]
            }
            """))
        #expect(diagnostics.contains { $0.path == "$.nodes[0].children[0].frame" })
    }

    @Test func loadsContentSizedDefinition() throws {
        let package = try OverlayComponentLoader.load(data: document(
            size: #""content""#,
            extra: ##""padding": [10, 6], "minSize": [120, 0], "background": { "color": "#00000033" },"##,
            nodes: """
            { "type": "text", "text": "120", "font": { "family": "system", "size": 28 }, "color": "#FFFFFF" }
            """
        ))
        let layout = try #require(package.definition.contentLayout)
        #expect(package.definition.size == .zero)
        #expect(layout.paddingX == .literal(10))
        #expect(layout.paddingY == .literal(6))
        #expect(layout.minWidth == .literal(120))
        #expect(layout.minHeight == .literal(0))
    }

    @Test func contentSizedDefinitionRejectsUnboxedNodesAndSizeBuiltins() throws {
        let diagnostics = errors(from: document(
            size: #""content""#,
            nodes: """
            { "type": "circle", "center": [5, 5], "radius": 5, "fill": "#FFFFFF" },
            { "type": "rect", "frame": [0, 0, "=width", 10], "fill": "#FFFFFF" },
            { "type": "group", "children": [
              { "type": "rect", "frame": [0, 0, 10, 10], "fill": "#FFFFFF" }
            ] }
            """
        ))
        #expect(diagnostics.contains { $0.path == "$.nodes[0].frame" })
        #expect(diagnostics.contains { $0.path == "$.nodes[1].frame[2]" })
        #expect(diagnostics.contains { $0.path == "$.nodes[2].frame" })
    }

    @Test func paddingAndMinSizeRequireContentSize() throws {
        let diagnostics = errors(from: document(
            extra: #""padding": [4, 4], "minSize": [10, 10],"#,
            nodes: ##"{ "type": "rect", "frame": [0, 0, 10, 10], "fill": "#FFFFFF" }"##
        ))
        #expect(diagnostics.contains { $0.path == "$.padding" })
        #expect(diagnostics.contains { $0.path == "$.minSize" })

        let badMode = errors(from: document(
            size: #""auto""#,
            nodes: ##"{ "type": "text", "text": "A", "font": { "family": "system", "size": 12 }, "color": "#FFFFFF" }"##
        ))
        #expect(badMode.contains { $0.path == "$.size" })
    }

    @Test func metricBuiltinValidatesLiteralIDsAndUnits() throws {
        let valid = errors(from: document(nodes: """
            {
              "type": "text", "text": "=metric(\\"pace\\", \\"paceImperial\\").value",
              "font": { "family": "system", "size": 12 }, "color": "#FFFFFF"
            }
            """))
        #expect(valid.isEmpty)

        let diagnostics = errors(from: document(nodes: """
            {
              "type": "text", "text": "=metric(\\"windAngle\\").value",
              "font": { "family": "system", "size": 12 }, "color": "#FFFFFF"
            },
            {
              "type": "text", "text": "=concat(metric(\\"distance\\", \\"paceImperial\\").unit)",
              "font": { "family": "system", "size": 12 }, "color": "#FFFFFF"
            }
            """))
        #expect(diagnostics.contains { $0.path == "$.nodes[0].text" && $0.message.contains("windAngle") })
        #expect(diagnostics.contains { $0.path == "$.nodes[1].text" && $0.message.contains("paceImperial") })
    }

    @Test func spacerIsOnlyValidInsideAStackAndTakesNoFrame() throws {
        let diagnostics = errors(from: document(nodes: """
            { "type": "spacer" },
            { "type": "stack", "children": [ { "type": "spacer", "frame": [0, 0, 4, 4] } ] }
            """))
        #expect(diagnostics.contains { $0.path == "$.nodes[0]" })
        #expect(diagnostics.contains { $0.path == "$.nodes[1].children[0].frame" })

        let package = try OverlayComponentLoader.load(data: document(nodes: """
            { "type": "stack", "children": [ { "type": "spacer", "length": 6 }, { "type": "spacer" } ] }
            """))
        guard case .stack(_, _, _, let children)? = package.definition.nodes.first?.kind else {
            Issue.record("expected stack")
            return
        }
        #expect(children.map(\.kind) == [.spacer(length: .literal(6), minimum: nil), .spacer(length: nil, minimum: nil)])
    }

    @Test func columnsAutoSizedTextRowsAndRunOpacityLoad() throws {
        let package = try OverlayComponentLoader.load(data: document(size: "\"content\"", nodes: """
            {
              "type": "stack",
              "children": [
                { "type": "spacer", "min": "=12" },
                {
                  "type": "textRows", "maxWidth": 120, "spacing": 4,
                  "rows": [{
                    "runs": [{
                      "text": "A", "font": { "family": "Helvetica Neue", "size": 12 },
                      "color": "#FFFFFF", "opacity": 0.5
                    }]
                  }]
                },
                {
                  "type": "columns", "width": 300,
                  "divider": { "width": 1, "color": "#FFFFFF", "height": 40 },
                  "children": [
                    {
                      "type": "textRows", "maxWidth": 90,
                      "rows": [{ "runs": [{
                        "text": "1", "font": { "family": "Helvetica Neue", "size": 12 },
                        "color": "#FFFFFF"
                      }] }]
                    }
                  ]
                }
              ]
            }
            """))
        guard case .stack(_, _, _, let children)? = package.definition.nodes.first?.kind else {
            Issue.record("expected stack")
            return
        }
        #expect(children.count == 3)
        guard case .spacer(let length, let minimum) = children[0].kind else {
            Issue.record("expected pinned spacer")
            return
        }
        #expect(length == nil)
        #expect(minimum == .expression(OverlayComponentExpression.literal(.number(12))))
        guard case .textRows(let rows, let spacing, let maxWidth) = children[1].kind else {
            Issue.record("expected auto-sized textRows")
            return
        }
        #expect(children[1].frame == nil)
        #expect(spacing == .literal(4))
        #expect(maxWidth == .literal(120))
        #expect(rows.count == 1)
        #expect(rows[0].runs[0].opacity == .literal(0.5))
        guard case .columns(let width, let divider, let columns) = children[2].kind else {
            Issue.record("expected columns")
            return
        }
        #expect(width == .literal(300))
        #expect(divider?.height == .literal(40))
        #expect(columns.count == 1)
    }

    @Test func autoSizedTextRowsRequireMaxWidthAndColumnsRequireWidth() throws {
        let diagnostics = errors(from: document(size: "\"content\"", nodes: """
            { "type": "textRows", "rows": [{ "runs": [{
                "text": "A", "font": { "family": "Helvetica Neue", "size": 12 }, "color": "#FFFFFF"
            }] }] }
            """))
        #expect(diagnostics.contains { $0.path == "$.nodes[0].maxWidth" })

        let columnsDiagnostics = errors(from: document(nodes: """
            { "type": "columns", "children": [] }
            """))
        #expect(columnsDiagnostics.contains { $0.path == "$.nodes[0].width" })
    }

    @Test func enumAndFontFieldsAcceptExpressionsAndValidateLiterals() throws {
        let package = try OverlayComponentLoader.load(data: document(nodes: """
            {
              "type": "stack", "direction": "=\\"vertical\\"", "crossAlign": "=\\"stretch\\"",
              "children": [
                {
                  "type": "text", "text": "A", "alignSelf": "=\\"end\\"",
                  "font": { "family": "=\\"Avenir Next\\"", "size": 12, "weight": "=\\"bold\\"" },
                  "color": "#FFFFFF"
                }
              ]
            }
            """))
        #expect(package.definition.nodes.count == 1)

        let diagnostics = errors(from: document(nodes: """
            {
              "type": "stack", "direction": "diagonal", "crossAlign": "middle",
              "children": [
                {
                  "type": "text", "text": "A", "alignSelf": "left",
                  "font": { "family": "", "size": 12, "weight": "extraBold" }, "color": "#FFFFFF"
                }
              ]
            }
            """))
        #expect(diagnostics.contains { $0.path == "$.nodes[0].direction" })
        #expect(diagnostics.contains { $0.path == "$.nodes[0].crossAlign" })
        #expect(diagnostics.contains { $0.path == "$.nodes[0].children[0].alignSelf" })
        #expect(diagnostics.contains { $0.path.hasPrefix("$.nodes[0].children[0].font") })
        #expect(diagnostics.contains { $0.path == "$.nodes[0].children[0].font.weight" })
    }

    @Test func bundledNumericDefinitionLoadsWithAPresetPerMetric() throws {
        let presets = OverlayComponentLibraryItem.numericPresets
        let numericMetrics = OverlayMetric.allCases.filter {
            !OverlayComponentLibraryItem.metricsWithoutNumericPreset.contains($0)
        }
        #expect(presets.count == numericMetrics.count)
        #expect(Set(presets.map(\.id)).count == presets.count)
        let item = try #require(presets.first)
        let data = try #require(OverlayComponentLibrary.data(for: item))
        let package = try OverlayComponentLoader.load(data: data)
        #expect(package.definition.id == "studio.numeric")
        #expect(package.definition.contentLayout != nil)
        guard case .enumeration(let options)? = package.definition.parameter(named: "metricId")?.kind else {
            Issue.record("expected metric enum")
            return
        }
        #expect(Set(options.map(\.value)) == Set(numericMetrics.map(\.rawValue)))
    }
}

extension OverlayComponentLoaderTests {
    @Test func loadsSegmentedBarWithComputedBindingsAndMarkers() throws {
        let package = try OverlayComponentLoader.load(data: document(extra: """
            "bindings": {
              "zones": { "list": "zone.heartRateZones" },
              "zoneCount": { "value": "=count(zones)" },
              "active": { "value": "=zoneCount - 1" }
            },
            """, nodes: """
            {
              "type": "segmentedBar", "frame": [0, 0, 200, 10],
              "orientation": "vertical",
              "segments": "=zones", "activeIndex": "=active",
              "activeWidthShare": 0.2, "activeThicknessScale": 1.4,
              "gap": 2, "radius": 5, "inactiveOpacity": 0.4,
              "glow": { "opacity": 0.5, "sigma": 8 },
              "border": { "color": "#FFFFFF", "opacity": 0.3, "width": 1 },
              "markers": [
                {
                  "role": "current", "index": "=active", "text": "=format(active)",
                  "color": "#FFFFFF", "position": "leading", "showsValue": 0,
                  "layout": "outside", "scale": 1.5,
                  "font": { "family": "Menlo", "size": 9 }
                },
                {
                  "role": "threshold", "fraction": 0.5, "text": "T", "color": "#FF0000",
                  "font": { "family": "Menlo", "size": 9 }
                }
              ]
            }
            """))
        guard case .segmentedBar(let bar)? = package.definition.nodes.first?.kind else {
            Issue.record("expected segmentedBar node")
            return
        }
        #expect(bar.segments.referencedIdentifiers.contains("zones"))
        #expect(bar.orientation == .literal("vertical"))
        #expect(bar.markers.count == 2)
        #expect(bar.markers[0].role == .current)
        #expect(bar.markers[0].layout == .outside)
        #expect(bar.markers[0].scale == .literal(1.5))
        #expect(bar.markers[0].font.size == .literal(9))
        #expect(bar.markers[1].role == .threshold)
        guard case .value(let expression) = package.definition.bindings["active"] else {
            Issue.record("expected a computed value binding")
            return
        }
        #expect(expression.referencedIdentifiers.contains("zoneCount"))
    }

    @Test func segmentedBarRejectsUnknownMarkerKeysAndRole() throws {
        let diagnostics = errors(from: document(nodes: """
            {
              "type": "segmentedBar", "frame": [0, 0, 200, 10], "segments": "=zones",
              "markers": [{
                "role": "rounded", "text": "x", "color": "#FFFFFF",
                "font": { "family": "Menlo", "size": 9 }
              }, {
                "role": "current", "text": "x", "color": "#FFFFFF", "width": 4,
                "font": { "family": "Menlo", "size": 9 }
              }]
            }
            """))
        #expect(diagnostics.contains { $0.path == "$.nodes[0].markers[0].role" })
        #expect(diagnostics.contains { $0.path == "$.nodes[0].markers[1].width" })
    }

    @Test func segmentedBarRejectsUnknownSideAndLayout() throws {
        let diagnostics = errors(from: document(nodes: """
            {
              "type": "segmentedBar", "frame": [0, 0, 200, 10], "segments": "=zones",
              "markers": [{
                "role": "current", "text": "x", "color": "#FFFFFF", "position": "beside",
                "font": { "family": "Menlo", "size": 9 }
              }, {
                "role": "current", "text": "x", "color": "#FFFFFF", "layout": "floating",
                "font": { "family": "Menlo", "size": 9 }
              }]
            }
            """))
        #expect(diagnostics.contains { $0.path == "$.nodes[0].markers[0].position" })
        #expect(diagnostics.contains { $0.path == "$.nodes[0].markers[1].layout" })
    }
}
