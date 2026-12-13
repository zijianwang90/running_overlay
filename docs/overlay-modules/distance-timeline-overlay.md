# Distance Timeline Overlay

Last updated: 2026-12-13

> **Status: bundled component.** The native `.distanceTimeline` element and
> `DistanceTimelineOverlayDetailView` were removed without migration (ADR
> 0015). Distance Timeline is now the bundled `studio.distance-timeline`
> component, whose `distanceTimeline` host node exposes the same renderer
> settings through the generated component Inspector; older elements of the
> native type are dropped on load. This document remains the rendering and
> design reference for that node.
>
> **Stats Bar is no longer attached (2026-11-09).** The timeline draws only its
> own track, axis and marker. Metric strips are the standalone
> `studio.stats-bar` component, placed freely by the user; the `statsBar` field
> was removed from the component node format and attached bars are always
> hidden by the resolver.

## Purpose

The [bundled component](../../Sources/RunningOverlay/Resources/Components/distance-timeline.json)
shows distance and progress at the sampled activity time. Its `stylePreset`
choices are Minimal, Broadcast (default) and Contrast. The original design
explored additional native presets. Use the JSON for the current controls.

Design spec:

- [Distance Timeline Overlay UI](../design/overlays/distance-timeline/distance-timeline-overlay-ui.md)
- [Structured spec](../design/overlays/distance-timeline/distance-timeline-overlay-ui.spec.json)
- [Style board](../design/overlays/distance-timeline/distance-timeline-overlay-styles.png)

## Rendering Model

The resolver builds `DistanceTimelineStyle` from the host node. Preview and
export share `OverlayDistanceTimelineRenderLayout` for the track, marker,
labels and optional media slot. The retained native `.distanceTimeline` case
is a render seed. Projects store a component instance.

## Inspector

- Value and Label can be shown separately. Value supports metric or imperial
  units and optional total distance. Label has its own typography and gap.
- Track settings include height, opacity, fill, ticks and density.
- Media settings include mode, system image and size. The mode enum includes
  SVG and image choices, but the bundled parameters do not provide an asset
  upload control.
- Minimal suppresses the background. Broadcast uses the background controls.
  Contrast uses a dark background at 96% opacity.
- `showAxisLabels` and `showDistancePoints` control endpoints and intermediate
  labels separately. Each has its own placement and offset. Axis typography
  also applies to the optional current distance label.
- `currentMarkerSizeMultiplier` scales the marker. Its distance label has
  independent placement and offset controls.

Component bounds follow `timelineWidth`/`timelineHeight` plus only the space
needed by out-of-frame labels that are currently enabled (axis endpoints,
distance points, marker distance). The retired attached Stats Bar no longer
reserves a fixed 460×150 box.
