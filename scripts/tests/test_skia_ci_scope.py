import importlib.util
from pathlib import Path
import unittest
from unittest.mock import patch


spec = importlib.util.spec_from_file_location("skia_ci_scope", Path(__file__).parents[1] / "skia-ci-scope.py")
scope = importlib.util.module_from_spec(spec)
spec.loader.exec_module(scope)


class SkiaCIScopeTests(unittest.TestCase):
    def test_only_manual_ci_selects_full(self):
        self.assertEqual(scope.workflow_scope("workflow_dispatch", "", ""), "full")
        self.assertEqual(scope.workflow_scope("push", "0" * 40, "head"), "smoke")
        with self.assertRaises(ValueError):
            scope.workflow_scope("schedule", "", "")

    def test_diff_ranges_include_both_sides_of_renames(self):
        for event, revision in [("pull_request", "base...head"), ("push", "base..head")]:
            with patch.object(scope.subprocess, "check_output") as diff:
                diff.return_value = b"docs/guide.md\0"
                self.assertEqual(scope.workflow_scope(event, "base", "head"), "docs")
                diff.assert_called_once_with(
                    ["git", "diff", "--name-only", "-z", "--no-renames", revision]
                )
                diff.return_value = b"Sources/renderer.swift\0docs/guide.md\0"
                self.assertEqual(scope.workflow_scope(event, "base", "head"), "smoke")

    def test_docs(self):
        self.assertEqual(scope.select_scope([
            "docs/testing.md", "AGENTS.md", ".github/ISSUE_TEMPLATE/bug_report.yml"
        ]), "docs")

    def test_inspector_and_docs(self):
        self.assertEqual(scope.select_scope([
            "Sources/RunningOverlay/UI/EditorTheme.swift",
            "Sources/RunningOverlay/UI/InspectorRows/InspectorDenseComponents.swift",
            "Sources/RunningOverlay/UI/ParameterPanelView.swift",
            "Tests/RunningOverlayTests/InspectorSectionHeaderTests.swift",
            "docs/project-log.md",
        ]), "ui")

    def test_authoring_includes_skia_even_with_ui_edits(self):
        for path in sorted(scope.AUTHORING_FILES) + ["docs/overlay-components/examples/card.json"]:
            paths = [path, "Sources/RunningOverlay/UI/EditorTheme.swift", "docs/testing.md"]
            for order in (paths, paths[::-1]):
                self.assertEqual(scope.select_scope(order), "authoring")

    def test_smoke_for_empty_unknown_and_mixed_changes(self):
        self.assertEqual(scope.select_scope([]), "smoke")
        for path in ("Sources/RunningOverlay/UI/MainEditorView.swift",
                     "Sources/RunningOverlay/UI/PreviewCanvasView.swift",
                     "Sources/RunningOverlay/Authoring/NewFile.swift",
                     "Sources/RunningOverlay/Resources/Components/card.json",
                     "Sources/RunningOverlay/Components/OverlayComponentLoader.swift",
                     "Tests/RunningOverlayTests/SkiaSpikeTests.swift",
                     "scripts/check.sh", ".github/workflows/ci.yml", "Package.swift", "unknown"):
            with self.subTest(path=path):
                paths = ["docs/testing.md", "Sources/RunningOverlay/UI/EditorTheme.swift",
                         "Tests/RunningOverlayTests/ComponentAIAuthoringTests.swift", path]
                self.assertEqual(scope.select_scope(paths), "smoke")
                self.assertEqual(scope.select_scope(paths[::-1]), "smoke")


if __name__ == "__main__":
    unittest.main()
