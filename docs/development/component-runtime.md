# Component runtime

The [format specification](../overlay-components/spec-v0.1.md) defines what a
document means. This guide follows one instance from the Overlay Pool to a
frame. For change checklists see [Component development](component-development.md).

## From a tile to an instance

A Pace tile and a Distance tile have different library item IDs. Both load
`studio.numeric` and seed different `metricId` values. A tile ID identifies
a shortcut. The definition ID, version and digest identify its resource.
Each added element has its own identity, placement and parameter overrides.

1. `OverlayComponentLibraryItem` groups presets and visual definitions.
   `ProjectDocument.addComponentFromLibrary` creates the instance. Package
   imports pass through `OverlayComponentLoader` and carry their definition
   and assets into the project.
2. `OverlayComponentDetailView` builds controls from the definition.
   `OverlayComponentInspectorSections` promotes `stylePreset` and
   `layoutPreset`, groups primary controls in declaration order and collects
   advanced settings. Layout and Effects belong to the host.
3. `ProjectDocument.setComponentParameter` checks the declared kind before
   registering undo. For example, it clamps and quantizes numbers and rejects
   unknown enum choices. End a slider gesture with `finishContinuousEdit()`.
   A discrete edit gets one undo point.
4. Project schema 2 stores component references and overrides. Bundled
   references can refresh to the shipped digest for the same ID and version.
   Embedded bytes remain authoritative when their recorded digest differs.
   Retired native elements are dropped under [ADR 0014](../adr/0014-remove-native-numeric-overlays.md)
   and [ADR 0015](../adr/0015-remove-native-visual-overlays.md).

## From an instance to pixels

| Stage | Owner | Result |
|---|---|---|
| Validate | `OverlayComponentLoader` and `OverlayComponentParser` | Typed definition or diagnostics with JSON paths |
| Look up | `OverlayComponentRegistry` | Cached parsed definition keyed by bundled identity or canonical embedded digest and asset paths |
| Sample | `OverlayComponentActivityData` and workout helpers | Read-only signals, series and records at activity elapsed time |
| Resolve | `OverlayComponentResolver` | Typed parameters, evaluated bindings and resolved nodes with diagnostics |
| Place and draw | `OverlayComponentSkiaRenderer` | Measured bounds, clip and pixels in the shared Skia context |

The timeline or export adapter supplies the sample time. Expressions do not
convert media source time to activity time. `metric(...)` uses
`OverlayValueFormatter` for display strings. Use numeric signals for math.
`ActivityTimeline` derives `activity.speed` from the pace samples, and
`activity.verticalSpeed` and `activity.course` over a centered 10-second
window; `activity.sport` comes from the FIT session and sport messages
(`ActivitySport`). `ActivityCadenceKind` decides from the sport whether the
stored cadence is steps (`activity.cadence`), crank rpm
(`activity.cadenceRPM`) or neither. `OverlayComponentSignalAvailability` reports which
declared signals a loaded activity cannot supply, for Marketplace hints.
A cached definition still needs fresh data at each sampled time.

For a content-sized card, stack layout measures text at draw scale. The
preview publishes the resulting bounds for selection and hit testing. Moving
the element can reuse those bounds with a translated origin. Export never
publishes preview bounds. Apply host opacity, glow and shadow once around
the component so overlapping children blend correctly.

## Why native types still appear

The chart, map and other host nodes adapt resolved fields to existing Swift
render models. An internal `OverlayElementType` case can therefore be needed
even when users cannot add it. Route map host elements also drive snapshot
requests before rendering. Trace these consumers before deleting a style
field. For example, Distance Timeline, Elevation Chart and Route Map retain
legacy bar fields for project serialization. Host renderers ignore those
fields even when a preset enables them. Only a separate `studio.stats-bar`
instance samples the strip metrics and owns its bounds and styling.

For a missing tile check the library and resource name. For a missing control
check the parameter declaration and its `when` condition. For clipped output
compare measured bounds with the node frame and clip before changing the
drawing backend. See [Testing](../testing.md#component-regression-checks).
