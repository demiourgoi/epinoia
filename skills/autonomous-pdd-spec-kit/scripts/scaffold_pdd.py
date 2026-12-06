#!/usr/bin/env python3
"""SOP step 2: scaffold the PDD project tree inside the checkout.

Usage:
  scaffold_pdd.py --checkout-root DIR --project-git-branch BRANCH \
      --rough-idea-path FILE [parameter options]

Creates {checkout_root}/.agents/planning/{branch}/ with research/, design/,
implementation/, a copy of the rough idea, an empty idea-honing.md, a
summary.md that starts with a "## Project parameters" section, and the
run-context.md contract file every workflow step prompt tells its agent to
read first. It prints the initial commit message on stdout; the host agent
makes the commit.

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

sys.dont_write_bytecode = True

from run_config import CONTAINER_CHECKOUT, positive_int  # noqa: E402

PROG = "scaffold_pdd.py"

PERSONAS = ("architect", "coder", "reviewer")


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


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        prog=PROG,
        description="Scaffold the PDD project tree (SOP step 2).",
    )
    parser.add_argument("--checkout-root", default="")
    parser.add_argument("--project-git-branch", default="")
    parser.add_argument("--rough-idea-path", default="")
    parser.add_argument("--project-git-repo", default="")
    parser.add_argument("--max-design-review-rounds", type=positive_int, default=5)
    parser.add_argument("--max-impl-step-review-rounds", type=positive_int, default=5)
    parser.add_argument("--max-final-review-rounds", type=positive_int, default=3)
    parser.add_argument("--reviewer-model", default="mistral/zai-glm-5-3#max")
    parser.add_argument("--coder-model", default="deepseek-v4-1-flash-1017")
    parser.add_argument("--coder-thinking", default="max")
    parser.add_argument("--enable-final-gate", action="store_true")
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
        ("orchestrator", "spec-kit workflow autonomous-pdd-spec-kit"),
        ("max_design_review_rounds", str(args.max_design_review_rounds)),
        ("max_impl_step_review_rounds", str(args.max_impl_step_review_rounds)),
        ("max_final_review_rounds", str(args.max_final_review_rounds)),
        ("reviewer_model", args.reviewer_model),
        ("coder_model", args.coder_model),
        ("coder_thinking", args.coder_thinking),
        ("enable_final_gate", "true" if args.enable_final_gate else "false"),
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


def render_run_context(args: argparse.Namespace, project_dir: Path) -> str:
    """The contract file every step prompt tells its agent to read first.

    It carries the run parameters, the artifact layout, the commit grammar
    with its idempotency rule, and the verdict contract, so the persona
    files stay generic and no step prompt duplicates the rules.
    """
    branch = args.project_git_branch
    return f"""# Run context

This file is the contract between the workflow steps. Read it fully before
doing any work, then follow your persona file. Nothing passes in-context
between steps: every step reconstructs its state from this file, the PDD
artifacts, and `git log`.

## Parameters

- Branch (also the PDD project name): `{branch}`
- PDD project directory: `{project_dir}`
- Review budgets: design review at most
  {args.max_design_review_rounds} round(s); code review at most
  {args.max_impl_step_review_rounds} round(s) per implementation step;
  final review at most {args.max_final_review_rounds} round(s).
- Reviewer model (opencode): `{args.reviewer_model or "(default)"}`
- Human gate before the final review:
  {"enabled" if args.enable_final_gate else "disabled"}

## Unattended preamble

You must complete this task fully unattended. No human will answer questions
or approve actions mid-run. When information is missing, choose the most
conservative reasonable interpretation, record the assumption in the
artifact you are writing, and continue. Never push, fetch, create branches,
or rewrite history; never run interactive commands; never wait for input.

## Artifact layout

- `{project_dir}/rough-idea.md` — the idea being implemented.
- `{project_dir}/idea-honing.md` — requirements clarification (you answer
  open questions yourself, marking each answer as an assumption).
- `{project_dir}/research/` — research notes.
- `{project_dir}/design/detailed-design.md` — the detailed design.
- `{project_dir}/design/detailed-design-review-v{{N}}.md` — design review
  round N; the reviewer writes the file, the coder writes the matching
  rebuttal in the same file's `## Rebuttal` section or a
  `-rebuttal.md` sidecar. A reviewer writing round N must first read
  every earlier review file for the same artifact and its rebuttal: you
  are a fresh instance with no memory of the earlier rounds, the files
  are your memory, and a finding already rebutted with evidence must not
  be repeated.
- `{project_dir}/implementation/plan.md` — the implementation plan with a
  `- [ ]` checkbox per step.
- `{project_dir}/implementation/review-{{K}}.md` — code review artifacts,
  numbered K in creation order across the whole phase.
- `{project_dir}/implementation/final-review-v{{N}}.md` — final review
  round N.
- `{project_dir}/summary.md` — the run record; append only, never rewrite
  existing sections.

## Commit grammar

Commit inside the checkout only, and only with these messages (check
`git log --oneline` first; if the exact message is already present, the
work is already committed and committing again MUST be skipped):

- `PDD intake for {branch}` — summary, idea honing, research.
- `PDD design for {branch}` — detailed design and implementation plan.
- `PDD design review round {{N}}` — the Nth design review round's artifacts
  and fixes.
- `PDD implementation step {{N}}: {{title}}` — one plan step, N and title
  from the plan's checkbox list.
- `PDD code review {{K}}` — the Kth code review artifact and its fixes.
- `PDD final review round {{N}}` — the Nth final review round.
- `PDD PR summary` — the `## PR summary` section in summary.md.

Stage with `git add -A` plus `git add -f {project_dir}`; never amend, never
rebase, never push.

## Verdict contract

A step asked for a verdict MUST end its reply with exactly one final line:

- `VERDICT: READY` — the reviewed work is acceptable as-is.
- `VERDICT: BLOCKED` — findings must be fixed first; the findings are in the
  review artifact.

A step asked for progress MUST end with exactly one final line:

- `STEP` — one implementation step was completed and committed.
- `DONE` — no unchecked plan steps remain; nothing was changed.

## Markdown hygiene

Run the lint-markdown skill (bare command form:
`npx -y markdownlint-cli2 <file>`) on every Markdown file you write or edit,
fix its findings, and continue.
"""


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

    # Installation completeness is checked before any git or filesystem work,
    # so a broken install never gets as far as touching the checkout.
    for persona in PERSONAS:
        persona_file = (
            Path(__file__).resolve().parent.parent / "personas" / f"{persona}.md"
        )
        if not persona_file.is_file():
            die(
                3,
                "the skill installation is incomplete; missing persona file: "
                f"personas/{persona}.md",
            )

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

    container_project_dir = (
        Path(CONTAINER_CHECKOUT, ".agents", "planning") / args.project_git_branch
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
        (project_dir / "run-context.md").write_text(
            render_run_context(args, container_project_dir),
            encoding="utf-8",
        )
    except OSError as exc:
        die(2, f"failed to create the project scaffold: {exc}")

    print(f"PDD project setup for {args.project_git_branch}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
