# Component and template Marketplace

**M1 implemented offline · M2 local library implemented offline · M3 in-app browser implemented · M4 template installation implemented · 2026-12-13** · [`ros.marketplace/1` protocol](marketplace/protocol.md)
· [M1 handoff](#m1-implementation-handoff) · [Roadmap](roadmap.md)
· [ADR 0020](adr/0020-marketplace-distribution.md)

A creator can share a single instrument or an entire overlay layout. Someone
else can install the layout with all its dependencies, adapt it to another
activity, and share a credited remix. Authors decide whether to publish the
design prompt. The first release uses a curated, free catalog with no app
account, payment service or upload of personal activity data.

The initial release scope in [requirements](requirements.md) and the current
[component specification](overlay-components/spec-v0.1.md) remain in effect.
This plan describes future work. Marketplace metadata lives outside both
`ros.component/0.1` and the local `.rotemplate` format.

## Product experience

The Marketplace is a native module of the app, not a website. Users browse,
preview and install inside a Marketplace window. The
[content repository](https://github.com/zijianwang90/running-overlay-marketplace)
and its GitHub Pages origin only serve the static index, thumbnails and
release files that the app downloads; they have no browsing pages, and users
never need to visit them.

Open a shared Marketplace window from either the Overlay Pool or Templates
Pool. Discover highlights curated collections and recent releases. Components
and Templates share search, activity, metric, style, aspect ratio, placement,
theme, public prompt and compatibility filters. My Library shows installed
versions and available updates. Creator pages and collections can follow the
basic browser.

| Listing | Detail view | Primary action |
|---|---|---|
| Component | Thumbnail, full preview, creator, license, version history, required and optional data, JSON, optional prompt, templates using it | Install in the cross-project library, then add an instance to the canvas |
| Template | Whole layout, reference resolution, aspect ratio, creator, license, optional prompt, component list, download size and compatibility | Install all dependencies, then preview and confirm layout replacement |

Start with compact static thumbnails. Offer a live preview using synthetic
activity and weather data, then an explicit local preview with the current
activity. Use the shared renderer. No preview should trigger a weather or map
request on behalf of a listing. Keep personal media, GPS and activity data on
the Mac. Search and compatibility checks run locally.

## Activities and compatibility

Treat activities as **many-to-many discovery tags**. A remotely published
taxonomy maps stable string IDs to display names, aliases and optional groups.
An altitude gauge might appear under trail running, cycling, hiking and
aviation. A triathlon layout can also appear under open-water swimming,
cycling and running. Include general-purpose items and allow the community to
propose completely new activities, including sailing, rowing, skiing,
motorsport and flight. Avoid a fixed Swift sport enum or a running fallback.

Catalog authors add new IDs through review. Older clients display an
unrecognized ID using the catalog label or a readable fallback. Missing local
knowledge of a sport never prevents installation. A listing's actual data
needs and package compatibility determine whether it can run.

| Check | Outcome shown to the user |
|---|---|
| App or component protocol lacks a required capability | Explain the unsupported requirement and show an update option when available |
| Compatible app, no activity loaded | Offer the synthetic preview and defer activity matching |
| Current file lacks a required signal | Identify the missing data before use |
| Only optional signals are missing | Show partial compatibility and describe the fallback |
| All declared signals available | Include in Works with My Activity |

Evaluate requirements for the selected configuration. Combine the needs of
all active template elements, with required taking precedence over optional.
Distinguish a missing stream from a gap at one sample. A tag alone never
promises a sensor, file parser or unit.

## M1 implementation handoff

**Status** — Implemented offline: the [protocol](marketplace/protocol.md),
JSON Schemas, `--marketplace-*` commands, the
[reference catalog](marketplace/reference-catalog/README.md) with its golden
index, the content repository guide, PR checklist and workflows. Repository
owner, serving origin, release permissions and a hosted staging publish are
still [pending](marketplace/reference-catalog/PUBLISHING.md#pending-external-setup).
M1 decisions: release hashes cover sorted per-file hashes instead of an
archive; the validator is the app binary so it reuses the component loader
and template decoder; data requirements must cover every directly bound
signal; templates may not embed user assets yet.

**Goal** — From a local directory of reviewed contributions, generate a
deterministic static catalog containing a component and a template that uses
it. A reviewer must be able to add an unfamiliar activity and rebuild the
catalog without editing Swift or contacting GitHub.

Start with the [component format](overlay-components/spec-v0.1.md),
[component runtime](development/component-runtime.md) and
[template model](../Sources/RunningOverlay/Overlay/OverlayTemplate.swift).
Use component definition IDs in dependencies. A preset such as the Heart
Rate tile refers to `studio.numeric` with parameters. Its tile ID is only
a shortcut in the editor.

### Deliverables

1. Define the `ros.marketplace/1` listing, activity taxonomy and generated
   index contracts. Document their JSON Schemas, version policy, examples
   and validation errors. Keep the protocol and a small offline reference
   catalog in this repository so later client work can test against them.
2. Provide a reproducible catalog validator and generator with documented
   repository commands, fixture provenance and CI coverage. Run existing
   component validation on actual payloads. Reuse the current template
   decoder or test against it. No parallel rendering language is needed.
3. Prepare the separate GitHub content repository layout, contributor guide,
   PR checklist and validation/publication workflow. Use a local copy of the
   layout for development. Establish the repository owner, trusted serving
   origin and release permissions with the maintainer before publishing.
   Record any external setup still pending separately from offline validation.
4. Produce a static index, taxonomy and versioned artifacts ready for a
   staging publish. Document how to rebuild, compare with the previous
   release, publish assets before switching the index, and restore a previous
   index. Verify a hosted release separately when a destination is configured.

Suggested content repository layout (`running-overlay-marketplace` is a
working name). Keep released manifests beside the bytes they describe.

```text
catalog/
  activities.json
  featured.json
  index.json                         generated
components/<creator>/<slug>/<version>/
  manifest.json
  component.json
  assets/                            optional
  thumbnail.png
  preview.png                        optional
  prompt.md                          optional
  LICENSE
templates/<creator>/<slug>/<version>/
  manifest.json
  layout.rotemplate
  thumbnail.png
  LICENSE
schemas/
.github/workflows/
```

Use GitHub PRs for curation, Actions for validation and packaging, Pages for
the index and thumbnails, and versioned release assets for larger downloads.
Keep hosting details out of listing identities. The index should support
local search and lazy thumbnail loading without enumerating repository files
or requiring a GitHub token. Publish only from reviewed revisions. Run
untrusted PR validation without publishing credentials.

### Contract checklist

| Area | Information M1 must define |
|---|---|
| Identity | Schema, listing type, stable namespaced ID, exact semantic version, creator identity and display name. Reserve `studio.*` for bundled definitions. Keep template listing IDs independent of local template UUIDs. |
| Discovery | Name, description, activity IDs, tags, filters, optional collection references, thumbnail and optional larger preview. Define a deterministic sort order. |
| Rights and provenance | SPDX license, asset credits and redistribution rights, optional public prompt with reuse terms, optional original listing ID and version for a remix. |
| Compatibility | Minimum app version, applicable component spec or template schema, required and optional signal IDs. Keep activities separate from supported host capabilities. |
| Artifact | Safe relative path, byte count and SHA-256 of the exact release payload including assets. Specify the hash encoding. Keep the existing canonical component JSON digest separate. |
| Dependencies | Each template lists every distinct component reference, its source and exact identity. Community entries pin a version and artifact hash. Include the required bundled version or identify the embedded payload. |

The following fragment illustrates metadata for an open-water and triathlon
template. It omits release fields and uses a placeholder hash. M1 must supply
complete, schema-valid examples with computed hashes.

```json
{
  "schema": "ros.marketplace/1",
  "type": "template",
  "id": "community.example.open-water",
  "version": "1.0.0",
  "activities": ["open-water-swimming", "triathlon"],
  "dataRequirements": {
    "required": ["activity.elapsed"],
    "optional": ["activity.heartRate"]
  },
  "dependencies": [
    {
      "source": "marketplace",
      "id": "community.example.elapsed-card",
      "version": "1.0.0",
      "sha256": "<artifact hash>"
    }
  ]
}
```

Generate dependencies from the authored template's component references.
Match identity and assets against the reviewed catalog. Require an explicit
choice for an unpublished component. Preserve licensed embedded components
and reject unresolved or ambiguous matches. For distribution, document how
to locate each dependency's instances and reconstruct a valid local template
without losing parameters, styles, placement or repeated instances. Keep any
compact transport representation separate from standalone template exports.

### M1 acceptance tests

- [ ] Build the catalog twice from identical inputs in different directory
  orders. Compare output bytes, including generated hashes. Avoid local paths,
  wall-clock timestamps and nondeterministic archive metadata.
- [ ] Cover a synthetic component with an image, a reusable template with
  repeated instances, a bundled component and an authorized embedded component.
  Include listings with and without an explicitly public prompt.
- [ ] Add a new activity through taxonomy data alone. Verify one listing can
  appear under several activities. Catch taxonomy typos during publication
  and exercise the client fallback for an unfamiliar ID.
- [ ] Reject malformed manifests, duplicate releases, reserved community IDs,
  unsupported schema versions, unsafe paths, missing resources, undeclared
  licenses and mismatched sizes or hashes. Diagnose the listing and field.
- [ ] Reject a changed release under the same ID and version, including an
  image-only change. Compare against a previous release fixture. Allow a new
  version alongside its predecessor.
- [ ] Detect missing, conflicting or extra template dependencies and mismatches
  between the manifest and layout. Verify the generated inventory against
  the original instances without a live download.
- [ ] Document the generator and focused test invocation. Run the repository
  checks in [testing](testing.md) and the Markdown link check. Tests use
  synthetic or explicitly licensed inputs and need no network or credentials.

**Outside M1** — App network access, installer and library writes, project
migrations, browser UI, automatic updates, live AI integration, new activity
parsers and new renderer signals belong to later work. M1 defines the
dependency contract. M2 resolves it locally and M4 connects it to template
installation.

## M2 through M4 delivery

### M2 — Local library and installer

**Status** — Implemented offline: `MarketplaceLibrary` and
`MarketplaceInstaller` in `Sources/RunningOverlay/Marketplace/`, the
`--marketplace-install`, `--marketplace-uninstall` and `--marketplace-list`
commands, and `MarketplaceLibraryTests`. Packages come from a local catalog
directory; the HTTPS source for the trusted origin, the network entitlement
and the privacy and security updates ship with M3 (ADR 0020 decision 7).
Decisions: the library mirrors the catalog layout under
`Application Support/RunningOverlay/Marketplace/Library/` so the M1 release
validator re-checks installs unchanged; `library.json` records explicit
installs and template dependencies; an update installs the newer version
beside the old one; uninstall keeps components an installed template still
needs. Installed components resolve as `source: imported` references with
a `distribution` record, and installed templates materialize with that
record on their marketplace instances. Applying them to a project is M4.

```sh
RunningOverlay --marketplace-install community.example.open-water@1.0.0 \
  --marketplace-catalog docs/marketplace/reference-catalog [--marketplace-library <dir>]
RunningOverlay --marketplace-list [--marketplace-library <dir>]
RunningOverlay --marketplace-uninstall community.example.open-water@1.0.0 [--marketplace-library <dir>]
```

Keep installed components in a cross-project library separate from bundled
presets, project definitions and AI drafts. Support side-by-side versions,
explicit updates and uninstall. Reuse validated packages by exact identity.
Same-ID draft changes never replace installed instances, including after
reopening a saved project: draft reload follows an explicit draft link
([ADR 0020](adr/0020-marketplace-distribution.md) decision 6).

| Dependency source | Resolution |
|---|---|
| Bundled | Check the shipped definition using the existing ID and version rules. No download. |
| Marketplace | Reuse the pinned package or fetch that exact version and verify the release hash and component identity. |
| Embedded | Validate included definitions, assets and redistribution permission. No separate public listing is required. |

Build an install plan before any writes. Stage and validate all required
packages under bounded download, extraction and image limits. Reject scripts,
arbitrary URLs, traversal and invalid references. On failure or cancellation,
leave the prior library intact and make retry possible. Keep shared dependencies
available to installed templates. Installation never edits the open project.

### M3 — Component browser

**Status** — Implemented: the Marketplace window (Window ▸ Marketplace,
⇧⌘M, or Browse Marketplace in the component pool) with Discover, Components
and My Library, search, activity and tag filters, version details, install,
uninstall, updates and Add to Project (one undo point through
`ProjectDocument`). The app fetches the catalog from the trusted GitHub Pages
origin only when the window opens or the user refreshes or installs
(`MarketplaceRemote`), verifies every file against the index, and caches the
last verified catalog and preview images under
`Application Support/RunningOverlay/Marketplace/Cache/`. Offline, the cached
catalog stays browsable with its save date and installs explain why they are
unavailable. Activity-based compatibility ("works with my activity") is
deferred. Logic lives in
`MarketplaceBrowser`, state in `MarketplaceStore`; tests are
`MarketplaceBrowserTests`.

Implement Discover, Components and My Library, local filters, previews,
version details and explicit installation. Cache the last verified directory
for offline browsing. Explain unavailable downloads. Keep existing local file
imports usable without Marketplace access.

### M4 — Template installation

**Status** — Implemented: a Templates section; the template detail lists
every component as bundled, embedded, installed, download (with size) or not
in the catalog (`MarketplaceBrowser.inventory`), with the total download
size. **Install All…** confirms the whole set once and installs through the
M2 installer, which reuses installed components with the pinned hash. An
installed template offers **Apply to Project** (asks first when the layout
is not empty; one undo point) and **Add to My Templates**. Both materialize
the template into the user's templates through
`ProjectDocument.addMarketplaceOverlayTemplate`, which keeps the file-import
name and UUID conflict rules and does not duplicate an unchanged release.
The saved copy embeds every definition, so it applies offline after
uninstall or delisting. Tests: `MarketplaceBrowserTests`.

Show the user which packages are bundled, installed, embedded or missing,
the exact versions and total download size. One **Install All** confirmation
authorizes fetching the missing set. For example, a four-component template
with one bundled and one installed component needs only two component downloads.
Materialize a complete local template after validation.

Applying the template remains a separate confirmation through
`ProjectDocument` with one undo point. Retain existing local name and UUID
conflict handling. Preserve [project persistence](development/persistence.md)
and standalone template portability. Test reopening, previewing and exporting
offline after uninstall, delisting or a newer release on a compatible host.

## M5 — Publishing and remixing

**Status** — Submission packages implemented (M5a): **Prepare Submission…**
in the Marketplace window walks through source (a non-bundled component in
the current project or a saved template), details, data requirements and
asset credits, an opt-in design prompt, and review. `MarketplaceSubmission`
rewrites a component's ID, version and license, strips draft links from
templates, derives template dependencies against the installed releases,
seals the artifact and runs `MarketplaceCatalogBuilder.build` in a temporary
catalog, so local results match CI. A Marketplace component becomes a remix
with its own ID, `remixOf`, and the original license, credits and LICENSE
text. Thumbnails render from the synthetic workout (components need Skia)
or come from a chosen image re-encoded without metadata. The privacy review
flags local paths, email addresses, key-like strings, coordinate pairs and
PNG/JPEG metadata; the author must acknowledge findings before export.
Export writes `<id>-<version>/<catalog path>/` plus `SUBMISSION.md`.
Remix and reporting implemented (M5b): listing details offer **Show Design
Prompt** (verified `prompt.md` as untrusted plain text with Copy Prompt),
**View JSON** (index entry and `component.json`/`layout.rotemplate`) and
**Report a Problem…** (the content repository's issue form with only the
listing ID and version; also on delisted installed items). Installed
components add **Duplicate as Draft** and **Remix with AI…**, which copy the
release into the drafts folder with a new `user.` ID and record the origin in
`remixes.json`, so Prepare Submission declares `remixOf` with the original
license and credits. The reference content repository adds a report form,
[REVIEWING.md](marketplace/reference-catalog/REVIEWING.md) (review checklist,
reports, corrections, delisting) and an updated pull request template; the
App Store community-content notes are in
[App Store readiness](app-store-readiness.md#community-content-guideline-12).

Provide a submission wizard for components and templates. Generate the
dependency inventory and synthetic thumbnails locally, show all public files
and export a reviewable submission package. Never include the source project,
private activity data, videos, API keys, file bookmarks or AI chat history.
Review user-entered text, embedded images and filenames for sensitive details.

Authors can opt in to share an edited design prompt, iteration notes and tool
name. Display prompts as untrusted text. Viewing or installing an item never
runs a prompt. Offer Copy Prompt, View JSON, Duplicate and an explicit Remix
with AI action through the [authoring workflow](overlay-components/authoring.md).
Assign a new ID and preserve attribution and license obligations.

Validate submissions in CI and use human review for design quality, accuracy,
rights and privacy. Provide reporting, corrections and delisting procedures.
Review App Store community-content requirements before public distribution.

## M6 — Broader activity data

**Status** — M6a implemented: `activity.speed` (m/s, 0 when stopped),
`activity.verticalSpeed` (m/s over a centered 10 s window), `activity.course`
(degrees from true north, `null` without GPS or below 5 m of movement in the
window) and `activity.sport` (host sport ID from the FIT session and sport
messages; several session sports read as `multisport`), with `speed`,
`verticalSpeed` and `course` metrics formatted by the host in km/h, mph,
knots, m/s, m/min, ft/min, m/h, degrees or compass points. They extend
`ros.component/0.1` and are gated by `minAppVersion`. With an activity
loaded, a listing's details name required and optional signals the activity
cannot supply; installing is never blocked. The new metrics are
component-only: published templates pin bundled `studio.numeric` 1.0.0 by
digest, so adding them to the Numeric preset or native slots needs a
versioned bundled component first.

M6b implemented: cadence follows the sport. `activity.cadence` stays steps
per minute for foot sports and for files without a sport (GPX, older FIT);
`activity.cadenceRPM` is crank rpm for cycling; other sports and multisport
files expose neither, instead of the former doubled value. Lap records add
`avgCadenceRPM`. The `cadence` metric and native overlays show rpm for
cycling, so existing cycling projects change from a doubled "spm" reading
to rpm.

Further sports are added as community designs need them, not up front.
Candidates, each its own small change with tests: pool lengths and swim pace
per 100 m, stroke rate, per-session sport for multisport files (triathlon
legs), and wind direction from weather.

Today the [component runtime](development/component-runtime.md) offers
distance, time, power, heart rate, elevation and route data among other
signals. Pace is seconds per kilometer and cadence means steps per minute.
Parsing speed in an activity file does not expose an `activity.speed` binding.
Add general speed, cycling rpm, swim pace per 100 m, stroke rate, multisport
transitions, course, wind direction, knots and vertical speed as the host
gains support. Preserve existing meanings. Follow the component spec's
versioning rules for new signals, formatting and units.

For each new capability, test file import or derivation, missing data, unit
conversion, compatibility reporting and preview/export parity. For example,
a sailing layout may use a GPS route today. A course indicator needs a
defined course signal and a fallback when the vessel is stationary.

## End-to-end release scenario

A creator publishes a heart-rate card and chooses to share its prompt. A
second creator installs it and publishes a cycling layout using that pinned
version. A third person installs the layout once, previews it against local
activity data, applies and undoes it, then saves and exports offline. A later
remix for sailing credits the original card. Updating the catalog or removing
the card from the library leaves the saved project unchanged.
