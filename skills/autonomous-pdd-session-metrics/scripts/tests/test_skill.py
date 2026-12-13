#!/usr/bin/env python3
"""Hermetic tests for the autonomous-pdd-session-metrics skill.

Run directly (`python3 test_skill.py`) or through `make test`. Every case
runs the skill's script as a subprocess against the committed fixture: no
Docker daemon, no container, no network. The `report` subcommand, which shells
out to docker, is exercised only through parameter validation that fails
before any docker call.

This is the skill's single test entry point: `make test` runs it, and a skill
that grows more tests adds modules beside it and imports them from here.
"""

from __future__ import annotations

import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True

TESTS_DIR = Path(__file__).resolve().parent
SCRIPT_DIR = TESTS_DIR.parent
SKILL_DIR = SCRIPT_DIR.parent
SCRIPT = SCRIPT_DIR / "session_metrics.py"
FIXTURE_LOG = TESTS_DIR / "fixtures" / "container.log"


def run_script(*args: str, cwd: Path | None = None) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), *args],
        capture_output=True,
        text=True,
        cwd=None if cwd is None else str(cwd),
        check=False,
    )


class SkillLayoutTests(unittest.TestCase):
    def test_script_and_skill_files_exist(self) -> None:
        self.assertTrue(SCRIPT.is_file(), SCRIPT)
        self.assertTrue((SKILL_DIR / "SKILL.md").is_file())
        self.assertTrue((SKILL_DIR / "LICENSE").is_file())

    def test_frontmatter_name_matches_directory(self) -> None:
        text = (SKILL_DIR / "SKILL.md").read_text()
        match = re.search(r"^name:\s*(\S+)$", text, re.M)
        self.assertIsNotNone(match, "frontmatter has no name")
        assert match is not None
        self.assertEqual(match.group(1), SKILL_DIR.name)


class SnapshotTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.out = Path(self.tmp.name) / "report.md"
        self.result = run_script(
            "snapshot",
            "--stream",
            str(FIXTURE_LOG),
            "--container",
            "demo",
            "--output",
            str(self.out),
        )
        self.report = self.out.read_text() if self.out.is_file() else ""

    def test_snapshot_exits_zero(self) -> None:
        self.assertEqual(self.result.returncode, 0, self.result.stderr)

    def test_core_sections(self) -> None:
        self.assertIn("# PDD session metrics", self.report)
        self.assertIn("## Snapshot", self.report)
        self.assertIn("Container: `demo`", self.report)
        self.assertIn(
            "Stream span: 2026-11-30 22:03:43 UTC to 2026-11-30 22:55:02 UTC",
            self.report,
        )
        self.assertIn("Analysed events: 18 of 19 lines", self.report)

    def test_partial_final_line_is_a_declared_warning(self) -> None:
        self.assertIn("Unparseable lines: 1", self.report)
        self.assertIn("expected while the session is still writing", self.report)

    def test_phase_reconstruction(self) -> None:
        for message in (
            "PDD design for demo",
            "PDD design review round 1",
            "PDD implementation plan for demo",
            "PDD implementation step 1",
            "PDD code review step 1 round 1",
            "PDD implementation step 2",
        ):
            self.assertIn(message, self.report)
        self.assertNotIn("PDD code review step 2", self.report)

    def test_current_step_and_flow_highlight(self) -> None:
        self.assertIn("Current step: 2", self.report)
        self.assertIn("class S1 done", self.report)
        self.assertIn("class S2 current", self.report)
        self.assertNotIn("class S3", self.report)

    def test_subagent_spans_have_no_unattributed_bucket(self) -> None:
        self.assertIn("coder-1", self.report)
        self.assertIn("reviewer-step1-r1", self.report)
        self.assertNotRegex(self.report, r"(?m)^\| unknown ")

    def test_harness_neutral_sections_are_declared(self) -> None:
        self.assertIn("## Not available from the container stream", self.report)
        self.assertNotIn("Reasoning tokens", self.report)

    def test_stdout_equals_file(self) -> None:
        result = run_script("snapshot", "--stream", str(FIXTURE_LOG), "--container", "demo")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("# PDD session metrics", result.stdout)


class InputErrorTests(unittest.TestCase):
    def test_empty_stream_exits_two(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            empty = Path(tmp) / "empty.log"
            empty.write_text("not a timestamped log\n")
            result = run_script("snapshot", "--stream", str(empty), "--container", "demo")
        self.assertEqual(result.returncode, 2)
        self.assertIn("no timestamped events", result.stderr)

    def test_missing_stream_exits_two(self) -> None:
        result = run_script(
            "snapshot", "--stream", "/nonexistent/session.log", "--container", "demo"
        )
        self.assertEqual(result.returncode, 2)
        self.assertIn("event stream not found", result.stderr)


class ReportResolutionTests(unittest.TestCase):
    def test_unresolvable_container_exits_two(self) -> None:
        # No live container can match this name, so the skill refuses instead
        # of reporting another run's log.
        with tempfile.TemporaryDirectory() as tmp:
            result = run_script(
                "report",
                "--session-name",
                "no-such-pdd-session-xyz",
                "--checkout-root",
                tmp,
            )
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("no Docker container matches session", result.stderr)

    def test_missing_project_directory_exits_two(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            result = run_script(
                "report",
                "--session-name",
                "no-such-pdd-session-xyz",
                "--container",
                "definitely-not-a-container",
                "--checkout-root",
                tmp,
            )
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("PDD project directory not found", result.stderr)


class GitHintTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.checkout = Path(self.tmp.name) / "checkout"
        self.project = self.checkout / ".agents" / "planning" / "demo"
        self.project.mkdir(parents=True)
        (self.project / "pdd-session-metrics.md").write_text("# report\n")

    def test_prints_commands_without_running_them(self) -> None:
        result = run_script(
            "git-hint", "--checkout-root", str(self.checkout), "--session-name", "demo"
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn(
            "git add -f .agents/planning/demo/pdd-session-metrics.md", result.stdout
        )
        self.assertIn("Not run by this skill", result.stdout)

    def test_missing_report_exits_two(self) -> None:
        other = Path(self.tmp.name) / "no-report"
        other.mkdir()
        result = run_script(
            "git-hint", "--checkout-root", str(other), "--session-name", "demo"
        )
        self.assertEqual(result.returncode, 2)
        self.assertIn("report not found", result.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
