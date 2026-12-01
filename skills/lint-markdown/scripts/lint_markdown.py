#!/usr/bin/env python3
"""Lint one Markdown file with mermaid-lint and markdownlint-cli2.

Usage: lint_markdown.py <markdown_path>

Both linters run through `npx -y`, so the file is checked exactly as an agent
would check it after an edit. The two reports go to stdout; one line of
progress per linter goes to stderr. The exit status is 0 only when both
linters pass:

  0  both linters pass
  1  at least one linter reported findings
  2  usage error, or a linter could not run (for example, npx is missing)

mermaid-lint checks the fenced ```mermaid blocks: a block that does not parse
is an error, and its warnings flag legacy syntax such as `graph` instead of
`flowchart`. markdownlint-cli2 checks the whole document: structure, lists,
code fences, and line length.

Deliberately absent: any `markdownlint-cli2` configuration of our own. The
linter discovers `.markdownlint-cli2.*`, `.markdownlint.*`, and
`package.json` configurations from the linted file's directory upwards, so a
target project's rules apply unchanged. Run the checker from the project's
root so its config is found.
"""

import os
import shutil
import subprocess
import sys
from pathlib import Path

MERMAID_LINT = ["npx", "-y", "@mermaid-lint/cli", "mermaid-lint"]
MARKDOWNLINT = ["npx", "-y", "markdownlint-cli2"]

PASS = 0
FINDINGS = 1
FAILURE = 2


def parse_args(argv: list[str]) -> Path:
    if len(argv) != 2 or argv[1] in ("-h", "--help"):
        print("usage: lint_markdown.py <markdown_path>", file=sys.stderr)
        raise SystemExit(FAILURE)
    path = Path(argv[1])
    if not path.is_file():
        print(f"error: markdown file not found: {path}", file=sys.stderr)
        raise SystemExit(FAILURE)
    return path.resolve()


def require_npx() -> None:
    if shutil.which("npx") is None:
        print(
            "error: npx is required but was not found on PATH. "
            "Install Node.js (which ships npx) and make sure it is on PATH, "
            "then re-run this command.",
            file=sys.stderr,
        )
        raise SystemExit(FAILURE)


def run_linter(name: str, command: list[str], path: Path) -> int:
    """Run one linter on path, passing its report through, and return its rc."""
    print(f"{name}: linting {path}", file=sys.stderr)
    try:
        result = subprocess.run(  # noqa: S603 - fixed argv, no shell
            [*command, str(path)],
            stdout=subprocess.PIPE,
            text=True,
            env=os.environ,
        )
    except OSError as exc:
        print(f"error: could not run {name}: {exc}", file=sys.stderr)
        return FAILURE
    report = result.stdout.rstrip("\n")
    if report:
        print(report)
    # Exit status 1 is findings, and 2 is a usage or IO error; anything else
    # (a crash, a killed process, npx failing to fetch the package) means the
    # check did not run, which must not pass silently.
    if result.returncode in (PASS, FINDINGS):
        return result.returncode
    print(
        f"error: {name} did not complete (exit {result.returncode})",
        file=sys.stderr,
    )
    return FAILURE


def summarize(message: str) -> None:
    print(f"lint-markdown: {message}", file=sys.stderr)


def main(argv: list[str]) -> int:
    path = parse_args(argv)
    require_npx()
    mermaid_rc = run_linter("mermaid-lint", MERMAID_LINT, path)
    markdown_rc = run_linter("markdownlint-cli2", MARKDOWNLINT, path)
    statuses = (mermaid_rc, markdown_rc)
    if FAILURE in statuses:
        summarize("FAILED, a linter could not complete")
        return FAILURE
    if FINDINGS in statuses:
        summarize("FAILED, fix the findings above")
        return FINDINGS
    summarize(f"OK, {path.name} passes both linters")
    return PASS


if __name__ == "__main__":
    sys.exit(main(sys.argv))
