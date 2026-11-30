#!/usr/bin/env python3
"""Container entrypoint: start the Manager session (R5).

Usage: run_manager.py   (no arguments)

The R6 env vars configure the session: `PDD_CHECKOUT` is the project checkout
and the session's working directory (default `/workspace`), and
`PDD_RO_PATHS` is a comma-separated list of read-only reference directories,
each becoming one `--add-dir` grant. The baked `/opt/skills` directory is
always granted too, so the verdict script and skill files are inside the
session's working-directory set. The Manager prompt and the run export
live in the mounted Vibe home.

The Vibe session runs in programmatic streaming mode so `docker logs -f`
shows progress from the first message. stdout and stderr are inherited.
Failures before exec exit 3; Vibe's own exit codes (0-3) propagate.
"""

from __future__ import annotations

import os
import sys

PROG = "run_manager.py"

CONTAINER_CHECKOUT = "/workspace"
CONTAINER_SKILLS = "/opt/skills"
VIBE_HOME = "/home/agent/.vibe"
MANAGER_PROMPT = f"{VIBE_HOME}/manager-prompt.md"
MANAGER_AGENT = "pdd-manager"
# Bounds one launch. A run that hits the bound stops cleanly; re-running the
# launcher resumes from the artifacts on disk (the Manager prompt's resume
# clause). Review loops are bounded separately by the max_*_review_rounds
# parameters.
MAX_TURNS = 400


def die(status: int, message: str) -> int:
    print(f"{PROG}: {message}", file=sys.stderr)
    return status


def split_paths(raw: str) -> list[str]:
    return [item.strip() for item in raw.split(",") if item.strip()]


def vibe_argv(ro_paths: list[str]) -> list[str]:
    argv = ["vibe", "--agent", MANAGER_AGENT, "--trust", "--output", "streaming"]
    # The baked skills hold the verdict script; granting them keeps bash calls
    # that run it inside the session's working-directory set.
    argv.extend(["--add-dir", CONTAINER_SKILLS])
    for path in ro_paths:
        argv.extend(["--add-dir", path])
    argv.extend(
        [
            "--output-dir",
            VIBE_HOME,
            "--prompt-file",
            MANAGER_PROMPT,
            "--max-turns",
            str(MAX_TURNS),
        ]
    )
    return argv


def main() -> int:
    checkout = os.environ.get("PDD_CHECKOUT") or CONTAINER_CHECKOUT
    if not os.path.isdir(checkout):
        return die(3, f"PDD_CHECKOUT is not a directory: {checkout}")

    ro_paths = split_paths(os.environ.get("PDD_RO_PATHS", ""))
    argv = vibe_argv(ro_paths)

    try:
        os.chdir(checkout)
    except OSError as exc:
        return die(3, f"cannot enter the project checkout {checkout}: {exc}")

    print(
        f"{PROG}: starting {MANAGER_AGENT} in {checkout} "
        f"({len(ro_paths)} read-only dirs, max {MAX_TURNS} turns)",
        file=sys.stderr,
    )
    try:
        os.execvp(argv[0], argv)
    except FileNotFoundError:
        return die(3, "vibe is not installed on PATH; rebuild the image")
    except OSError as exc:
        return die(3, f"cannot start vibe: {exc}")


if __name__ == "__main__":
    sys.exit(main())
