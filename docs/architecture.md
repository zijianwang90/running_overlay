# Running Overlay Studio Architecture Notes

Last updated: 2026-12-13

## 1. Architecture Goal

The app should separate activity data, media timing, timeline editing, overlay design, preview playback, and export rendering so that UI work does not compromise timing accuracy.

## 2. High-Level Data Flow

```mermaid
flowchart LR
  ActivityFiles["FIT or GPX file"] --> ActivityRouter["Activity file parser"]
  ActivityRouter --> FitParser["FIT parser"]
  ActivityRouter --> GpxParser["GPX parser"]
  FitParser --> ActivityTimeline["Activity timeline"]
  GpxParser --> ActivityTimeline

  Videos["Video files"] --> MetadataReader["Media metadata reader"]
  MetadataReader --> MediaItems["Media pool items"]

  ActivityTimeline --> MatchActions["Explicit media match actions"]
  MediaItems --> MatchActions
  MatchActions --> Timeline["Timeline tracks and clips"]

  Pool["Overlay Pool or template"] --> Document["ProjectDocument"]
  Inspector["Generated Inspector"] --> Document
  Document --> Layout["Overlay layout and component instances"]
  Library["Bundled or embedded definitions"] --> Registry["Component registry"]
  Registry --> Resolver["Component resolver"]
  Layout --> Resolver
  ActivityTimeline --> Data["Activity data at sample time"]
  Data --> Resolver
  Resolver --> Renderer["Shared Skia drawing"]
  Timeline --> Preview["Preview compositor"]
  Renderer --> Preview
  Timeline --> Exporter["Export coordinator"]
  Renderer --> Exporter
  Exporter --> OverlayFiles["Transparent MOV overlay files"]
```



## 3. Subsystems

### Activity Data (FIT and GPX)

Responsibilities:

- Route supported activity files to the FIT or GPX parser by filename extension.
- Decode FIT records (message type 20), lap messages (message type 19), and timer start/stop events (message type 21).
- Decode timed GPX track points, coordinates, elevation, and common track-point
  extensions for heart rate, cadence, power, temperature, and speed.
- Derive GPX cumulative distance, pace, and grade from consecutive points
  within each track segment; preserve elapsed gaps while excluding spatial
  jumps between segments from distance.
- Preserve activity timestamps.
- Normalize metrics into app-level records: heart rate, cadence, pace, distance, elevation, power, calories, GPS coordinates, running dynamics (vertical oscillation, ground contact time, stride length, ground contact balance), temperature, grade.
- Parse FIT lap structure into `LapRecord` arrays and infer Normal vs Structured workout semantics. Structured subtypes such as interval, steady plan, and generic laps drive `LapRecord.kind` classification (warmup / active / rest / cooldown / unknown) without relying on a fixed absolute speed threshold. GPX import currently produces a normal activity without laps.
- Preserve the workout-structure analysis on `ActivityTimeline` so import UI, timeline drawing, Interval HUD Bar, and Interval Timeline consume the same lap semantics. User-facing overrides are limited to Normal / Structured; interval remains an internal structured subtype.
- Convert timer pauses into `ActivityAnnotatedSegment` entries that can color the FIT axis without compressing or shifting the real elapsed-time timeline.
- Provide time-based sampling and lap-based queries (`currentLap`, `lapElapsedTime`, `lapProgress`) for UI preview and export.

Non-responsibilities:

- UI formatting.
- Media alignment policy.
- Export rendering.

### Media Import

Responsibilities:

- Import video file references into the media pool.
- Read duration, creation time, timecode, and other useful metadata.
- Parse filename time patterns.
- Group clips by likely camera/source when possible.
- Track media-pool selection state, user-facing tag marks, and whether an item is ready for timestamp matching.

Non-responsibilities:

- Automatic timeline placement on import.
- Final timeline edit decisions.
- Overlay rendering.
- Shared overlay render layout generation for preview and export.

### Alignment Engine

Responsibilities:

- Map selected media items onto the activity timeline when the user explicitly requests matching.
- Record confidence and source of alignment.
- Support manual correction and camera-level offsets.

Important rule:

- Alignment output must be stored as time values. Timeline pixels are only a view.

### Timeline

Responsibilities:

