#!/usr/bin/env python3
"""Build the autonomous-pdd-spec-kit container image.

Usage: build_image.py

Builds with the repository's `skills/` directory as the Docker context and
`skills/autonomous-pdd-spec-kit/assets/Dockerfile` as the recipe, then tags
the result `autonomous-pdd-spec-kit:v{VERSION}` and
`autonomous-pdd-spec-kit:latest`. The recipe starts `FROM` the
`autonomous-pdd` base image, so the base image must exist first: build it
with the sibling skill's `setup.py` (the error message names the exact
command). Docker's build progress is forwarded to stderr; stdout carries the
built tags, one per line.

The specify-cli pin lives in the Dockerfile's `SPECIFY_CLI_VERSION` ARG;
this script does not duplicate it. One-off overrides use Docker's native
flag: `docker build --build-arg SPECIFY_CLI_VERSION=...`.

Exit codes: 0 success; 2 a usage error; 3 missing docker, a missing base
image, an incomplete skill installation, or a failed build.
"""

from __future__ import annotations

import argparse
import shlex
import shutil
import subprocess
import sys
from pathlib import Path

sys.dont_write_bytecode = True

from run_config import DEFAULT_IMAGE  # noqa: E402

PROG = "build_image.py"

# The skill's image version. Keep SKILL.md's metadata version in step with it.
VERSION = "0.1.0"

BASE_IMAGE = "autonomous-pdd:latest"

SCRIPT_DIR = Path(__file__).resolve().parent
SKILL_DIR = SCRIPT_DIR.parent
SKILLS_DIR = SKILL_DIR.parent
DOCKERFILE = SKILL_DIR / "assets" / "Dockerfile"

# The trees the Dockerfile COPYs from the build context.
REQUIRED_CONTEXT = (
    SKILL_DIR / "workflow",
    SKILL_DIR / "personas",
    SCRIPT_DIR / "run_workflow.py",
)


def die(status: int, message: str) -> None:
    print(f"{PROG}: {message}", file=sys.stderr)
    sys.exit(status)


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        prog=PROG,
        description="Build the autonomous-pdd-spec-kit Docker image.",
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


def check_base_image() -> None:
    result = subprocess.run(
        ["docker", "image", "inspect", BASE_IMAGE],
        capture_output=True,
        text=True,
        check=False,
    )
    if result.returncode != 0:
        base_setup = SKILLS_DIR / "autonomous-pdd" / "scripts" / "setup.py"
        die(
            3,
            f"the base image {BASE_IMAGE} was not found; build it first with: "
            f"python3 {shlex.quote(str(base_setup))}",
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
    check_base_image()

    version_tag = f"autonomous-pdd-spec-kit:v{VERSION}"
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
