#!/usr/bin/env python3
"""SOP step 3a: generate the per-run Vibe container configuration (R6).

Usage:
  gen_container_config.py --checkout-root DIR --project-git-branch BRANCH \
      [R2 parameter options]

Writes the run directory sibling of the checkout, `{checkout_root}.run/`:
only its `vibe/` subtree (config.toml, agents/*.toml, manager-prompt.md) is
mounted into the container; `env.txt` (mode 600) sits beside it, unmounted,
so the API key is never a file inside the container. It is still a process
environment variable there, because Vibe needs it to call the API; the
unmounted file only removes the copyable file and the mounted-tree leak.
The file is written only when MISTRAL_API_KEY is set in the environment. A
host-only `params.json`
records the parameter set so the launcher can refuse a drifted invocation.

stdout carries the R6 env-var table for `docker run` (including the
`--add-dir` grants derived from read_only_mount_paths); progress, warnings,
hints and errors go to stderr.

Exit codes: 0 success; 2 bad parameters; 3 an incomplete skill installation
or a filesystem failure.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from collections.abc import Callable
from pathlib import Path
from typing import NoReturn

# Importing the shared helper must not leave a __pycache__ directory in the
# installed skill tree; that would be an unannotated generated file.
sys.dont_write_bytecode = True

from run_config import (  # noqa: E402
    CONTAINER_CHECKOUT,
    CONTAINER_SKILLS,
    VERDICT_SCRIPT,
    map_read_only_mounts,
    project_dir_for,
    run_dir_for,
    split_csv,
)

PROG = "gen_container_config.py"

PLACEHOLDER_RE = re.compile(r"\{\{([a-z0-9_]+)\}\}")

BASE_AGENT_TEMPLATES = {
    "pdd-manager": "pdd-manager.toml.tpl",
    "pdd-architect": "pdd-architect.toml.tpl",
    "pdd-coder": "pdd-coder.toml.tpl",
}

REVIEWER_TEMPLATE = "pdd-reviewer.toml.tpl"

# The two reviewer instances come from the same template (R7): only the
# name, description, scope, and model alias differ.
REVIEWER_VARIANTS = (
    {
        "reviewer_name": "pdd-reviewer-basic",
        "reviewer_display_name": "PDD Reviewer (basic)",
        "reviewer_description": (
            "Early code-review subagent: runs the basic rounds of each "
            "implementation step's review loop."
        ),
        "reviewer_scope": (
            "You review the basic rounds of each implementation step's "
            "review loop: at most floor(n/2) rounds, stopping as soon as a "
            "review ships. The Manager's task names the step and the round."
        ),
        "reviewer_model": "reviewer-basic",
    },
    {
        "reviewer_name": "pdd-reviewer-advanced",
        "reviewer_display_name": "PDD Reviewer (advanced)",
        "reviewer_description": (
            "Advanced review subagent: reviews the design, the late "
            "code-review rounds, and the final review."
        ),
        "reviewer_scope": (
            "You review the detailed design, the advanced rounds of each "
            "implementation step (the rounds after its basic loop ships or "
            "runs out), and the final review. The Manager's task names the "
            "review and the round."
        ),
        "reviewer_model": "reviewer-advanced",
    },
)


def die(status: int, message: str) -> NoReturn:
    print(f"{PROG}: {message}", file=sys.stderr)
    sys.exit(status)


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
        description="Generate the per-run Vibe container configuration (SOP 3a).",
    )
    parser.add_argument("--checkout-root", default="")
    parser.add_argument("--project-git-branch", default="")
    parser.add_argument("--harness", default="vibe")
    parser.add_argument("--max-design-review-rounds", type=positive_int, default=5)
    parser.add_argument("--max-impl-step-review-rounds", type=positive_int, default=5)
    parser.add_argument("--max-final-review-rounds", type=positive_int, default=3)
    parser.add_argument("--max-coding-rounds-per-coder", type=positive_int, default=2)
    parser.add_argument(
        "--max-review-rounds-per-reviewer", type=positive_int, default=3
    )
    parser.add_argument("--read-only-mount-paths", default="")
    args, extras = parser.parse_known_args(argv)
    if extras:
        die(2, f"unknown option: {extras[0]} (see --help)")
    return args


def normalize_checkout_root(raw: str) -> Path:
    while raw.endswith("/") and raw != "/":
        raw = raw[:-1]
    if raw == "/":
        die(2, "invalid --checkout-root: /")
    return Path(os.path.abspath(raw))


def render_mounts(mounts: list[tuple[str, str]]) -> str:
    lines = [
        "  - `/workspace` — read-write; the project checkout.",
        f"  - `{CONTAINER_SKILLS}` — read-only; baked skills: pdd, "
        "ponytail-review, codebase-summary.",
        "  - `/home/agent/.vibe` — read-write; this run's Vibe home (config, "
        "agents, session logs, export.json).",
        "  - `/home/agent/.m2` — read-write when the host provides it; Maven "
        "dependency cache.",
        "  - Tool config mounts appear under `/home/agent/` (read-only) when "
        "the host provides them.",
    ]
    for _, container_path in mounts:
        lines.append(f"  - `{container_path}` — read-only; reference material.")
    if not mounts:
        lines.append("  - No `/ro/*` read-only reference mounts in this run.")
    return "\n".join(lines)


def toml_escape(value: str) -> str:
    return value.replace("\\", "\\\\").replace('"', '\\"')


def render_template(
    template: Path, values: dict[str, str], escape: Callable[[str], str] | None = None
) -> str:
    try:
        text = template.read_text(encoding="utf-8")
    except OSError as exc:
        die(3, f"cannot read template {template}: {exc}")

    missing = sorted(
        {match.group(1) for match in PLACEHOLDER_RE.finditer(text)} - values.keys()
    )
    if missing:
        die(3, f"template {template} uses unknown placeholders: {', '.join(missing)}")

    def replace(match: re.Match[str]) -> str:
        value = values[match.group(1)]
        return escape(value) if escape is not None else value

    return PLACEHOLDER_RE.sub(replace, text)


def write_text(path: Path, text: str) -> None:
    try:
        path.write_text(text, encoding="utf-8")
    except OSError as exc:
        die(3, f"failed to write {path}: {exc}")


def write_private_file(path: Path, content: str) -> None:
    try:
        fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(content)
        os.chmod(path, 0o600)
    except OSError as exc:
        die(3, f"failed to write {path}: {exc}")


def run_git(args: list[str], cwd: Path) -> subprocess.CompletedProcess[str]:
    try:
        return subprocess.run(
            ["git", *args],
            cwd=str(cwd),
            capture_output=True,
            text=True,
            errors="surrogateescape",
            check=False,
        )
    except OSError as exc:
        die(3, f"cannot run git to check the env.txt placement: {exc}")


def check_env_placement(env_path: Path) -> None:
    """Refuse to leave a live key where an unrelated repository can commit it.

    The default checkout layout puts the run directory outside every work
    tree, but a custom checkout_root may sit inside a wrapper repository. In
    that case env.txt is untracked unless the wrapper ignores it, and a plain
    `git add -A` would stage the live API key.
    """
    run_dir = env_path.parent
    inside = run_git(["rev-parse", "--is-inside-work-tree"], run_dir)
    if inside.returncode != 0 or inside.stdout.strip() != "true":
        return
    ignored = run_git(["check-ignore", "-q", "--", env_path.name], run_dir)
    if ignored.returncode == 0:
        return

    top = run_git(["rev-parse", "--show-toplevel"], run_dir).stdout.strip()
    top_display = top or str(run_dir)
    try:
        env_path.unlink(missing_ok=True)
    except OSError as exc:
        print(
            f"{PROG}: warning: cannot remove the unsafe {env_path}: {exc}",
            file=sys.stderr,
        )
    die(
        2,
        f"{env_path} would be inside the git work tree {top_display} and is not "
        "ignored there; add '*.run/' or 'env.txt' to that repository's "
        ".gitignore, or move the checkout outside any git work tree, because "
        "env.txt holds the live MISTRAL_API_KEY (an existing env.txt was "
        "removed)",
    )


def write_env_file(run_dir: Path) -> None:
    env_path = run_dir / "env.txt"
    key = os.environ.get("MISTRAL_API_KEY", "")
    if not key:
        # A stale key from an earlier run must not survive; launch_container.py
        # re-checks the variable and fails before docker run anyway.
        try:
            env_path.unlink(missing_ok=True)
        except OSError as exc:
            die(3, f"failed to remove stale {env_path}: {exc}")
        print(
            f"{PROG}: warning: MISTRAL_API_KEY is not set; {env_path} was not "
            "written (launch_container.py will refuse to start the container)",
            file=sys.stderr,
        )
        return
    if "\n" in key or "\r" in key:
        die(2, "MISTRAL_API_KEY must not contain a newline")
    check_env_placement(env_path)
    write_private_file(env_path, f"MISTRAL_API_KEY={key}\n")


def env_var_table(
    project_dir: str,
    branch: str,
    args: argparse.Namespace,
    mounts: list[tuple[str, str]],
) -> str:
    container_paths = ",".join(container for _, container in mounts)
    if mounts:
        grants = " ".join(f"--add-dir {container}" for _, container in mounts)
        ro_value = f"`{container_paths}`"
        ro_meaning = (
            f"Read-only reference mounts; session grants: `{grants}` "
            "(one `--add-dir` per entry)"
        )
    else:
        # An empty value, not a placeholder: a consumer must never forward
        # a literal "(none)" as a path list.
        ro_value = ""
        ro_meaning = (
            "No read-only reference mounts: leave `PDD_RO_PATHS` empty (or "
            "unset) and add no `--add-dir` flags"
        )

    lines = [
        "| Env var | Value | Meaning |",
        "| --- | --- | --- |",
        f"| `PDD_PROJECT_DIR` | `{project_dir}` | PDD project directory |",
        f"| `PDD_CHECKOUT` | `{CONTAINER_CHECKOUT}` | "
        "Project checkout root (cwd of the session) |",
        f"| `PDD_BRANCH` | `{branch}` | Branch name |",
        f"| `PDD_RO_PATHS` | {ro_value} | {ro_meaning} |",
        f"| `PDD_MAX_DESIGN_REVIEW_ROUNDS` | "
        f"`{args.max_design_review_rounds}` | Design review budget |",
        f"| `PDD_MAX_IMPL_STEP_REVIEW_ROUNDS` | "
        f"`{args.max_impl_step_review_rounds}` | "
        "Per-implementation-step code review budget |",
        f"| `PDD_MAX_FINAL_REVIEW_ROUNDS` | `{args.max_final_review_rounds}` | "
        "Final review budget |",
        f"| `PDD_MAX_CODING_ROUNDS_PER_CODER` | "
        f"`{args.max_coding_rounds_per_coder}` | "
        "Coding rounds before the Coder instance is respawned |",
        f"| `PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER` | "
        f"`{args.max_review_rounds_per_reviewer}` | "
        "Review rounds before a Reviewer instance is respawned |",
        "| `GIT_AUTHOR_NAME`, `GIT_AUTHOR_EMAIL`, `GIT_COMMITTER_NAME`, "
        "`GIT_COMMITTER_EMAIL` | set by `launch_container.py` from "
        "`git_user_name` / `git_user_email` only when the checkout has no "
        "identity | Commit identity fallback |",
    ]
    return "\n".join(lines)


def main(argv: list[str]) -> int:
    args = parse_args(argv)

    if args.harness != "vibe":
        die(2, f"unsupported harness: {args.harness} (only 'vibe' is supported)")
    if not args.checkout_root:
        die(2, "--checkout-root is required (see --help)")
    if not args.project_git_branch:
        die(2, "--project-git-branch is required (see --help)")

    checkout_root = normalize_checkout_root(args.checkout_root)
    if not checkout_root.is_dir():
        die(2, f"checkout_root is not a directory: {checkout_root}")

    branch = args.project_git_branch
    project_dir = project_dir_for(branch)

    try:
        mounts = map_read_only_mounts(split_csv(args.read_only_mount_paths))
    except ValueError as exc:
        die(2, str(exc))

    template_root = Path(__file__).resolve().parent.parent / "harness" / "vibe"
    agents_template_root = template_root / "agents"
    templates = [agents_template_root / name for name in BASE_AGENT_TEMPLATES.values()]
    templates.append(agents_template_root / REVIEWER_TEMPLATE)
    templates.append(template_root / "config.toml.tpl")
    templates.append(template_root / "manager-prompt.md.tpl")
    missing_templates = [str(path) for path in templates if not path.is_file()]
    if missing_templates:
        die(
            3,
            "the skill installation is incomplete; missing harness templates: "
            + ", ".join(missing_templates),
        )

    values = {
        "project_dir": project_dir,
        "checkout": CONTAINER_CHECKOUT,
        "branch": branch,
        "mounts": render_mounts(mounts),
        "max_design_review_rounds": str(args.max_design_review_rounds),
        "max_impl_step_review_rounds": str(args.max_impl_step_review_rounds),
        "max_final_review_rounds": str(args.max_final_review_rounds),
        "max_coding_rounds_per_coder": str(args.max_coding_rounds_per_coder),
        "max_review_rounds_per_reviewer": str(args.max_review_rounds_per_reviewer),
        "verdict_script": VERDICT_SCRIPT,
    }

    run_dir = run_dir_for(checkout_root)
    vibe_dir = run_dir / "vibe"
    agents_dir = vibe_dir / "agents"
    for directory in (vibe_dir, agents_dir):
        try:
            directory.mkdir(parents=True, exist_ok=True)
        except OSError as exc:
            die(3, f"cannot create the run directory {directory}: {exc}")

    write_text(
        vibe_dir / "config.toml",
        render_template(template_root / "config.toml.tpl", values),
    )
    for agent_name, template_name in BASE_AGENT_TEMPLATES.items():
        write_text(
            agents_dir / f"{agent_name}.toml",
            render_template(agents_template_root / template_name, values, toml_escape),
        )
    for variant in REVIEWER_VARIANTS:
        write_text(
            agents_dir / f"{variant['reviewer_name']}.toml",
            render_template(
                agents_template_root / REVIEWER_TEMPLATE,
                {**values, **variant},
                toml_escape,
            ),
        )
    write_text(
        vibe_dir / "manager-prompt.md",
        render_template(template_root / "manager-prompt.md.tpl", values),
    )

    params = {
        "project_git_branch": branch,
        "max_design_review_rounds": args.max_design_review_rounds,
        "max_impl_step_review_rounds": args.max_impl_step_review_rounds,
        "max_final_review_rounds": args.max_final_review_rounds,
        "max_coding_rounds_per_coder": args.max_coding_rounds_per_coder,
        "max_review_rounds_per_reviewer": args.max_review_rounds_per_reviewer,
        "read_only_mount_paths": split_csv(args.read_only_mount_paths),
    }
    write_text(
        run_dir / "params.json", json.dumps(params, indent=2, sort_keys=True) + "\n"
    )

    write_env_file(run_dir)

    print(env_var_table(project_dir, branch, args, mounts))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
