# Documentation Index

This page routes contributors and AI agents to the smallest relevant document
set. Current requirements and architecture take precedence over historical
entries in `project-log.md`.

## First Read

| Task | Read |
|---|---|
| Any code change | `AGENTS.md`, then this index |
| Contributor workflow | `docs/contributing.md`, `docs/testing.md` |
| Product behavior | `docs/requirements.md` |
| Architecture or subsystem boundaries | `docs/architecture.md`, relevant ADR |
| Implementation conventions | `docs/development.md`, then the relevant subsystem guide |
| Planned work | `docs/roadmap.md` |
| Component and template Marketplace | [Product plan](marketplace.md), [`ros.marketplace/1` protocol](marketplace/protocol.md), [proposed ADR 0020](adr/0020-marketplace-distribution.md) |
| Historical context | `docs/project-log.md` |

## Task Routing

| Change area | Primary documents |
|---|---|
| FIT/GPX parser or workout analysis | `docs/architecture.md#activity-data-fit-and-gpx`, `docs/testing.md` |
| Media import and alignment | `docs/architecture.md#media-import`, `docs/architecture.md#alignment-engine` |
| Timeline behavior | `docs/architecture.md#timeline`, `docs/design/panels/timeline/` |
| Numeric overlays | `docs/adr/0014-remove-native-numeric-overlays.md`, `docs/overlay-components/` (`studio.numeric`), `docs/requirements.md` |
| Ported visual overlays | `docs/adr/0015-remove-native-visual-overlays.md`, `docs/overlay-components/`, matching module doc under `docs/overlay-modules/` |
| Featured overlays | `docs/overlay-modules/README.md`, matching module and design directory |
| Trace a component from Inspector to pixels | [Component runtime](development/component-runtime.md) |
| Add a preset, parameter, definition or node | [Component development](development/component-development.md) |
| Reproduce the synthetic export baseline | [Performance](development/performance.md) |
| Overlay component format | `docs/adr/0013-declarative-overlay-components.md`, `docs/adr/0014-remove-native-numeric-overlays.md`, `docs/adr/0015-remove-native-visual-overlays.md`, `docs/overlay-components/` |
| AI component authoring (MCP server, drafts) | `docs/adr/0016-ai-component-authoring-mcp.md`, `docs/overlay-components/authoring.md` |
| Preview | `docs/architecture.md#preview`, `docs/design/panels/preview/` |
| Skia SDK or GPU backend experiments | `docs/development/skia-sdk.md`, `docs/adr/0010-skia-ganesh-metal-renderer.md` |
| Native FCP/Resolve plugins | `docs/development/native-editor-plugins.md`, `docs/adr/0018-native-editor-plugin-contracts.md` |
| FxPlug diagnostic build and source-sharing boundary | `docs/adr/0019-fxplug-diagnostic-carrier.md`, `scripts/build-fxplug-spike.py` |
| Export or performance | `docs/architecture.md#export`, `docs/export-performance.md` |
| Editor integration, render jobs, editor packages | `docs/adr/0017-render-jobs-and-editor-packages.md`, `docs/development/export.md#render-jobs-and-editor-packages` |
| Project persistence or undo | `docs/architecture.md`, `docs/development/persistence.md` |
| UI design system | `docs/design/README.md`, `docs/design/system/` |
| Fixtures and snapshots | `docs/testing.md` |
| Security and privacy | `docs/security.md` |
| User data and network behavior | `PRIVACY.md` |
| Mac App Store packaging and submission | `docs/development/release.md`, `docs/app-store-readiness.md` |
| App Store marketing screenshots | `docs/app-store-screenshot-template.md` |
| Maintainer and support policy | `MAINTAINERS.md`, `SUPPORT.md` |
| Project licensing and trademarks | `LICENSE`, `TRADEMARKS.md` |
| Asset and dependency licensing | `docs/assets-and-licenses.md` |
| Publication readiness | `docs/open-source-readiness.md` |
| Issue preparation | `docs/issue-labels.md`, GitHub issue templates |

## Decision Records

ADRs under `docs/adr/` document decisions that constrain future work. Add a
new ADR when changing a cross-cutting architectural choice, not for routine
implementation detail.

## Documentation Maintenance

- Update requirements when product behavior changes.
- Update architecture when responsibilities or data flow change.
- Update module/design docs when controls or rendering behavior change.
- Update testing documentation when fixture or validation workflows change.
- Add important completed work to the current monthly file linked from
  `docs/project-log.md`.
- Keep machine-specific paths, credentials, private data, and unsupported
  future claims out of current documentation.
