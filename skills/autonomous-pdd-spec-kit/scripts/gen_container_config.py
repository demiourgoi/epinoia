#!/usr/bin/env python3
"""SOP step 3a: generate the per-run container configuration.

Usage:
  gen_container_config.py --checkout-root DIR --project-git-branch BRANCH \
      [parameter options]

Writes the run directory sibling of the checkout, `{checkout_root}.run/`,
holding only the host-only `params.json` parameter record: the launcher
refuses a drifted invocation, and the container needs no generated config
because the workflow, the personas, and the harness tool policies are baked
into the image. The generator never reads `MISTRAL_API_KEY` and writes no key
file: the launcher reads `~/.mistral_key` and passes the variable by name
(`--env MISTRAL_API_KEY`). A leftover `env.txt` or `vibe/` tree from an
autonomous-pdd run is removed on regeneration, with a warning instead of a
failure when it cannot be.

stdout carries the env-var table for `docker run`; progress, warnings, and
errors go to stderr.

Exit codes: 0 success; 2 bad parameters; 3 a filesystem failure.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from pathlib import Path
from typing import NoReturn

sys.dont_write_bytecode = True

from run_config import (  # noqa: E402
    DEFAULT_REVIEWER_MODEL,
    project_dir_for,
    run_dir_for,
    split_csv,
    map_read_only_mounts,
)

PROG = "gen_container_config.py"

STALE_RUN_ENTRIES = ("env.txt", "vibe")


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
        description="Generate the per-run container configuration (SOP 3a).",
    )
    parser.add_argument("--checkout-root", default="")
    parser.add_argument("--project-git-branch", default="")
    parser.add_argument("--max-design-review-rounds", type=positive_int, default=5)
    parser.add_argument("--max-impl-step-review-rounds", type=positive_int, default=5)
    parser.add_argument("--max-final-review-rounds", type=positive_int, default=3)
    parser.add_argument("--reviewer-model", default=DEFAULT_REVIEWER_MODEL)
    parser.add_argument("--enable-final-gate", action="store_true")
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


def remove_stale_entries(run_dir: Path) -> None:
    """Delete artifacts of an older or sibling-skill run layout.

    This skill's run directory holds only `params.json`: the key never lived
    here, but an `env.txt` from a very old autonomous-pdd version did, and a
    `vibe/` tree belongs to the autonomous-pdd skill's layout, not this one.
    Both are unlinked so a shared checkout cannot carry two run layouts; a
    failed unlink only warns, because regeneration must never be blocked by
    a stale artefact.
    """
    import shutil

    for name in STALE_RUN_ENTRIES:
        path = run_dir / name
        try:
            if path.is_dir():
                shutil.rmtree(path)
            else:
                path.unlink()
        except FileNotFoundError:
            continue
        except OSError as exc:
            print(
                f"{PROG}: warning: cannot remove the stale {path} ({exc})",
                file=sys.stderr,
            )
            continue
        print(f"{PROG}: removed stale {path}", file=sys.stderr)


def env_var_table(
    project_dir: str,
    branch: str,
    args: argparse.Namespace,
    mounts: list[tuple[str, str]],
) -> str:
    container_paths = ",".join(container for _, container in mounts)
    if mounts:
        ro_value = f"`{container_paths}`"
        ro_meaning = "Read-only reference mounts at /ro/*"
    else:
        ro_value = ""
        ro_meaning = (
            "No read-only reference mounts: leave `PDD_RO_PATHS` empty (or unset)"
        )

    lines = [
        "| Env var | Value | Meaning |",
        "| --- | --- | --- |",
        f"| `PDD_PROJECT_DIR` | `{project_dir}` | PDD project directory |",
        "| `PDD_CHECKOUT` | `/workspace` | Project checkout root (cwd of the workflow engine) |",
        f"| `PDD_BRANCH` | `{branch}` | Branch name |",
        f"| `PDD_RO_PATHS` | {ro_value} | {ro_meaning} |",
        f"| `PDD_MAX_DESIGN_REVIEW_ROUNDS` | `{args.max_design_review_rounds}` | Design review budget |",
        f"| `PDD_MAX_IMPL_STEP_REVIEW_ROUNDS` | `{args.max_impl_step_review_rounds}` | Per-implementation-step code review budget |",
        f"| `PDD_MAX_FINAL_REVIEW_ROUNDS` | `{args.max_final_review_rounds}` | Final review budget |",
        f"| `PDD_REVIEWER_MODEL` | `{args.reviewer_model}` | opencode model for the review steps |",
        f"| `PDD_ENABLE_FINAL_GATE` | `{'true' if args.enable_final_gate else 'false'}` | Human gate before the final review |",
        "| `GIT_AUTHOR_NAME`, `GIT_AUTHOR_EMAIL`, `GIT_COMMITTER_NAME`, `GIT_COMMITTER_EMAIL` | set by `launch_container.py` from `git_user_name` / `git_user_email` only when the checkout has no identity | Commit identity fallback |",
    ]
    return "\n".join(lines)


def main(argv: list[str]) -> int:
    args = parse_args(argv)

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

    run_dir = run_dir_for(checkout_root)
    try:
        run_dir.mkdir(parents=True, exist_ok=True)
    except OSError as exc:
        die(3, f"cannot create the run directory {run_dir}: {exc}")

    remove_stale_entries(run_dir)

    params = {
        "project_git_branch": branch,
        "max_design_review_rounds": args.max_design_review_rounds,
        "max_impl_step_review_rounds": args.max_impl_step_review_rounds,
        "max_final_review_rounds": args.max_final_review_rounds,
        "reviewer_model": args.reviewer_model,
        "enable_final_gate": args.enable_final_gate,
        "read_only_mount_paths": split_csv(args.read_only_mount_paths),
    }
    try:
        (run_dir / "params.json").write_text(
            json.dumps(params, indent=2, sort_keys=True) + "\n", encoding="utf-8"
        )
    except OSError as exc:
        die(3, f"failed to write {run_dir / 'params.json'}: {exc}")

    print(env_var_table(project_dir, branch, args, mounts))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
