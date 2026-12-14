# Running Overlay Studio Roadmap

Last updated: 2026-12-13

## Component and template Marketplace

M1 is implemented offline; see the [`ros.marketplace/1` protocol](marketplace/protocol.md).
Hosting setup is [pending](marketplace/reference-catalog/PUBLISHING.md#pending-external-setup).
These milestones belong to the [Marketplace plan](marketplace.md) and are
independent of the app and component engine milestone numbers.

| Milestone | Deliverable |
|---|---|
| M1 | Versioned manifests, extensible activity taxonomy, reproducible catalog generation and GitHub repository layout |
| M2 | Local library, pinned versions, dependency resolution and atomic installation |
| M3 | Browse, filter, preview and install components |
| M4 | Install a template with its components in one action and apply it offline |
| M5 | Guided submissions, optional public design prompts and AI remix attribution |
| M6 | Additional activity data, units and compatibility checks across sports |

[ADR 0020](adr/0020-marketplace-distribution.md) (accepted) preserves local
rendering. M1–M4 are implemented: the in-app Marketplace window browses and
installs components and templates from the trusted catalog and applies
templates offline, alongside explicit file imports; draft reload is isolated
from same-id installed components. M5 is implemented: the app prepares
validated, privacy-reviewed submission packages locally, duplicates and
remixes installed components with attribution, shows published prompts and
JSON, and links each listing to the content repository's report form, whose
review and delisting procedures are documented. M6 has started: speed,
vertical speed, course and sport signals with host formatting and per-listing
missing-data hints (M6a), and sport-aware cadence with cycling rpm (M6b).
Other sports' data is added as community designs need it.

## Native Editor Integration (2026-11-05)

Status: in progress on the local plugin branch; no production native effect
ships yet.

Layers 0/1, shared data/time contracts, the Skia frame probe and a locally
registered FCP/Motion diagnostic are implemented. Normal-speed source
following, parameter persistence, restart and ProRes export have been verified.
Next: extract the shared rendering target, implement portable file selection and
offline resources, then expand real editing, retiming, color/alpha and
distribution acceptance. Resolve follows FCP; Premiere is deferred and CapCut
retains alpha-movie interchange. See the
[development gates](development/native-editor-plugins.md).

## Milestone 0: Documentation Bootstrap

Status: completed

- Product requirements.
- Development guide.
- Architecture notes.
- Project log.
- Initial ADR.

## Milestone 1: App Skeleton

Status: completed

- Native macOS project.
- Main editor layout.
- Project settings UI.
- Placeholder timeline.
- Placeholder preview and parameter panel.

## Milestone 2: Activity Timeline

Status: in progress

- FIT and GPX import.
- Activity timeline model.
- Timeline ruler.
- Ruler hover data.

Completed so far:

- Native `.fit` file picker.
- Native `.gpx` file picker and timed-track parser with common telemetry extensions.
- First-pass FIT parser for standard record/session messages.
- Activity timeline population from parsed FIT data.
- Full-width timeline ruler hover with elapsed time, real-world time, and distance.
- Extended FIT record parsing for running dynamics: vertical oscillation, ground contact time, stride length, ground contact balance, temperature, grade.
- Full lap data parsing (FIT message type 19): lap index, start/end elapsed time, distance, pace, heart rate, cadence, power, ascent, kind (warmup/active/rest/cooldown classification).
- `ActivityTimeline` lap query methods: `currentLap(at:)`, `lapElapsedTime(at:)`, `lapProgress(at:byDistance:)`.

## Milestone 3: Video Import And Placement

Status: completed

- Batch video import.
- Metadata extraction.
- Automatic timeline placement.
- Manual placement fallback.

Completed so far:

- Native multi-select video import.
- AVFoundation duration and creation-date metadata read.
- Filename timestamp parsing for common date patterns.
- Media browser refresh with alignment status.
- Finder-to-media-browser video drop import.
- First-pass automatic placement onto timeline tracks.
- Manual drag from media browser to timeline.
- Default empty timeline drop track when no clips are aligned.

Remaining future improvements:

- Timecode metadata.
- More robust camera grouping and alignment confidence.

## Milestone 4: Timeline Editing

Status: completed for first-pass AppKit editing

- Multi-track timeline.
- Clip selection and movement.
- Timeline zoom.
- Keyboard shortcuts.
- Clip offset panel.

Completed so far:

- Clip selection.
- Direct horizontal dragging of existing timeline clips.
- Delete selected timeline clips.
- Highlight media drop target layers and expose one new layer target during drag.
- Inspector-based clip offset adjustment.
- Apply selected offset to all clips in the current timeline layer.
- AppKit self-drawing timeline surface for smoother interaction.
- Distinct label column and lane area in the timeline.
- DaVinci-style full-height playhead with a large ruler head.
- Collapsed timeline mode that hides no-video gaps and skips hidden gaps during playback.
- Collapse-mode clip drag lock and joined splice-style clip/FIT block borders.
- Icon-only collapse/expand control and fully empty initial timeline state.
- Clip title truncation inside clip blocks.
- Trackpad pinch zoom on the timeline canvas.
- Duration-accurate clip widths in fit view and zoomed views.
- Left/right arrow one-frame playhead stepping based on project frame rate.

Remaining future improvements:

- Track management.
- Snapping and trimming.

## Milestone 5: Overlay Designer

The [component library](overlay-components/README.md) now supplies all
addable overlays. Metrics presets share `studio.numeric`. Visuals and Basics
use bundled definitions. Imported and duplicated definitions travel with
projects. The generated Inspector edits instances, and preview and export
share the Skia drawing path. Running Gauge is an authoring example.

The [runtime guide](development/component-runtime.md) explains the remaining
native render models. Use the [synthetic export](development/performance.md)
to check performance during cleanup.

Pending:

- Broaden reusable `OverlayIconSlot` controls beyond Distance Timeline to other overlay modules that need custom icons.
- Full SVG path/paint coverage, raster image persistence, and video-loop support for icon slots.
- Fine-grained Distance Timeline fade masks that affect background/track layers without lowering primary text opacity.
- Overlay positioning precision tools.

## Milestone 5.1: Overlay Templates

Status: in progress

- Define versioned overlay template schema.
- Convert current overlay layout to a reusable template.
- Save named templates to a local user template library.
- Apply a template to the current overlay layout.
- Delete local templates.
- Import/export standalone template files.

Completed so far:

- Versioned Codable template schema.
- Local JSON template library under Application Support.
- Save current overlay layout as a named template.
- Initial apply/delete templates from Project Settings, now superseded by Templates Pool.
- Undo support when applying a template.
- Standalone `.rotemplate` import/export.
- Template management moved from Project Settings into the left `Templates` Pool.
- Built-in templates: `Easy Run`, `Interval Workout`, and `Race`.
- `Easy Run` now loads from the bundled `EasyRun.rotemplate` resource; `Interval Workout` and `Race` load from bundled `IntervalWorkout.rotemplate` and `Race.rotemplate` resources.
- Confirmation before any template replaces the current overlay layout.
- Compact user-template row context actions for rename, duplicate, export, and delete.

Pending:

- Template conflict handling and migration strategy for future schema versions.

Non-goals:

- Full project save/load.
- Saving FIT, video, timeline, or playhead state in templates.

## Milestone 5.2: Featured Overlay Modules

Status: in progress

- Route Map Overlay as a highlighted visual module.
- Dedicated module documentation for high-impact overlays that need custom data, rendering, caching, and service integration.

Completed so far:

- Added a dedicated `docs/overlay-modules/` documentation area.
- Drafted the Route Map Overlay design, including styles, GPS data needs, map API options, rendering architecture, caching, privacy, template behavior, and implementation phases.
- Extended FIT parsing and activity records with GPS latitude/longitude.
- Added the Route Map overlay type with independent map background, route color mode, and Glow controls.
- Added preview/export route rendering with start, finish, and current-position markers.
- Added MapKit snapshot provider scaffolding and preview-time MapKit snapshot loading for enabled map backgrounds.
- Retired the early Lap List overlay module in favor of the Interval HUD Bar direction — see `docs/overlay-modules/retired-lap-overlays.md` and `docs/overlay-modules/interval-hud-bar-overlay.md`.

Pending:

- Add persistent map snapshot caching for export.
- Add user-provided custom map API/Mapbox endpoint settings.
- Add route simplification and richer metric-based gradient coloring.

## Milestone 5.5: Real Preview

Status: in progress

- Show source video at the current playhead.
- Keep overlays visible above video.
- Sync video preview with project playhead during playback.

Completed so far:

- AVPlayerLayer-backed preview.
- First matching timeline clip is shown at the playhead.
- Source time is calculated from clip effective start.
- AVPlayer drives project playhead during video playback.
- Preview track selection and per-track preview disable toggles.

Pending:

- More robust clip-boundary handoff.

## Milestone 6: Transparent Overlay Export

Status: in progress

- Export dialog.
- Transparent MOV render pipeline.
- Batch segment export.
- Use project Layer Data FPS during render-time data sampling.
- Filename generation.

Completed so far:

- First-pass H.265 with alpha MOV writer.
- ProRes 4444 export option.
- Per-timeline-clip export, including overlapping clips.
- Full activity overlay export.
- Project resolution, frame rate, bitrate, and Layer Data FPS applied.
- Toolbar export progress control with click-open popover and per-output progress rows.
- Export cancellation from the progress popover.
- PixelBufferPool and text layout caching in export renderer.

Pending:

- Export visual parity tests.
- Codec fallback.

## Milestone 7: Persistence And Reliability

Status: not started

- Project save/load.
- Error handling.
- Test fixtures.
- Export verification.

## Milestone 8: Mac App Store Readiness

Status: in progress

- Prepare a sandboxed, signed macOS app bundle for first Mac App Store submission.
- Add bundle metadata, entitlements, privacy manifest, release configuration, and
  App Store readiness documentation.
- Preserve the SwiftPM development workflow while adding a release packaging
  path.

Completed so far:

- Created the `codex/app-store-readiness` branch in a sibling worktree.
- Integrated the App Store readiness work into `main` alongside the
  source-available repository structure and Keychain-based OpenWeather
  credentials.
- Added App Store bundle metadata, sandbox entitlements, privacy manifest, asset
  catalog placeholders, and release xcconfig.
- Added local validation, app bundle packaging, and archive-shape scripts.
- Added `docs/app-store-readiness.md` to track metadata, privacy, and release
  blockers.
- Selected `io.github.zijianwang90.runningoverlay` as the release Bundle ID and
  aligned the Keychain service under the same identifier namespace.
- Added a native Xcode macOS Application target and shared scheme that produce
  a standard universal `.xcarchive` with the sandbox, privacy manifest,
  resources, and legal notices.
- Added the production Running Overlay Studio icon in every required macOS AppIcon
  slot.

Pending:

- Register the selected bundle id and fill the team/signing values after Apple
  Developer Program membership activation.
- Prepare App Store screenshots.
- Complete sandbox, privacy report, and App Store Connect validation.
