#!/usr/bin/env python3
"""Select the smallest safe CI suite for a pull request."""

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
        return "full"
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
            return "full"
    return scope


def main() -> None:
    if len(sys.argv) != 3:
        sys.exit("Usage: skia-ci-scope.py BASE_SHA HEAD_SHA")
    changed = subprocess.check_output(
        ["git", "diff", "--name-only", "-z", "--no-renames", f"{sys.argv[1]}...{sys.argv[2]}"]
    )
    paths = [path.decode("utf-8", errors="surrogateescape") for path in changed.split(b"\0") if path]
    print(select_scope(paths))


if __name__ == "__main__":
    main()
