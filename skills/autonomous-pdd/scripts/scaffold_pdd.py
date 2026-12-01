#!/usr/bin/env python3
"""SOP step 2: scaffold the PDD project tree inside the checkout.

Usage:
  scaffold_pdd.py --checkout-root DIR --project-git-branch BRANCH \
      --rough-idea-path FILE [R2 parameter options]

Creates {checkout_root}/.agents/planning/{branch}/ with research/, design/,
implementation/, a copy of the rough idea, an empty idea-honing.md, and a
summary.md that starts with a "## Project parameters" section. It prints the
initial commit message on stdout; the host agent makes the commit.

All validation happens before any side effect: a missing checkout, a missing
or non-file rough idea, an invalid branch, or a non-empty project directory
exits 2 and creates nothing.
"""

from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
from pathlib import Path

PROG = "scaffold_pdd.py"


def die(status: int, message: str) -> None:
    print(f"{PROG}: {message}", file=sys.stderr)
    sys.exit(status)


def run_git(
    args: list[str], cwd: Path | None = None
) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["git", *args],
        cwd=None if cwd is None else str(cwd),
        capture_output=True,
        text=True,
        errors="surrogateescape",
        check=False,
    )


def positive_int(value: str) -> int:
    try:
        number = int(value)
    except ValueError as exc:
        raise argparse.ArgumentTypeError(
            f"expected a positive integer, got: {value}"
        ) from exc
    if number < 1:
        raise argparse.ArgumentTypeError(f"expected a positive integer, got: {value}")
    return number


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        prog=PROG,
        description="Scaffold the PDD project tree (SOP step 2).",
    )
    parser.add_argument("--checkout-root", default="")
    parser.add_argument("--project-git-branch", default="")
    parser.add_argument("--rough-idea-path", default="")
    parser.add_argument("--project-git-repo", default="")
    parser.add_argument("--harness", default="vibe")
    parser.add_argument("--max-design-review-rounds", type=positive_int, default=5)
    parser.add_argument("--max-impl-step-review-rounds", type=positive_int, default=5)
    parser.add_argument("--max-final-review-rounds", type=positive_int, default=3)
    parser.add_argument("--max-coding-rounds-per-coder", type=positive_int, default=2)
    parser.add_argument(
        "--max-review-rounds-per-reviewer", type=positive_int, default=3
    )
    parser.add_argument("--untracked-include", default="")
    parser.add_argument("--untracked-exclude", default="")
    parser.add_argument("--read-only-mount-paths", default="")
    parser.add_argument("--tools-mount-paths", default="")
    parser.add_argument("--git-user-name", default="")
    parser.add_argument("--git-user-email", default="")
    args, extras = parser.parse_known_args(argv)
    if extras:
        die(2, f"unknown option: {extras[0]} (see --help)")
    return args


def default_project_repo(fallback: str) -> str:
    if fallback:
        return fallback
    result = run_git(["rev-parse", "--show-toplevel"])
    if result.returncode != 0:
        return ""
    return result.stdout.strip()


def render_summary(args: argparse.Namespace, project_git_repo: str) -> str:
    values = [
        ("project_git_repo", project_git_repo),
        ("rough_idea_path", args.rough_idea_path),
        ("project_git_branch", args.project_git_branch),
        ("harness", args.harness),
        ("max_design_review_rounds", str(args.max_design_review_rounds)),
        ("max_impl_step_review_rounds", str(args.max_impl_step_review_rounds)),
        ("max_final_review_rounds", str(args.max_final_review_rounds)),
        ("max_coding_rounds_per_coder", str(args.max_coding_rounds_per_coder)),
        ("max_review_rounds_per_reviewer", str(args.max_review_rounds_per_reviewer)),
        ("checkout_root", args.checkout_root),
        ("untracked_include", args.untracked_include),
        ("untracked_exclude", args.untracked_exclude),
        ("read_only_mount_paths", args.read_only_mount_paths),
        ("tools_mount_paths", args.tools_mount_paths),
        ("git_user_name", args.git_user_name),
        ("git_user_email", args.git_user_email),
    ]
    lines = ["## Project parameters", ""]
    for name, value in values:
        lines.append(f"- {name}: {value or '(empty)'}")
    lines.append("")
    return "\n".join(lines)


def main(argv: list[str]) -> int:
    args = parse_args(argv)

    if not args.checkout_root:
        die(2, "--checkout-root is required (see --help)")
    if not args.project_git_branch:
        die(2, "--project-git-branch is required (see --help)")
    if not args.rough_idea_path:
        die(2, "--rough-idea-path is required (see --help)")

    checkout_root = Path(args.checkout_root)
    if not checkout_root.is_dir():
        die(2, f"checkout_root is not a directory: {checkout_root}")

    rough_idea = Path(args.rough_idea_path)
    if not rough_idea.is_file():
        die(2, f"rough_idea_path is missing or not a file: {rough_idea}")

    if shutil.which("git") is None:
        die(3, "git is required")
    ref = run_git(["check-ref-format", f"refs/heads/{args.project_git_branch}"])
    if ref.returncode != 0:
        die(2, f"invalid branch name: {args.project_git_branch}")

    top = run_git(["rev-parse", "--show-toplevel"], cwd=checkout_root)
    if top.returncode != 0 or os.path.realpath(top.stdout.strip()) != os.path.realpath(
        checkout_root
    ):
        die(
            2,
            f"checkout_root is not the root of a git working tree: "
            f"{checkout_root} (fix --checkout-root or remove the directory)",
        )
    current = run_git(["symbolic-ref", "--short", "-q", "HEAD"], cwd=checkout_root)
    current_branch = current.stdout.strip() if current.returncode == 0 else ""
    if current_branch != args.project_git_branch:
        die(
            2,
            f"checkout_root is on '{current_branch or 'detached HEAD'}', "
            f"expected '{args.project_git_branch}' "
            "(fix --checkout-root or remove the directory)",
        )

    project_dir = checkout_root / ".agents" / "planning" / args.project_git_branch
    if project_dir.exists():
        if not project_dir.is_dir():
            die(2, f"project_dir exists but is not a directory: {project_dir}")
        if any(project_dir.iterdir()):
            die(
                2,
                f"project_dir already exists and is not empty: {project_dir} "
                "(choose another branch or remove it)",
            )

    try:
        for name in ("research", "design", "implementation"):
            (project_dir / name).mkdir(parents=True, exist_ok=True)
        shutil.copyfile(rough_idea, project_dir / "rough-idea.md")
        (project_dir / "idea-honing.md").touch(exist_ok=True)
        project_git_repo = default_project_repo(args.project_git_repo)
        (project_dir / "summary.md").write_text(
            render_summary(args, project_git_repo), encoding="utf-8"
        )
    except OSError as exc:
        die(2, f"failed to create the project scaffold: {exc}")

    print(f"PDD project setup for {args.project_git_branch}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
