# Contributing to Running Overlay Studio

Running Overlay Studio welcomes human-authored and AI-assisted contributions. The
same review, testing, privacy, and licensing requirements apply to both.

## Environment

- macOS 15 or newer
- Xcode toolchain with Swift 6
- Git
- Optional: `just`

Clone the repository and validate the checkout:

```sh
./scripts/check.sh
```

## Workflow

1. Start from the latest `main`.
2. Choose an issue with explicit acceptance criteria, or discuss larger work
   before implementation.
3. Use a short-lived branch. Independent large features should use a sibling
   worktree.
4. Read `AGENTS.md` and the documents routed from `docs/index.md`.
5. Keep the change narrowly scoped.
6. Add or update tests and documentation.
7. Run `./scripts/check.sh` and any relevant focused or visual tests.
8. Open a pull request using the repository template.

All contributions target `main` through pull requests. Keep `main` protected,
release-ready, and free of direct commits.

## Skia CI and Merge Guidance

Always wait for required checks, including `build-and-test`, and satisfy review
requirements before merging. Assess the actual diff and dependencies, not just
the PR title. Record the rationale and any pending or intentionally skipped
Skia checks in the PR validation section.

- Changes affecting rendering, overlay models or assets, preview, export,
  templates, fonts, Skia, tests of those areas, dependency versions, build,
  packaging, release, or CI must pass `skia-product` before merge. If impact
  is uncertain, treat the change as relevant and wait. A failed relevant check
  must be investigated and fixed, not bypassed after an earlier manual review.
- For an ordinary PR with no plausible impact on those areas, an agent or
  maintainer may merge after required checks and reviews pass without waiting
  for a pending `skia-product`. Do not disregard a known Skia failure without
  determining its cause and relevance; report it and follow up as appropriate.
- The required `build-and-test` check runs documentation and publication
  checks on Linux for docs-only PRs. Allowlisted editor UI and MCP authoring
  changes run the SDK-free Swift suite, visual checks and audit on macOS.
  MCP changes must also pass `skia-product`, including real PNG rendering.
  These reduced scopes omit release packaging. Check the file lists in
  [the scope selector](../scripts/skia-ci-scope.py) before relying on a skip.
- PRs and pushes to `main` use the same scope rules. Unknown files, empty
  diffs and changes to shared rendering, bundled resources, build or CI run
  the SDK-free checks and a Skia smoke suite. Mixed changes take the broadest
  applicable scope. A scope error fails both checks. Remove a file from the
  allowlist if it gains rendering or packaging responsibilities.

Only manual CI dispatch and Release tags run the complete Skia test suite.
Use **Actions → CI → Run workflow** on the intended branch to verify all
templates, timing probes and both packaging paths. A green automatic run
does not establish 4K, codec or packaged-app coverage. Release tags retain
Skia-enabled tests, visual regression and signed bundle validation.
Investigate failures on `main` promptly. Manual visual approval covers
the reviewed revision and does not replace tests for subsequent changes.
Current repository rules require `build-and-test`, not `skia-product`; verify
the actual rules and required checks before relying on this policy.

## AI-Assisted Contributions

AI agents may implement, test, document, and review changes. The contributor
who opens the pull request remains responsible for:

- understanding the submitted code;
- verifying generated code and third-party license compatibility;
- ensuring no secrets, personal data, private media, or private prompts are
  included;
- accurately reporting tests and limitations;
- responding to review feedback.

Do not submit unreviewed bulk-generated changes.

Contributions are accepted under the repository [MIT License](../LICENSE). You
keep ownership of your work. By affirming the pull request checkbox, you
certify the [Developer Certificate of Origin](https://developercertificate.org/):
you have the right to submit the contribution under that license.

Do not submit a contribution if you cannot make that certification, including
any required employer authorization and third-party provenance.

## Tests

Run all checks:

```sh
./scripts/check.sh
```

Run one test or suite:

```sh
./scripts/test.sh FitFileParserTests
```

Run visual regression tests:

```sh
./scripts/visual-test.sh
```

Visual snapshots may be regenerated with:

```sh
UPDATE_VISUAL_SNAPSHOTS=1 ./scripts/visual-test.sh
```

Snapshot changes require human visual review and an explanation in the pull
request.

## Definition of Done

A pull request is ready when:

- acceptance criteria are met;
- the package builds and all tests pass;
- bug fixes include regression coverage;
- new behavior includes appropriate automated tests;
- relevant `/docs` content is updated;
- important work is recorded in the current monthly file linked from
  `docs/project-log.md`;
- no secrets, personal data, machine-specific paths, or unlicensed assets are
  present;
- the pull request describes behavior, validation, risks, and visual changes.

## Commit and Pull Request Scope

- Keep commits reviewable and purposeful.
- Avoid unrelated formatting or refactoring.
- Do not rewrite shared branch history.
- Do not commit `.build`, exports, private FIT/GPX files, videos, signing files, or
  local configuration.
- Use issue references where applicable.

## Review Priorities

Reviewers should focus on correctness before style, especially for:

- timing-domain conversions;
- project persistence and backward compatibility;
- undo/redo transaction boundaries;
- preview/export rendering parity;
- export performance and alpha output;
- credential handling, user location data, and external APIs;
- third-party asset provenance.