- Own tracks, clips, playhead, zoom, selection, and edit commands.
- Convert time to screen coordinates for display.
- Provide a collapsed display-time mapping that can hide no-video gaps without changing stored project-time clip positions.
- Preserve clip timing with precision independent of zoom level.
- Expose clip timing edits as time-domain commands, including precise start and alignment-offset updates from the Inspector.

### Overlay

Responsibilities:

- Store overlay element type, position, scale, and style.
- Bind overlay elements to sampled activity data.
- Provide renderable overlay state for preview and export.
- Persist visibility and lock state. Hidden elements skip preview and export.
  Locking prevents canvas selection and dragging while preserving visibility.
- Provide addable overlay definitions to the left Overlay Pool; the right Inspector manages added overlays and edits selected overlay details.
- Provide reusable overlay layouts through Templates Pool. Applying a template replaces the current overlay layout through `ProjectDocument` so replacement is explicit and undoable.
- Support bundled authored built-in templates, starting with `Easy Run` loaded from `Resources/Templates/EasyRun.rotemplate`.

Current overlay element types:

| Category | Types |
|---|---|
| Created from Overlay Pool | `component` only. Metrics presets seed `studio.numeric`; Visuals tiles create the matching bundled `studio.*` component. |
| Removed without migration (dropped on load) | 21 numeric metric types (ADR 0014); runningGauge, intervalCountdown, intervalWorkSummary, decorSolidColor, decorIcon, decorText, distanceTimeline, elevationChart, intervalHUDBar, intervalTimeline, zoneEdgeBar, routeMap, weatherWidget (ADR 0015). The seven ported visual cases remain on `OverlayElementType` as render seeds for their host-drawn components. |

The [component runtime](development/component-runtime.md) resolves the
definition, instance overrides and sampled host data. The host owns activity
analysis, placement and whole-element effects. Components own composition
and parameter declarations. Host-drawn nodes reuse Swift layout and drawing
code, including elevation smoothing and route snapshot preparation.

### Overlay Renderer

Responsibilities:

- Measure component nodes in `OverlayComponentSkiaRenderer`. Host-drawn
  charts and maps use shared `OverlayRenderModel` layout helpers.
- Draw all supported elements through one `SkiaEasyRunRenderer` in
  `layout.elements` order. Preview and export call the same renderer.
- Export and plugin frame adapters now share `SkiaMetalRenderSession`, a
  persistent serial context accepting a borrowed full-frame Metal texture.
  The session completes GPU work and detaches the surface before returning.
  The local FxPlug diagnostic compiles these same sources without the editor
  shell; see [ADR 0019](adr/0019-fxplug-diagnostic-carrier.md) for its limits.
- Use Skia Metal as the product renderer for preview and export. A dual-backend
  m159 SDK defaults to Graphite; Ganesh remains a backend fallback/diagnostic
  selection behind the same `skb_*` C bridge. SDK-free builds are developer/CI
  builds, not the target product configuration. See ADR 0011.
- Preload route-map snapshots, weather icons, and route masks before drawing.
  Hosts call `preloadAssets` when layout, activity, canvas size, or available
  map snapshots change; the one-time auto-preload inside `draw` is a test
  safety net, not the preview display-link path.
- Keep preview and export pixel-equivalent within documented golden
  thresholds. Text anti-aliasing and shadow kernels differ from SwiftUI at the
  pixel level, so parity tests compare changed-pixel ratios and mean deltas.
- Release builds with Skia always select it for preview, MOV/PNG export and
  headless export. Debug builds can select `RUNNING_OVERLAY_RENDERER=swiftUI`
  and use the preview header toggle for visual comparisons. The SwiftUI oracle
  remains during migration; it is not a selectable product rendering engine.
  Skia exports draw directly into IOSurface-backed BGRA buffers and complete GPU
  work before append, preserving the shared writer, sampling, progress,
  cancellation and destination-access lifecycle. Missing Skia/Metal is an
  explicit error, with no per-overlay SwiftUI fallback.
- The independent legacy Core Graphics `OverlayFrameRenderer` has been
  deleted. SwiftUI comparison rendering remains on main for several more
  releases; the pre-cleanup state is archived on origin at
  `archive/swiftui-renderer-2026-11-04`. See
  [ADR 0012](adr/0012-staged-legacy-renderer-retirement.md) for the retirement policy.

### Preview

Responsibilities:

