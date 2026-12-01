#!/usr/bin/env python3
"""Install the autonomous-pdd skill and its Vibe harness templates (R4).

Usage:
  setup.py [-g] [-harness HARNESS] [TARGET_DIR]

Installs the skill directory into `TARGET_DIR/.agents/skills/autonomous-pdd/`
(or `~/.agents/skills/autonomous-pdd/` with `-g`), and the harness-specific
templates into `TARGET_DIR/.vibe/autonomous-pdd/` (or
`~/.vibe/autonomous-pdd/` with `-g`), then builds the Docker image by calling
`build_image.py`.

The installed templates are the sources for the per-run configuration; the
active config is generated into `{checkout_root}.run/vibe/` by
`gen_container_config.py`, never installed statically.

Run this from the epinoia repository checkout: `build_image.py` uses the
repository's `skills/` directory as its build context and needs the sibling
`pdd`, `ponytail-review`, `codebase-summary`, and `lint-markdown` skill trees.

stdout carries the installed paths and the built image tags; errors and hints
go to stderr.

Exit codes: 0 success; 2 bad parameters or an unsupported harness; 3 an
incomplete installation, a filesystem failure, or a failed image build.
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
SKILL_NAME = "autonomous-pdd"

# Generated Python files never belong in an installed skill tree.
IGNORE_PATTERNS = shutil.ignore_patterns("__pycache__", "*.pyc", "*.pyo")


def die(status: int, message: str) -> None:
    print(f"{PROG}: {message}", file=sys.stderr)
    sys.exit(status)


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        prog=PROG,
        description="Install the autonomous-pdd skill and build its image (R4).",
    )
    parser.add_argument(
        "-g",
        "--global",
        dest="global_install",
        action="store_true",
        help="install under the user's home instead of TARGET_DIR",
    )
    parser.add_argument(
        "-harness",
        "--harness",
        default="vibe",
        help="agent CLI harness to install (only 'vibe' is supported)",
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


def install_roots(args: argparse.Namespace) -> tuple[Path, Path]:
    """Return the skills root and the harness config root."""
    if args.global_install:
        if args.target_dir:
            die(2, "TARGET_DIR cannot be combined with -g")
        home = Path(os.path.expanduser("~"))
        return home / ".agents" / "skills", home / ".vibe"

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

    return target / ".agents" / "skills", target / ".vibe"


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
        die(
            2,
            f"cannot install the skill into itself: {destination}",
        )
    replace_tree(source, destination)
    return destination


def install_harness(harness: str, vibe_root: Path) -> Path:
    source = (SKILL_DIR / "harness" / harness).resolve()
    if not source.is_dir():
        die(
            3,
            f"the skill installation is incomplete; missing harness templates: {source}",
        )
    destination = (vibe_root / SKILL_NAME).absolute()
    resolved = destination.resolve()
    if (
        resolved == source
        or resolved.is_relative_to(source)
        or source.is_relative_to(resolved)
    ):
        die(
            2,
            f"cannot install the harness templates into themselves: {destination}",
        )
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

    if args.harness != "vibe":
        die(2, f"unsupported harness: {args.harness} (only 'vibe' is supported)")

    skills_root, vibe_root = install_roots(args)
    skill_destination = install_skill(skills_root)
    harness_destination = install_harness(args.harness, vibe_root)

    print(f"Installed skill: {skill_destination}")
    print(f"Installed {args.harness} templates: {harness_destination}")

    return build_image()


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
