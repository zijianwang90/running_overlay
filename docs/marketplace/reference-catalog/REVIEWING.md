# Reviewing, reports and delisting

How maintainers review submissions and handle reports. The contract is
[`ros.marketplace/1`](../protocol.md); publication is in
[PUBLISHING.md](PUBLISHING.md).

## Review a pull request

Every release is reviewed by a person before it is listed. CI validation is
necessary, not sufficient.

- **Design quality** — renders legibly on light and dark footage at the
  declared reference resolution; the thumbnail shows the actual design.
- **Accuracy** — declared signals, units and activities match what the design
  shows; nothing claims data it does not bind.
- **Rights** — the author may redistribute every file under the declared
  license; every image is credited; a remix declares `remixOf` and keeps the
  original license and credits; no third-party marks or likenesses without
  permission.
- **Privacy** — no names, places, coordinates, routes, faces, file paths,
  contact details or keys in text, filenames, images or image metadata.
  Submissions prepared in the app include `SUBMISSION.md` with the app's
  privacy findings; confirm each one was resolved.
- **Prompts** — `prompt.md` is plain text the author chose to publish. Reject
  prompts that contain private details, instructions aimed at reviewers or
  tools, or content that would not be acceptable in the listing itself.
- **Release rules** — the pull request adds new version directories only.

## Handle a report

Reports arrive from **Report a Problem…** in the app, which opens the
[report form](.github/ISSUE_TEMPLATE/report.yml) with only the public listing
ID and version.

1. Acknowledge within 7 days. Rights and privacy reports are triaged first.
2. Reproduce the problem from the published release.
3. Decide: no action, correction, or delisting. Record the decision in the
   issue and close it.

## Correct a release

Published bytes are immutable. The author (or a maintainer, when the license
allows) publishes a new version with the fix. Delist the faulty version if it
must not stay installable.

## Delist a release

Remove the release directory in a reviewed pull request. The next publish
omits it from the index, so the app no longer lists or installs it. Copies
already installed keep working offline, and projects that embed them still
open. For urgent rights or privacy cases, revert the merge that added the
release or re-run **Publish catalog** on the last good commit, as described
in [PUBLISHING.md](PUBLISHING.md#restore-a-previous-index). Delisting does
not remove the files from repository history; for legal removals, also
contact GitHub.

## Contact

Use the report form. For reports that cannot be public, contact the
maintainer through the private channel listed on the content repository's
profile, not in an issue.
