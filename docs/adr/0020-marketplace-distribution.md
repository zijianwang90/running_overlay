# ADR 0020: Marketplace distribution and offline projects

Date: 2026-12-13

## Status

Proposed for the [Marketplace plan](../marketplace.md). M1 can validate the
catalog offline. [ADR 0013](0013-declarative-overlay-components.md) section 7
continues to govern the shipping app. Accept this amendment before enabling
network installation, with focused review of security, privacy, content
licensing, project compatibility and undo behavior.

## Context

Creators want to share individual components and complete layouts. A template
may reuse the same community component as many other templates. Projects must
still render after a listing disappears or its author publishes an update.
The component format rejects unknown top-level fields, and its digest covers
canonical JSON. Images can change without changing that digest.

## Proposed decision

1. Keep a versioned distribution manifest outside the component and template
   formats. Publish a curated static catalog. Start with GitHub hosting and
   resolve relative artifact paths against a trusted distribution origin.
   Treat activity IDs as open strings. The host retains control over which
   data signals, units and rendering capabilities it implements.
2. Extend the explicit import in ADR 0013 to a user-confirmed install of one
   item and its displayed dependencies. Only the installer can fetch packages.
   Keep components data-only. Opening projects, applying installed layouts,
   rendering and exporting never resolve Marketplace references over the network.
3. Pin each community dependency to an exact version and a SHA-256 of the
   distributed bytes including assets. Validate the package and its component
   identity separately with the existing loader. A hash detects inconsistent
   bytes. Catalog authenticity depends on the trusted publication channel.
4. Stage the entire install before committing local library changes. Materialize
   complete templates locally and embed community definitions and assets in
   projects using existing persistence semantics. Preserve bundled reference
   rules. Keep installation separate from undoable document edits.

## Consequences

- A mutable latest-version reference would let updates change existing work.
  Pinning and embedding cost local storage and allow multiple versions to
  coexist. Offline projects remain portable across compatible app builds.
- Contributors can add an activity through a catalog review. Supporting a new
  measurement still requires a host implementation and tests.
- [ADR 0016](0016-ai-component-authoring-mcp.md) describes draft reload by ID.
  Before marketplace components enter projects, isolate pinned instances from
  same-ID draft updates and test save/reopen. Review any persistence change
  separately. A remix gets a fresh component ID.
- Before enabling downloads, document trusted origins and redirect rules,
  package limits, integrity checks, removal policy and network disclosures.
  Update [privacy](../../PRIVACY.md), [security](../security.md), the publication
  audit and App Store review materials with the implementation.
