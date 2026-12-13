# ADR 0020: Marketplace distribution and offline projects

Date: 2026-12-13

## Status

Accepted by the maintainer on 2026-12-13 for the
[Marketplace plan](../marketplace.md). It amends
[ADR 0013](0013-declarative-overlay-components.md) section 7 and the draft
reload rule of [ADR 0016](0016-ai-component-authoring-mcp.md). Network access
stays disabled until the prerequisites in decision 7 ship in the same change.
Requires focused review of security, privacy, content licensing, project
compatibility and undo behavior.

## Context

Creators want to share individual components and complete layouts. A template
may reuse the same community component as many other templates. Projects must
still render after a listing disappears or its author publishes an update.
The component format rejects unknown top-level fields, and its digest covers
canonical JSON. Images can change without changing that digest.

## Decision

1. Keep a versioned distribution manifest outside the component and template
   formats. Publish a curated static catalog. Start with GitHub hosting and
   resolve relative artifact paths against a trusted distribution origin.
   Treat activity IDs as open strings. The host retains control over which
   data signals, units and rendering capabilities it implements.
2. The Marketplace is a native module of the app, not a website. Extend the
   explicit import in ADR 0013 to a user-confirmed install of one item and its
   displayed dependencies. Opening the Marketplace module fetches the catalog
   index; only the installer fetches packages, and nothing installs or
   updates without confirmation. Keep components data-only. Opening projects,
   applying installed layouts, rendering and exporting never resolve
   Marketplace references over the network.
3. Pin each community dependency to an exact version and a SHA-256 of the
   distributed bytes including assets. Validate the package and its component
   identity separately with the existing loader. A hash detects inconsistent
   bytes. Catalog authenticity depends on the trusted publication channel.
4. Stage the entire install before committing local library changes. Materialize
   complete templates locally and embed community definitions and assets in
   projects using existing persistence semantics. Preserve bundled reference
   rules. Keep installation separate from undoable document edits.
5. Installed components keep `source: imported`. Provenance lives in an
   optional `distribution` object (`listingId`, `version`, `sha256`) on the
   component reference. No new `source` value is added, because older builds
   decode that enum strictly; they ignore the unknown key and still render the
   embedded definition.
6. Draft reload is isolated by link, not by id. An instance added from a
   draft carries an optional `draft` field with the draft name, and only
   tagged instances with the same component id reload when that draft
   changes. Imported, project, bundled and Marketplace instances that share
   the id are never rewritten. Saved templates drop draft links. The drafts
   list warns when a draft's id is already used by an unlinked component in
   the project, and automatic placement skips that draft; a remix takes a new
   id.
7. Network rules for M2 and later:
   - the only trusted origin is
     `https://zijianwang90.github.io/running-overlay-marketplace`; HTTPS only,
     and redirects to another origin are rejected;
   - package limits match the M1 validator: at most 64 files and 48 MiB per
     release, images up to 2 MiB and 4096 px, plus the component package
     limits;
   - the sandboxed app gains `com.apple.security.network.client` in the same
     change that first fetches, together with updates to
     [privacy](../../PRIVACY.md), [security](../security.md), the publication
     audit and App Store review materials;
   - the cross-project library lives under
     `Application Support/RunningOverlay/Marketplace/`.

## Consequences

- A mutable latest-version reference would let updates change existing work.
  Pinning and embedding cost local storage and allow multiple versions to
  coexist. Offline projects remain portable across compatible app builds.
- Contributors can add an activity through a catalog review. Supporting a new
  measurement still requires a host implementation and tests.
- Instances placed from a draft before this change carry no link, so they no
  longer follow edits of that draft. Re-adding the draft restores live reload.
  Older builds keep reloading by id because they ignore the `draft` field.
- Opening the Marketplace module makes a network request. Removal policy and
  update presentation are designed with M2 and M3.
