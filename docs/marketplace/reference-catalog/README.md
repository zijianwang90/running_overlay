# Running Overlay Marketplace content (reference copy)

This directory is the local copy of the planned content repository
(`running-overlay-marketplace` is a working name). It doubles as the offline
reference catalog that `MarketplaceCatalogTests` and `./scripts/check.sh`
build. The contract is [`ros.marketplace/1`](../protocol.md). Everything here
is synthetic; see [testing](../../testing.md#marketplace-reference-catalog).

In the real content repository `catalog/index.json` is generated during
publication and not committed. Here it is committed as the golden output that
proves the build is reproducible.

## Contributing a release

The easiest path is **Prepare Submission…** in the app's Marketplace window.
It builds the release directory, validates it with the same builder as CI,
runs a privacy check and writes `SUBMISSION.md` to paste into the pull
request. Copy the exported directory into this repository and open a pull
request. To build a release by hand:

1. Pick your creator ID, a lowercase slug such as `example`. Your listing IDs
   are `community.<creator>.<slug>`.
2. Add `components/<creator>/<slug>/<version>/` or
   `templates/<creator>/<slug>/<version>/` with the
   [required files](../protocol.md#layout): `manifest.json`, `LICENSE`,
   `thumbnail.png` and `component.json` (plus `assets/`) or
   `layout.rotemplate`. Export a template with **Export Template…** in the app.
3. Write `manifest.json`. Copy an example from this directory. Use only
   activity IDs from `catalog/activities.json`; propose a new activity by
   adding it there in the same pull request.
4. Credit every image. Publish `prompt.md` only if you want your design prompt
   to be public, and declare `prompt` in the manifest when you do.
5. Run, with a Running Overlay Studio checkout:

   ```sh
   ./scripts/marketplace-catalog.sh describe <release-dir> <this-repo>
   ./scripts/marketplace-catalog.sh seal <release-dir>
   ./scripts/marketplace-catalog.sh validate <this-repo>
   ```

   `describe` prints the bound signals to declare and the template dependency
   inventory. Choose each unpublished component's source explicitly.
6. Open a pull request and complete the checklist.

Released versions are immutable. To change a release, add a new version
directory beside it.

Maintainers review every release before it is listed and handle reports as
described in [REVIEWING.md](REVIEWING.md).

## Privacy

Never include source projects, activity files, GPS traces, videos, API keys,
file bookmarks, AI chat history, real names you do not intend to publish, or
personal details in text, filenames or images. Thumbnails must use synthetic
data.
