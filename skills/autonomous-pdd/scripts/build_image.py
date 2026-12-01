#!/usr/bin/env python3
"""Build the autonomous-pdd container image (R4/R5).

Usage: build_image.py

Builds with the repository's `skills/` directory as the Docker context and
`skills/autonomous-pdd/assets/Dockerfile` as the recipe, then tags the result
`autonomous-pdd:v{VERSION}` and `autonomous-pdd:latest`. Docker's build
progress is forwarded to stderr; stdout carries the built tags, one per line.

The Vibe pin lives in the Dockerfile's `VIBE_VERSION` ARG; this script does
not duplicate it. One-off overrides use Docker's native flag:
`docker build --build-arg VIBE_VERSION=...`.

Exit codes: 0 success; 2 a usage error; 3 missing docker, an incomplete skill
installation, or a failed build.
"""

from __future__ import annotations

import argparse
import shutil
import subprocess
import sys
from pathlib import Path

# Importing the shared helper must not leave a __pycache__ directory in the
# installed skill tree; that would be an unannotated generated file.
sys.dont_write_bytecode = True

from run_config import DEFAULT_IMAGE  # noqa: E402

PROG = "build_image.py"

# The skill's image version. Keep SKILL.md's metadata version in step with it.
VERSION = "0.1.0"

SCRIPT_DIR = Path(__file__).resolve().parent
SKILL_DIR = SCRIPT_DIR.parent
SKILLS_DIR = SKILL_DIR.parent
DOCKERFILE = SKILL_DIR / "assets" / "Dockerfile"

# The skills and scripts the Dockerfile COPYs from the build context.
REQUIRED_CONTEXT = (
    SKILLS_DIR / "pdd",
    SKILLS_DIR / "ponytail-review",
    SKILLS_DIR / "codebase-summary",
    SKILLS_DIR / "lint-markdown",
    SCRIPT_DIR / "verdict.py",
    SCRIPT_DIR / "run_manager.py",
)


def die(status: int, message: str) -> None:
    print(f"{PROG}: {message}", file=sys.stderr)
    sys.exit(status)


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        prog=PROG,
        description="Build the autonomous-pdd Docker image (R4).",
    )
    return parser.parse_args(argv)


def check_installation() -> None:
    missing = [
        str(path) for path in (DOCKERFILE, *REQUIRED_CONTEXT) if not path.exists()
    ]
    if missing:
        die(
            3,
            "the skill installation is incomplete; missing: " + ", ".join(missing),
        )


def build_command(version_tag: str) -> list[str]:
    return [
        "docker",
        "build",
        "-f",
        str(DOCKERFILE),
        "-t",
        version_tag,
        "-t",
        DEFAULT_IMAGE,
        str(SKILLS_DIR),
    ]


def main(argv: list[str]) -> int:
    parse_args(argv)

    if shutil.which("docker") is None:
        die(3, "docker is required")

    check_installation()

    version_tag = f"autonomous-pdd:v{VERSION}"
    # Docker's progress is diagnostic, not the result: keep stdout for the
    # tags so a caller can consume the built image references directly.
    result = subprocess.run(
        build_command(version_tag),
        stdout=sys.stderr,
        check=False,
    )
    if result.returncode != 0:
        die(3, f"docker build failed (exit {result.returncode})")

    print(version_tag)
    print(DEFAULT_IMAGE)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
