# Zone Edge Bar Overlay

Last updated: 2026-12-13

## Module Goal

Zone Edge Bar is a thin, independent physiology-zone overlay for showing the current heart-rate or pace zone without occupying the main video composition.

It reuses the visual language of the Interval HUD Bar zone bottom bar: segmented HR-zone palette, active-zone emphasis, current-value marker, and optional threshold `T` marker.

## Data Source

Zone Edge Bar reads the same global Project Settings physiology data as Interval HUD Bar:

- `HeartRateZonePreferences.currentSnapshot()`
- visible HR/pace zone ranges
- `Threshold HR`
- `Threshold Pace`
- current `ActivityTimeline.heartRate(at:)`
- current `ActivityTimeline.pace(at:)`

Pace values of `0` or invalid values do not render a current-value marker. Threshold pace remains visible when configured and inside a pace zone.

## Placement and rendering

The [bundled component](../../Sources/RunningOverlay/Resources/Components/zone-edge-bar.json)
uses the shared position and scale controls. Choose horizontal or vertical
orientation and a marker side. Edge pinning belongs to the old native model.
For a bar along the left edge, position it manually and choose trailing
markers. Use leading markers at the right edge.

Skia preview and export draw the resolved `segmentedBar`. The native
`ZoneEdgeBarSkiaRenderer` supplies a comparison image in tests. The host
provides the current and threshold zones, their colors and formatted values.

## Declarative Component Port

`studio.zone-edge-bar` composes the same bar from `zone.heartRate*` and
`zone.pace*` signals and the generic `segmentedBar` node. It ships 24 generated
Inspector parameters covering metric, orientation, marker side, geometry,
active-zone emphasis, border, glow, markers and marker typography.

The port extended `segmentedBar` with the primitives this module needs:

- `orientation`: vertical bars run Z1 from the bottom edge upward.
- Marker `layout`: `inline` keeps the interval HUD treatment; `outside` draws
  the zone edge callout and threshold tick wholly outside the bar.
- Marker `position`: four-way `above`/`below`/`leading`/`trailing`.
- Marker `scale`: the native `markerSizeScale` and
  `thresholdMarkerSizeScale` multipliers, clamped to 0.1...4.

## Regression checks

`OverlayComponentZoneEdgeBarParityTests` compares the component with the
native renderer at a matched bar position. Cases cover HR, pace, vertical
and horizontal layouts, scale, border, glow and marker options. The edge
cases supply a position explicitly. They do not imply automatic pinning.

The vertical current marker uses an 84-pixel allowance for its value pill.
Check the visible text on both sides of the bar when changing margins.
A correct bar frame alone cannot establish that the entire pill is visible.

### Known baseline failure at `090447b`

With a vertical bar and the current value enabled, the value pill can be
clipped. The vertical free, left-edge and right-edge cases each differ from
the native reference by 538 pixels on the 1280 × 720 test canvas. The
maximum channel delta is 255 against a limit of 80. Preserve the threshold
when fixing the bounds. The horizontal default should keep its compact frame.

To reproduce with the [Skia SDK](../development/skia-sdk.md), run
`./scripts/test.sh OverlayComponentZoneEdgeBarParityTests`. For a standalone
PNG, use the [component rendering example](../development/component-development.md#try-a-component-locally)
with `zone-edge-bar.json` and pass the following JSON file via `--component-params`.

```json
{
  "orientation": "vertical", "markerSide": "trailing",
  "markerEnabled": true, "markerShowsValue": true, "glowEnabled": false,
  "length": 360, "fontSize": 12, "thickness": 10
}
```

## Out Of Scope For V1

- Custom per-overlay zone palettes.
- Multiple threshold markers.
- Target workout zones from structured workouts.
- Animated marker transitions.
