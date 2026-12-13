# `ros.marketplace/1` distribution protocol

**Implemented offline (M1) · 2026-12-13** · [Marketplace plan](../marketplace.md)
· [ADR 0020](../adr/0020-marketplace-distribution.md)

This contract describes how reviewed components and templates are laid out,
identified, validated and indexed for distribution. It sits outside both
[`ros.component/0.1`](../overlay-components/spec-v0.1.md) and the local
`.rotemplate` format: neither file gains fields, and nothing here enters a
project. Since M3 the app reads the catalog only from the trusted HTTPS
origin in `MarketplaceOrigin`; redirects and file URLs outside that origin
are rejected and every fetched file is checked against the index. See
[M3](../marketplace.md#m3--component-browser) and
[security](../security.md#marketplace-downloads).

- JSON Schemas: [listing](schema/ros-marketplace-1.listing.schema.json),
  [activities](schema/ros-marketplace-1.activities.schema.json),
  [featured](schema/ros-marketplace-1.featured.schema.json),
  [index](schema/ros-marketplace-1.index.schema.json). The validator enforces
  the cross-file rules below that a schema cannot express.
- Reference catalog: [reference-catalog/](reference-catalog/README.md), with
  its committed generated [index](reference-catalog/catalog/index.json).
- Implementation: `Sources/RunningOverlay/Marketplace/`; tests:
  `MarketplaceCatalogTests`.

## Layout

```text
catalog/activities.json                 activity taxonomy (required)
catalog/featured.json                   featured collections (optional)
catalog/index.json                      generated; never hand-edited
components/<creator>/<slug>/<version>/  one component release
templates/<creator>/<slug>/<version>/   one template release
```

| Release file | Component | Template |
|---|---|---|
| `manifest.json` | required | required |
| `LICENSE` (UTF-8, ≤ 64 KiB) | required | required |
| `thumbnail.png` (≤ 2 MiB, ≤ 4096 px) | required | required |
| `preview.png` | optional | optional |
| `prompt.md` (UTF-8, ≤ 64 KiB) | only with `$.prompt` | only with `$.prompt` |
| `component.json` + `assets/*.png\|jpg\|jpeg` | required / optional | — |
| `layout.rotemplate` | — | required |

Any other file, a nested directory below `assets/`, a hidden file, a symbolic
link or a name outside `[A-Za-z0-9][A-Za-z0-9._-]*` is rejected. A release
holds at most 64 files and 48 MiB. Component packages keep their own
[limits](../overlay-components/spec-v0.1.md#2-package-format).

## Identity

- A listing ID is `community.<creator>.<slug>`, where `<creator>` and
  `<slug>` match `^[a-z0-9]+(-[a-z0-9]+)*$` and equal the release directory
  names. `studio.*` stays reserved for bundled definitions.
- `version` is `MAJOR.MINOR.PATCH` and equals the version directory.
- A component listing's `component.json` `id`, `version` and `license` equal
  the manifest's. Component instances therefore keep the ID users install.
- A template listing ID is unrelated to the UUID inside `layout.rotemplate`.
- One ID belongs to one listing type. Each `id@version` is released once.

## Listing manifest

| Field | Rule |
|---|---|
| `schema` | `"ros.marketplace/1"` |
| `type` | `component` or `template`, matching the top-level directory |
| `id`, `version` | see [Identity](#identity) |
| `creator` | `{ "id": <creator directory>, "name": <display name> }` |
| `name`, `description` | Plain text, ≤ 120 and ≤ 2000 characters |
| `activities` | Non-empty, unique taxonomy IDs; see [Activities](#activities) |
| `tags` | Optional unique lowercase slugs for style, placement or theme filters |
| `license` | SPDX expression for the release; the `LICENSE` file holds its text |
| `credits` | One `{asset, author, license, source?}` per image; add `component` for an embedded template dependency's asset |
| `prompt` | Optional `{license, tool?}`. Its presence is the explicit opt-in that publishes `prompt.md` |
| `remixOf` | Optional `{id, version}` of a listing in the same catalog; a remix has its own ID |
| `compatibility` | `minAppVersion` plus `componentSpec: "ros.component/0.1"` or `templateSchema: 2` |
| `dataRequirements` | `required` and `optional` signal IDs; see [Data requirements](#data-requirements) |
| `artifact` | Declared file list and release hash; see [Artifacts](#artifacts) |
| `dependencies` | Templates only; see [Dependencies](#dependencies) |

Unknown fields are errors. Prompts are untrusted text: no tool executes them.

## Artifacts

The release payload is every file in the release directory except
`manifest.json`. Hashes are written `sha256:` followed by 64 lowercase hex
digits.

1. Hash each file's exact bytes.
2. Sort files by path in byte order.
3. The release hash is the SHA-256 of the UTF-8 lines
   `<path>\t<size>\t<file hash>\n`.

No archive, timestamp, permission or directory order participates, so a
rebuild in another location reproduces the hash. Every byte counts: an
image-only change produces a new hash. This hash is separate from the
canonical component digest in `ros.component/0.1`, which excludes asset bytes.
`./scripts/marketplace-catalog.sh seal <release>` writes the computed block.

## Version policy

- **Releases are immutable.** Builds compare against the previously
  published index; the same `id@version` with a different release hash fails
  with `release-changed`. Publish a new version beside the old one instead.
- Manifest-only corrections (description, activities, tags, featured
  collections) do not change the release hash and may be fixed in place. The
  index records each manifest's hash so clients can notice.
- Removing a release from the catalog is a delisting. Builds report it; they
  do not fail. Installed copies keep working (ADR 0020).
- The contract version is `ros.marketplace/1`. Adding an optional field that
  older clients may ignore is a compatible change documented here. Removing
  or redefining a field, changing hashing or tightening an existing rule for
  published releases requires `ros.marketplace/2`. Validators reject unknown
  schema versions with `schema-unsupported`.

## Activities

Activity IDs are open, many-to-many discovery tags, not host capabilities.
`catalog/activities.json` maps each ID to a display `name`, optional
`aliases` and optional `groups` (declared in the same file). A reviewer adds a
sport by editing this file alone; no Swift change is involved. Listings may
only use IDs present in the taxonomy, and a near miss is reported with a
suggestion. Clients that meet an ID they do not know show the catalog label,
or `MarketplaceActivityTaxonomy.readableFallback` (`ice-yachting` →
`Ice Yachting`), and never refuse to install because of it.

## Data requirements

Signal IDs come from the [component runtime](../development/component-runtime.md)
signal catalog. `host.*` and `clock.*` are always available and are never
declared. The validator rejects signals the host does not implement and
requires every signal **named directly by a binding** of the listing's
component, or of any component a template uses, to be declared as required or
optional. Signals chosen at run time through `metric` parameters or
expression builtins are the author's to declare; reviewers check them. A
client evaluates compatibility per selected configuration (see the
[plan](../marketplace.md#activities-and-compatibility)).

## Dependencies

A template lists each distinct component identity its layout uses exactly
once, whatever its instance count. The validator derives the inventory from
the layout and requires the manifest to match it exactly.

| Layout reference | Dependency entry | Resolution rule |
|---|---|---|
| `source: bundled` | `{source: "bundled", id, version}` | The building app must ship that ID and canonical digest |
| Embedded definition matching a catalog component | `{source: "marketplace", id, version, sha256}` | Same digest and asset bytes as that release; `sha256` is its release hash |
| Embedded definition not in the catalog | `{source: "embedded", id, version, digest, license}` | Validated with the component loader; every asset credited with `component` |

Errors: `dependency-missing` (with the entry to add), `dependency-extra`,
`dependency-conflict` (different source, hash, digest or license, a duplicate
entry, or an embedded copy that differs from a catalog release with the same
ID and version), `dependency-unresolved` (bundled build not shipped) and
`dependency-ambiguous` (one `id@version` with different definitions or
assets). A published component cannot be redeclared as embedded, and an
edited `studio.*` copy needs its own ID.

**Reconstruction.** In this version the distributed `layout.rotemplate` is a
complete standalone template: community definitions and assets are embedded
in each instance exactly as the app exports them. An installer finds a
dependency's instances by matching each element's `component.id` and
`component.version`, and keeps parameters, styles, placement and repeated
instances by decoding the layout unchanged. A compact transport form that
strips embedded copies is future work and must not alter standalone exports.
M1 templates cannot embed user assets (`template-asset-unsupported`); package
images inside a component.

## Generated index

`catalog/index.json` is generated with `--marketplace-build`. It contains:

- `activities` and `featured`: each `{path, sha256}`.
- `listings`: every release, with its manifest fields, `path` (the release
  directory), `manifest` `{path, sha256}`, `thumbnail`, optional `preview` and
  `prompt` paths, `artifact` `{sha256, size, files}` and, for templates, the
  derived `dependencies` and a `template` summary (reference resolution,
  reduced aspect ratio such as `16:9`, element and component counts).

All paths are relative to the **distribution origin root**, not to the index
URL. Artifact file paths are relative to the listing's `path`. Listings are
ordered by type (components first), then ID, then version in numeric order.
Requirement arrays are sorted; authored activity and tag order is kept. JSON
keys are sorted, output is pretty-printed with a trailing newline, and it
contains no timestamps or local paths, so identical inputs give identical
bytes. A client can search and filter locally from the index and load
thumbnails lazily without listing repository files or using a token.

## Client installation

The app's installer (Marketplace M2) treats the index as untrusted input:

1. A listing's `path` must equal `<type>s/<creator>/<slug>/<version>` derived
   from its ID, and its manifest must be `<path>/manifest.json`.
2. Every artifact file must be a safe release-relative path, the file count
   and total size must stay within the release limits, `artifact.size` must
   equal the sum of file sizes, and the file entries must aggregate to
   `artifact.sha256`.
3. A template's marketplace dependencies must exist in the index with the
   pinned release hash. An installed release with the same `id@version` but
   a different hash is a conflict.
4. Each file is read within its declared size and must match its declared
   size and hash; the manifest must match `manifest.sha256`.
5. The staged release must pass the same release validation as
   `--marketplace-validate`, and a template's dependencies must match its
   manifest and the index.

Only then are releases moved into the library and its state written. Any
failure leaves the previous library unchanged.

## Validation errors

Every diagnostic prints as `<catalog-relative file>: <JSON field>:
error[<code>]: <message>`.

| Code | Meaning |
|---|---|
| `json-invalid` | File is not JSON |
| `schema-unsupported` | Unknown `schema`, component spec or template schema |
| `field-unknown`, `field-missing`, `field-invalid` | Field is unexpected, absent or malformed |
| `id-invalid`, `id-reserved`, `id-path-mismatch` | Bad ID, `studio.*` ID, or ID/creator/version/type disagree with the directory |
| `release-duplicate`, `release-changed` | Same release twice, or released bytes changed |
| `file-missing`, `file-unexpected`, `file-unsafe`, `file-too-large`, `file-invalid` | Release file set problems |
| `artifact-mismatch` | Declared size, file hash or release hash differs from the bytes |
| `image-invalid` | Thumbnail, preview or asset is not a valid PNG/JPEG within limits |
| `license-missing`, `license-mismatch` | No SPDX license or `LICENSE` text, or manifest and component disagree |
| `credit-missing`, `credit-unknown` | Image without a credit, or a credit for no image |
| `prompt-undeclared` | `prompt.md` present without `$.prompt` |
| `activity-unknown`, `taxonomy-invalid` | Listing uses an unknown activity, or the taxonomy is inconsistent |
| `collection-unknown`, `remix-unknown` | Featured item or remix source not in the catalog |
| `signal-unknown`, `signal-undeclared` | Undefined or host-provided signal, or a bound signal not declared |
| `component-invalid`, `component-identity-mismatch` | Component loader error, or ID/version/digest disagree |
| `template-invalid`, `template-asset-unsupported` | Unreadable layout, or embedded user assets |
| `dependency-*` | See [Dependencies](#dependencies) |

## Commands

All commands run offline. The wrapper builds the app unless
`RUNNING_OVERLAY_BIN` points at a binary.

```sh
./scripts/marketplace-catalog.sh validate <catalog> [previous-index.json]
./scripts/marketplace-catalog.sh build <catalog> <index.json> [previous-index.json]
./scripts/marketplace-catalog.sh describe <release> [catalog]   # computed artifact, bound signals, dependencies
./scripts/marketplace-catalog.sh seal <release>                 # write the artifact block
./scripts/marketplace-catalog.sh check-reference                # run by ./scripts/check.sh
./scripts/marketplace-catalog.sh update-reference
./scripts/test.sh MarketplaceCatalogTests
```

The underlying flags are `RunningOverlay --marketplace-validate`,
`--marketplace-build … --marketplace-output`, `--marketplace-describe`,
`--marketplace-previous` and `--marketplace-catalog`.

Authoring a release: add the files, run `describe` with the catalog to see
bound signals and the dependency inventory, choose each unpublished
component's source explicitly in `dependencies`, then `seal` and `validate`.
The app's **Prepare Submission…** wizard (Marketplace M5) does the same
locally: it writes the release beside the installed releases, derives the
dependencies, seals the artifact and runs this validator before export.
Publishing and rollback follow the
[content repository guide](reference-catalog/PUBLISHING.md).