- Display the current timeline time.
- Show source video where available.
- Support transient media-pool source preview that temporarily overrides timeline preview without changing timeline state.
- In collapsed timeline mode, skip hidden empty playback regions and continue playback from the next visible video span.
- Fit the project-resolution canvas into the available preview region.
- Composite editable overlay elements over that fitted canvas.
- Map overlay normalized positions, drag deltas, guides, and preview scale from the fitted canvas rather than the outer preview container.

Drag rendering contract:

- During an overlay element drag, position is tracked in local `@State` (`liveDragPosition`) inside `PreviewCanvasView` and not written to `ProjectDocument` until `onEnded`. This keeps `@Published overlayLayout` stable during the gesture, preventing cascading re-renders across all document observers.
- Each overlay element is wrapped in `OverlayElementContent`, a private `Equatable` view. SwiftUI uses `.equatable()` to skip `body` re-execution for elements whose inputs (`element`, `canvasSize`, `sampleTime`, `isSelected`) have not changed, avoiding redundant layout model computations for non-dragged elements.

### Export

Responsibilities:

- For each timeline clip, render a transparent MOV overlay clip matching that clip's activity start/end.
- Reuse the shared overlay frame renderer for MOV frames and PNG calibration frames.
- Apply project resolution, frame rate, and bitrate.
- Report progress and failures.
- Run declarative `OverlayRenderJob`s (`--render-job`) and write Export for
  Editor packages (alpha movies, `manifest.json`, FCPXML) through
  `OverlayRenderService`. That service drives the same exporter and keeps a
  content-addressed span cache (ADR 0017).

## 4. Timing Model

`OverlayPluginCore` is an independently buildable library for versioned,
self-contained activity/template transport and rational media-source anchors.
It has no app/UI/editor SDK dependencies. Studio resolves domain models and
its developer frame probe calls the existing Skia PNG path; rendering has not
yet been extracted from the app. Source-following Effect time is distinct
from project/template time. See [ADR 0018](adr/0018-native-editor-plugin-contracts.md)
and the [native-plugin guide](development/native-editor-plugins.md) for limits
and remaining host gates. No installable native effect ships in this slice.

The app has multiple time domains:

- Real timestamp: wall-clock time from FIT/GPX records or media metadata.
- Activity elapsed time: offset from activity start.
- Media source time: time inside a video file.
- Project timeline time: editable time used for video clips; it may be negative relative to FIT elapsed time.
- Activity axis time: activity elapsed time represented by the Activity layer
  inside the project timeline (the internal compatibility field remains
  `fitStartTime`).
- Activity annotation segment time: elapsed-time ranges, such as timer-paused spans, drawn on the FIT axis while preserving the same project-time mapping.
- Render frame time: frame-indexed time during export.

Conversions must be explicit:

- Real timestamp to activity elapsed time.
- Media metadata timestamp to project timeline placement.
- Project timeline time to activity elapsed time through `TimelineModel.fitStartTime`.
- Project timeline time to media source time.
- Timeline time to sampled activity record.
- Render frame index to timeline time.

## 5. Project Files

Projects persist as single-file `.roproj` documents (see ADR 0006). The file
is the versioned JSON encoding of `ProjectPerformanceSnapshot`, the same
schema used by Debug snapshots and the headless export benchmark:

- Project settings and the workout structure selection.
- The parsed activity timeline (the source FIT/GPX file is not needed to
  reopen a project).
- Media items with file URLs, extracted metadata, folder membership, match
  status, and a bookmark per file.
- Timeline tracks and clip placements.
- Overlay elements and styles.
- User asset references (asset files live in the local asset store).

`ProjectDocument` owns the file association (`projectFileURL`), the
unsaved-changes flag, the Open Recent list, and the security-scoped resources
opened for the current project. The app keeps one editor window; there is no
`NSDocument`. `RunningOverlayAppDelegate` routes quitting (including closing
the only window) through the unsaved-changes prompt and opens `.roproj` files
handed over by Finder.

Export presets are not persisted yet.

## 6. Known Technical Risks

- FIT parsing edge cases, including pauses, missing records, device time drift, and timezone behavior.
- GPX edge cases, including missing timestamps, sparse tracks, segment breaks,
  and vendor-specific extension names.
- Video metadata inconsistency across cameras and phones.
- Transparent MOV export codec support and alpha-channel correctness.
- Timeline performance for long activities and high zoom levels.
- Maintaining frame-accurate export while using user-friendly timeline interactions.
