# Publishing and rollback

How the content repository builds, publishes and restores the catalog. CI runs
[validate.yml](.github/workflows/validate.yml) on pull requests and
[publish.yml](.github/workflows/publish.yml) after a reviewed merge.

## Pending external setup

These need the maintainer before anything is published. Offline validation
does not depend on them.

| Item | Status |
|---|---|
| Content repository owner and name | Pending |
| Trusted serving origin (GitHub Pages or custom domain) and redirect rules | Pending |
| Who may approve the `marketplace-production` environment | Pending |
| Validator source pin (`VALIDATOR_REPOSITORY`, `VALIDATOR_REF` variables) | Pending |
| Threshold for moving large artifacts to versioned release assets | Pending; M1 serves all files from Pages |
| Staging publish and verification of a hosted release | Not done |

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
4. The deployment needs approval on the `marketplace-production` environment.
5. Record the deployed revision and index hash in the run summary.

## Restore a previous index

Re-run **Publish catalog** with `workflow_dispatch` on the last good commit,
or revert the merge and let the workflow publish. A release the restored
index omits becomes delisted; installed copies keep working. Never rewrite a
release in place to undo a mistake; publish a new version.
