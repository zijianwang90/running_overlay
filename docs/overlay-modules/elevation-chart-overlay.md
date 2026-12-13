# Elevation Chart Overlay

Last updated: 2026-12-13

> **Status: bundled component.** The native `.elevationChart` element and
> `ElevationChartOverlayDetailView` were removed without migration (ADR 0015).
> The module is now the bundled `studio.elevation-chart` component, whose
> `elevationChart` host node exposes the same renderer settings through the
> generated component Inspector; older elements of the native type are dropped
> on load. This document remains the rendering and design reference for that
> node.
>
> **Stats Bar is no longer attached (2026-11-09).** The chart draws only its
> own profile, marker and labels. A metric strip is now the standalone
> `studio.stats-bar` component, placed freely by the user; the `statsBar`
> field was removed from the component node format and attached bars are
> always hidden by the resolver.

The [bundled definition](../../Sources/RunningOverlay/Resources/Components/elevation-chart.json)
declares the editable chart parameters.

## Current Implementation

- Overlay type: `OverlayElementType.elevationChart` (render seed; not creatable)
- Style model: `ElevationChartStyle` on `OverlayStyle.elevationChart`
- Inspector: generated `OverlayComponentDetailView` over the component's `elevationChart` node parameters
- Layout controls: shared `CollapsibleLayoutInspectorSection` and `OverlayLayoutInspectorRows`
- Preview and export use the resolved `elevationChart` host node and `SkiaElevationChartRenderer`. The SwiftUI comparison path has separate cache tests.
- Render layout: `OverlayRenderModel.elevationChartLayout`
- `smoothingEnabled` and `smoothingAmount` (0–1, default 0.85) control
  display-only filtering. Both render paths use the same smoothed samples.
- `chartWidth` and `chartHeight` default to 420 × 178 design units. The
  component declares a range of 8–8192 for each dimension. Keep the node
  frame and its drawing dimensions in sync so selection follows the card.
- Grid, axis line and labels have separate toggles. Marker settings control
  the dot, size multiplier, color, playhead line and value label.

## Presets

`stylePreset` offers Minimal (background off), Broadcast (default, editable
background) and Contrast (dark background at 96% opacity). Chart style,
progress mode, smoothing, fill, marker, axis and large metric controls are
separate parameters. The large metric has its own family, weight and size.

## Stats Bar

Stats Bar is not part of Elevation Chart. It is the standalone
`studio.stats-bar` component: up to four host-formatted metric slots, its own
background, dividers, corner radius and typography. Users place and scale it
independently of any chart, so the two no longer share a container, spacing or
geometry contract.

## First-Version Limits

- No bar, dot, step, or segmented chart modes.
- Dual Area is visually two-tone; climb/descent segment coloring is deferred.
- Remaining climb is not yet exposed as a stats metric.
