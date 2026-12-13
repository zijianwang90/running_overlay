#!/usr/bin/env python3
"""Select the smallest safe CI suite for a CI event."""

import subprocess
import sys


# Keep these lists narrow. New UI files may implement preview or export drawing.
UI_FILES = {
    "Sources/RunningOverlay/UI/" + name for name in (
        "EditorEscapeKey.swift", "EditorTheme.swift", "EditorTitlebarDoubleClick.swift",
        "InspectorRows/InspectorDenseComponents.swift", "ParameterPanelView.swift",
        "MediaBrowserView.swift", "MediaPoolSelection.swift", "SettingsGroupBox.swift",
        "SplitCursorRegion.swift",
    )
} | {"Tests/RunningOverlayTests/InspectorSectionHeaderTests.swift"}

AUTHORING_FILES = {
    "Sources/RunningOverlay/Authoring/ComponentAuthoringMCPServer.swift",
    "Sources/RunningOverlay/Authoring/ComponentAuthoringFixture.swift",
    "Sources/RunningOverlay/Authoring/ComponentDraftLibrary.swift",
    "Sources/RunningOverlay/Authoring/ComponentDraftStore.swift",
    "Sources/RunningOverlay/UI/ComponentAIGuideSheet.swift",
    "Tests/RunningOverlayTests/ComponentAIAuthoringTests.swift",
}


def select_scope(paths: list[str]) -> str:
    if not paths:
        return "smoke"
    scope = "docs"
    for path in paths:
        if path in AUTHORING_FILES or path.startswith("docs/overlay-components/examples/"):
            scope = "authoring"
        elif path in UI_FILES:
            if scope == "docs":
                scope = "ui"
        elif path in {"AGENTS.md", ".github/CODEOWNERS", ".github/pull_request_template.md"}:
            continue
        elif not path.startswith(("docs/", ".github/ISSUE_TEMPLATE/")):
            return "smoke"
    return scope


def workflow_scope(event: str, base: str, head: str) -> str:
    if event == "workflow_dispatch":
        return "full"
    if event not in ("pull_request", "push"):
        raise ValueError(f"Unsupported CI event: {event}")
    if event == "push" and base == "0" * 40:
        return "smoke"
    # PRs use the merge base. Pushes cover every change since the previous tip.
    separator = "..." if event == "pull_request" else ".."
    changed = subprocess.check_output(
        ["git", "diff", "--name-only", "-z", "--no-renames", f"{base}{separator}{head}"]
    )
    paths = [path.decode("utf-8", errors="surrogateescape") for path in changed.split(b"\0") if path]
    return select_scope(paths)


if __name__ == "__main__":
    if len(sys.argv) != 4:
        sys.exit("Usage: skia-ci-scope.py EVENT BASE_SHA HEAD_SHA")
    print(workflow_scope(*sys.argv[1:]))
