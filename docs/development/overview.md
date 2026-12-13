# Development Overview

## 1. Engineering Principles

- Build as a native macOS app.
- Keep timing and data models independent from UI pixel coordinates.
- Treat activity-file parsing, media metadata parsing, timeline alignment, overlay layout, and export rendering as separate subsystems.
- Prefer deterministic project files and serializable models early, even before the full UI is complete.
- Update documentation in the same step as product or implementation changes.
- Project mutations should be routed through `ProjectDocument` methods so undo/redo, persistence, and future validation can be handled consistently.

## 2. Technology

The app targets macOS 15 or newer with Swift 6, Swift Package Manager and a
generated Xcode project. SwiftUI hosts the editor with AppKit interaction
surfaces. AVFoundation handles media and encoding. Product builds draw
overlays through [Skia on Metal](skia-sdk.md). Projects use versioned JSON.

## 3. Source map

Under `Sources/RunningOverlay/`, follow the data across these directories.

| Area | Responsibility |
|---|---|
| `App`, `UI` | Entry points, commands, editor panels, timeline interaction and preview composition |
| `Project` | Document mutations, undo, project files, templates and settings |
| `FitData`, `MediaImport`, `Timeline` | FIT/GPX samples, video metadata, clip placement and alignment |
| `Components`, `Resources/Components` | Component runtime and shipped definitions |
| `Authoring`, `Resources/Authoring` | Drafts, MCP tools and the published authoring contract |
| `Overlay`, `Weather` | Element state, shared layout, formatting and host weather data |
| `Render`, `Export` | Drawing, Metal sessions, frame sampling, encoding and editor packages |

`Sources/CSkiaBridge` exposes Skia to Swift. `Sources/OverlayPluginCore`
contains the [native editor contracts](native-editor-plugins.md).

## 4. Core data models

`ProjectDocument` owns `ProjectSettings`, `ActivityTimeline`, media items,
`TimelineModel` and `OverlayLayout`. A clip describes when to use source
media. An activity record describes a sample on the activity axis. Keep the
[time domains](../architecture.md#4-timing-model) explicit at their boundary.

An `OverlayLayout` orders elements. Each `OverlayElement` carries position,
scale, opacity, visibility, lock state and style. A component element also
carries a definition reference and parameter overrides. The
[component runtime](component-runtime.md) computes its draw tree and bounds
at the requested sample time. See [Persistence](persistence.md) for the
separate project and template representations.
