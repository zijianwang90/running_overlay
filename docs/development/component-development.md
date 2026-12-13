# Component development

Start with the smallest change that expresses the design. A different initial
metric needs a preset. A new composition of existing nodes needs a definition.
A new drawing primitive or data source changes the runtime contract.

## Try a component locally

From the repository root, validate the public Metric Card with any build.
For PNG output first configure the [Skia SDK](skia-sdk.md#selecting-an-engine).

```sh
card=docs/overlay-components/examples/metric-card.rocomponent.json
swift run RunningOverlay --component-validate "$card"
swift run RunningOverlay --component-render "$card" \
  --component-activity Tests/RunningOverlayTests/Fixtures/Activities/synthetic-component-run.fit \
  --component-at 30 --component-output "$TMPDIR/metric-card.png"
```

The time is 30 seconds into the activity. Import the JSON through **Import
Component…**, change the metric, and check that the card follows the new text
width. Save and reopen the project to verify the override. The
[authoring guide](../overlay-components/authoring.md) covers assets, ZIP
packages, parameter overrides and AI drafts.

## Change a bundled definition

1. Edit the JSON in `Sources/RunningOverlay/Resources/Components/`. Keep
   parameter IDs stable because projects store overrides by ID. Choose a
   default and test omitted values as well as explicit overrides.
2. For a new tile, register the resource or preset in
   `OverlayComponentLibraryItem`. Reserve `studio.` for bundled components.
   Public examples stay outside the bundled catalog.
3. Validate the definition and use its reported digest for matching bundled
   references in `Resources/Templates/*.rotemplate`. Check
   `OverlayTemplateTests.builtInTemplatesReferenceTheHostBundledBuild`.
4. Verify Inspector visibility, discrete edits, one undo per drag, and
   preview/export geometry. Update the matching [module guide](../overlay-modules/README.md).

## Extend the runtime

| Change | Review together |
|---|---|
| New signal | Signal catalog, data provider, missing-data behavior, sample time, series support if advertised |
| New parameter kind | Document model, loader, typed defaults, edit normalization, Inspector, persistence |
| New node | Document and resolved types, parser keys, expressions, resolver, measurement, clipping and Skia drawing |
| Host capability | Shared analysis or layout, asset preloading, draw adapter, preview and export tests |

Follow the [versioning rules](../overlay-components/README.md#governance).
Update the specification and JSON Schema alongside the runtime. Keep the
schema, spec, guide and skill in sync with the copies served from
`Resources/Authoring/`. The [schema checker](../../scripts/check-component-schema.py)
reads accepted keys from the Swift loader, checks those copies and validates
bundled definitions and examples. If parser structure changes, verify that
the checker still discovers the intended keys.

Test both a working example and a rejected input with its diagnostic path.
Run the [component checks](../testing.md#component-regression-checks).
See [Component runtime](component-runtime.md) for ownership and cache boundaries.
