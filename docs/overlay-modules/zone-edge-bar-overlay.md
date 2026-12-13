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

### Vertical value bounds

The Skia renderer uses the original 84-pixel value allowance to position
the outside marker. If the measured arrow, spacing and text pill would
cross the bar, the renderer moves the callout outward until it fits.

The component reserves width for the gap, arrow and pill. The pill budget
is at least 84 pixels and scales with the configured font size, using five
em for heart rate and eight em for pace plus 12 pixels of spacing and
padding. Fixed pixel distances are divided by `host.scale` to obtain design
units. The width stays stable as the reading changes.

The wider frame applies only to vertical bars with the current marker and
its value enabled. The glow margin stays at 24 design units and the normal
margin at 8. A trailing marker sits on the right. Other side values resolve
to the left for vertical bars, including the default when switching from
horizontal. The component stays anchored at its top left, so a leading
marker moves the bar right within the wider frame.

Run `./scripts/test.sh OverlayComponentZoneEdgeBar` with the
[Skia SDK](../development/skia-sdk.md) to compare both sides, pace, half
scale, hidden values and 48-point pace text. For a standalone PNG, use the
[component rendering example](../development/component-development.md#try-a-component-locally)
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
