#!/usr/bin/env python3
"""Install the autonomous-pdd-spec-kit skill and build its image.

Usage:
  setup.py [-g] [TARGET_DIR]

Installs the skill directory into `TARGET_DIR/.agents/skills/
autonomous-pdd-spec-kit/` (or `~/.agents/skills/autonomous-pdd-spec-kit/`
with `-g`), then builds the Docker image by calling `build_image.py`.

This skill depends on its sibling `autonomous-pdd`: SOP step 1 runs the
sibling's `create_project.py` (the checkout contract is shared and stays
exactly as-is), and the image recipe starts `FROM` the sibling's base image.
The install therefore refuses to proceed when the sibling skill is missing
from the same skills tree.

Run this from the epinoia repository checkout: `build_image.py` uses the
repository's `skills/` directory as its build context and needs the sibling
skill trees.

stdout carries the installed paths and the built image tags; errors and hints
go to stderr.

Exit codes: 0 success; 2 bad parameters; 3 an incomplete installation, a
missing sibling skill, a filesystem failure, or a failed image build.
"""

from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
from pathlib import Path

PROG = "setup.py"

SKILL_DIR = Path(__file__).resolve().parent.parent
SKILL_NAME = "autonomous-pdd-spec-kit"
SIBLING_NAME = "autonomous-pdd"

IGNORE_PATTERNS = shutil.ignore_patterns("__pycache__", "*.pyc", "*.pyo")


def die(status: int, message: str) -> None:
    print(f"{PROG}: {message}", file=sys.stderr)
    sys.exit(status)


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        prog=PROG,
        description="Install the autonomous-pdd-spec-kit skill and build its image.",
    )
    parser.add_argument(
        "-g",
        "--global",
        dest="global_install",
        action="store_true",
        help="install under the user's home instead of TARGET_DIR",
    )
    parser.add_argument(
        "target_dir",
        nargs="?",
        default="",
        help="project directory for a local install (default: current directory)",
    )
    args, extras = parser.parse_known_args(argv)
    if extras:
        die(2, f"unknown option: {extras[0]} (see --help)")
    return args


def install_root(args: argparse.Namespace) -> Path:
    if args.global_install:
        if args.target_dir:
            die(2, "TARGET_DIR cannot be combined with -g")
        return Path(os.path.expanduser("~")) / ".agents" / "skills"

    target = Path(args.target_dir) if args.target_dir else Path.cwd()
    if not target.is_dir():
        die(2, f"TARGET_DIR is not a directory: {target}")
    target = target.resolve()

    repo_root = SKILL_DIR.parent.parent
    if target == repo_root.resolve():
        die(
            2,
            f"TARGET_DIR is the skill's own repository ({repo_root}); "
            "choose the project to install into",
        )

    return target / ".agents" / "skills"


def check_sibling(skills_root: Path) -> None:
    sibling = skills_root / SIBLING_NAME
    if not (sibling / "scripts" / "create_project.py").is_file():
        die(
            3,
            f"this skill requires the sibling {SIBLING_NAME} skill at {sibling} "
            "(SOP step 1 runs its create_project.py, and the image builds FROM "
            f"its base image); install it first, for example: python3 "
            f"{shlex_quote(sibling_scripts_setup(skills_root))}",
        )


def sibling_scripts_setup(skills_root: Path) -> Path:
    return skills_root / SIBLING_NAME / "scripts" / "setup.py"


def shlex_quote(path: Path) -> str:
    import shlex

    return shlex.quote(str(path))


def copy_tree(source: Path, destination: Path) -> None:
    try:
        shutil.copytree(
            source,
            destination,
            dirs_exist_ok=True,
            ignore=IGNORE_PATTERNS,
        )
    except OSError as exc:
        die(3, f"failed to install into {destination}: {exc}")


def replace_tree(source: Path, destination: Path) -> None:
    """Replace a previous install; the destination is installer-owned."""
    try:
        if destination.is_symlink() or destination.is_file():
            destination.unlink()
        elif destination.exists():
            shutil.rmtree(destination)
    except OSError as exc:
        die(3, f"failed to replace the previous install at {destination}: {exc}")
    copy_tree(source, destination)


def install_skill(skills_root: Path) -> Path:
    destination = (skills_root / SKILL_NAME).absolute()
    resolved = destination.resolve()
    source = SKILL_DIR
    if resolved == source:
        print(f"{PROG}: skill already installed at {destination}", file=sys.stderr)
        return destination
    if resolved.is_relative_to(source) or source.is_relative_to(resolved):
        die(2, f"cannot install the skill into itself: {destination}")
    replace_tree(source, destination)
    return destination


def build_image() -> int:
    script = SKILL_DIR / "scripts" / "build_image.py"
    result = subprocess.run([sys.executable, str(script)], check=False)
    if result.returncode != 0:
        die(
            3,
            "the files are installed, but the image build failed "
            f"(exit {result.returncode}); fix the build and re-run {PROG}",
        )
    return 0


def main(argv: list[str]) -> int:
    args = parse_args(argv)

    skills_root = install_root(args)
    check_sibling(skills_root)
    skill_destination = install_skill(skills_root)

    print(f"Installed skill: {skill_destination}")

    return build_image()


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
