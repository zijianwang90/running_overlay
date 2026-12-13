# Publishing and rollback

How the content repository builds, publishes and restores the catalog. CI runs
[validate.yml](.github/workflows/validate.yml) on pull requests and
[publish.yml](.github/workflows/publish.yml) after a reviewed merge.

## External setup

Offline validation does not depend on any of this.

| Item | Status |
|---|---|
| Content repository | `zijianwang90/running-overlay-marketplace` (public) |
| Serving origin | GitHub Pages, `https://zijianwang90.github.io/running-overlay-marketplace` (repository variable `MARKETPLACE_ORIGIN`); no custom domain or redirects |
| Deployment approval | `github-pages` environment, deployable from `main` only; required reviewers not yet configured |
| Validator pin | `VALIDATOR_REPOSITORY=zijianwang90/running_overlay`, `VALIDATOR_REF=bee1353bb1793aae5cd3651fe16001f32e3508f6` |
| Threshold for moving large artifacts to versioned release assets | Pending; M1 serves all files from Pages |
| Staging publish | Done 2026-12-13 with the synthetic examples: hosted index byte-identical to a local build (`sha256:5b3799f0…`), all 12 hosted files match their recorded hashes, rebuild against the live index reports 2 unchanged. Pull request validation has not run yet |

## Rebuild and compare

```sh
curl -fsSL "$MARKETPLACE_ORIGIN/catalog/index.json" -o previous-index.json
./scripts/marketplace-catalog.sh build <content-repo> index.json previous-index.json
```

The build fails if any released `id@version` changed bytes, and prints added,
unchanged and removed releases. Review removals as delistings. The index is
reproducible: rebuilding the same revision gives the same bytes and hash.

## Publish

1. Merge only reviewed pull requests. Untrusted pull request validation runs
   with read-only permissions and no secrets.
2. The publish workflow rebuilds from the merged revision against the live
   index, so a changed release cannot reach production.
3. It stages release directories, `catalog/activities.json`,
   `catalog/featured.json` and the new `catalog/index.json` in one site
   artifact. Releases only accumulate, so every path the previous index
   names still exists in the new deployment. If large artifacts later move to
   release assets, upload and verify them before deploying the index that
   references them.
4. The deployment needs approval on the `github-pages` environment.
5. Record the deployed revision and index hash in the run summary.

## Restore a previous index

Re-run **Publish catalog** with `workflow_dispatch` on the last good commit,
or revert the merge and let the workflow publish. A release the restored
index omits becomes delisted; installed copies keep working. Never rewrite a
release in place to undo a mistake; publish a new version.
