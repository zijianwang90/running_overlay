# Running Overlay Studio Development Guide

Last updated: 2026-12-13

The development guide is split by subsystem so contributors and AI agents can
load only the conventions relevant to their task.

## Guides

| Area | Document |
|---|---|
| Engineering principles, technology, modules, and core models | [Overview](development/overview.md) |
| App bootstrap, activity import, and media import | [App Bootstrap and Data Import](development/app-and-import.md) |
| Tracks, clips, timing edits, and timeline interaction | [Timeline](development/timeline.md) |
| Overlay models, preview rendering, fonts, icons, and weather | [Overlays and Preview](development/overlays-and-preview.md) |
| Component identity, sampling, resolution and drawing | [Component runtime](development/component-runtime.md) |
| Extend the component library or runtime | [Component development](development/component-development.md) |
| Reproduce the baseline and profile changes | [Performance](development/performance.md) |
| Project snapshots, templates, settings, and credentials | [Persistence](development/persistence.md) |
| Export pipeline, codecs, profiling, and benchmarks | [Export](development/export.md) |
| Optional Skia SDK builds and Ganesh/Graphite evaluation | [Skia SDK](development/skia-sdk.md) |
| Native editor plugin contracts and frame probes | [Native Editor Plugins](development/native-editor-plugins.md) |
| App Store packaging, sandboxing, signing, and privacy manifests | [Release](development/release.md) |
| Reliability, testing strategy, and documentation rules | [Quality](development/quality.md) |

## Reading Rules

- Start with [Overview](development/overview.md) for structural changes.
- Read only the subsystem guide affected by a focused implementation.
- Read `docs/architecture.md` before changing data flow or subsystem
  responsibilities.
- Read the matching `docs/overlay-modules/` and `docs/design/` files for
  overlay or UI work.
- Use `docs/project-log.md` only when historical implementation context is
  necessary.
