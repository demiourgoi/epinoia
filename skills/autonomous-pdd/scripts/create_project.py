#!/usr/bin/env python3
"""SOP step 1: create or verify the local project checkout.

Usage:
  create_project.py --project-git-branch BRANCH [options]

stdout carries the absolute checkout path on success; progress, hints and
errors go to stderr.

Exit codes: 0 success; 2 bad parameters or an unsafe/failed git operation;
3 missing tool or no resolvable git identity.

A new checkout is cloned with `git clone --no-local` (a real file copy),
switched to the requested branch (created when new), and then receives the
source's untracked, non-ignored files plus `untracked_include`, minus
`untracked_exclude`. An existing checkout is verified (git working tree, on
the requested branch, clean) and receives the same untracked copy from a
local source; it is never re-cloned.
"""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Optional

# Importing the shared helper must not leave a __pycache__ directory in the
# installed skill tree; that would be an unannotated generated file.
sys.dont_write_bytecode = True

from git_identity import resolve_git_identity

PROG = "create_project.py"

REMOTE_URL_RE = re.compile(r"^[A-Za-z][A-Za-z0-9+.-]*://")
SCP_URL_RE = re.compile(r"^[^/@:]+@[^/:]+:")


def die(status: int, message: str) -> None:
    print(f"{PROG}: {message}", file=sys.stderr)
    sys.exit(status)


def run_git(
    args: list[str], cwd: Optional[Path] = None
) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["git", *args],
        cwd=None if cwd is None else str(cwd),
        capture_output=True,
        text=True,
        check=False,
    )


def git_stdout(args: list[str], cwd: Optional[Path] = None) -> str:
    result = run_git(args, cwd=cwd)
    if result.returncode != 0:
        return ""
    return result.stdout.strip()


# Git chatter must never reach stdout: stdout is only the checkout path.
def run_git_streaming(args: list[str], cwd: Optional[Path] = None) -> int:
    return subprocess.run(
        ["git", *args],
        cwd=None if cwd is None else str(cwd),
        stdout=sys.stderr,
        stderr=sys.stderr,
        check=False,
    ).returncode


def is_remote_url(value: str) -> bool:
    return bool(REMOTE_URL_RE.match(value) or SCP_URL_RE.match(value))


def split_csv(raw: str) -> list[str]:
    return [item.strip() for item in raw.split(",") if item.strip()]


def normalize_rel_path(path: str) -> str:
    if path.startswith("./"):
        path = path[2:]
    path = path.lstrip("/")
    path = path.rstrip("/")
    return path


def is_excluded(rel: str, excludes: list[str]) -> bool:
    return any(rel == exclude or rel.startswith(exclude + "/") for exclude in excludes)


def git_z_paths(args: list[str], cwd: Path) -> list[str]:
    result = subprocess.run(
        ["git", *args],
        cwd=str(cwd),
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    if result.returncode != 0:
        return []
    return [os.fsdecode(entry) for entry in result.stdout.split(b"\0") if entry]


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        prog=PROG,
        description="Create or verify the local project checkout (SOP step 1).",
    )
    parser.add_argument("--project-git-repo", default="")
    parser.add_argument("--project-git-branch", default="")
    parser.add_argument("--checkout-root", default="")
    parser.add_argument("--untracked-include", default="")
    parser.add_argument("--untracked-exclude", default="")
    parser.add_argument("--git-user-name", default="")
    parser.add_argument("--git-user-email", default="")
    args, extras = parser.parse_known_args(argv)
    if extras:
        die(2, f"unknown option: {extras[0]} (see --help)")
    return args


def verify_existing_checkout(root: Path, branch: str) -> None:
    if not root.is_dir():
        die(2, f"checkout_root exists but is not a directory: {root}")

    inside = run_git(["rev-parse", "--is-inside-work-tree"], cwd=root)
    if inside.returncode != 0 or inside.stdout.strip() != "true":
        die(
            2,
            f"checkout_root exists but is not a git working tree: {root} "
            "(fix --checkout-root or remove the directory)",
        )

    current = git_stdout(["symbolic-ref", "--short", "-q", "HEAD"], cwd=root)
    if current != branch:
        shown = current or "detached HEAD"
        die(
            2,
            f"checkout_root is on '{shown}', expected '{branch}' "
            "(fix --checkout-root or remove the directory)",
        )

    status = run_git(["status", "--porcelain"], cwd=root)
    if status.returncode != 0:
        die(2, f"cannot read git status in {root}")
    if status.stdout.strip():
        run_dir = Path(f"{root}.run")
        if run_dir.exists():
            die(
                2,
                f"checkout_root is dirty and {run_dir} exists: this looks like an "
                "interrupted run; resume by re-running launch_container.py only, "
                "do not re-run create_project.py",
            )
        die(
            2,
            f"checkout_root is dirty: commit or stash the changes in {root} first "
            "(untracked files copied by create_project.py count; the PDD setup "
            "commit, the next SOP step, clears them)",
        )


def check_source_clean(source_root: Path) -> None:
    status = run_git(
        ["status", "--porcelain", "--untracked-files=no"], cwd=source_root
    )
    if status.returncode != 0:
        die(2, f"cannot read git status in {source_root}")
    if status.stdout.strip():
        die(
            2,
            "the source working copy has uncommitted tracked changes; "
            f"commit or stash them first: {source_root}",
        )


def checkout_branch(root: Path, branch: str) -> bool:
    if (
        run_git(
            ["show-ref", "--verify", "--quiet", f"refs/heads/{branch}"], cwd=root
        ).returncode
        == 0
    ):
        return run_git_streaming(["checkout", "--quiet", branch], cwd=root) == 0
    if (
        run_git(
            ["show-ref", "--verify", "--quiet", f"refs/remotes/origin/{branch}"],
            cwd=root,
        ).returncode
        == 0
    ):
        return (
            run_git_streaming(
                ["checkout", "--quiet", "-b", branch, "--track", f"origin/{branch}"],
                cwd=root,
            )
            == 0
        )
    return run_git_streaming(["checkout", "--quiet", "-b", branch], cwd=root) == 0


def copy_untracked_files(
    src: Path, dest: Path, include_raw: str, exclude_raw: str
) -> None:
    includes = [normalize_rel_path(item) for item in split_csv(include_raw)]
    includes = [item for item in includes if item]
    excludes = [normalize_rel_path(item) for item in split_csv(exclude_raw)]
    excludes = [item for item in excludes if item]

    candidates = git_z_paths(["ls-files", "--others", "--exclude-standard", "-z"], src)

    for item in includes:
        if not (src / item).exists():
            die(2, f"untracked_include path not found: {src / item}")
        candidates.extend(
            git_z_paths(
                [
                    "ls-files",
                    "--others",
                    "--ignored",
                    "--exclude-standard",
                    "-z",
                    "--",
                    item,
                ],
                src,
            )
        )

    seen: set[str] = set()
    for rel in candidates:
        if excludes and is_excluded(rel, excludes):
            continue
        if rel in seen:
            continue
        # A path untracked in the source can be tracked on the target branch;
        # never overwrite the branch's content with a working-copy file.
        tracked = run_git(["ls-files", "--error-unmatch", "--", rel], cwd=dest)
        if tracked.returncode == 0:
            print(
                f"{PROG}: skipping untracked file tracked in the checkout: {rel}",
                file=sys.stderr,
            )
            continue
        seen.add(rel)
        dest_path = dest / rel
        try:
            dest_path.parent.mkdir(parents=True, exist_ok=True)
        except OSError as exc:
            die(2, f"failed to create the directory for untracked file: {rel}: {exc}")
        try:
            shutil.copy2(src / rel, dest_path, follow_symlinks=False)
        except OSError as exc:
            die(2, f"failed to copy untracked file: {rel}: {exc}")


def main(argv: list[str]) -> int:
    args = parse_args(argv)

    if shutil.which("git") is None:
        die(3, "git is required")

    branch = args.project_git_branch
    if not branch:
        die(2, "--project-git-branch is required (see --help)")
    if branch.startswith("-"):
        die(2, f"invalid branch name: {branch}")
    if run_git(["check-ref-format", f"refs/heads/{branch}"]).returncode != 0:
        die(2, f"invalid branch name: {branch}")

    repo = args.project_git_repo
    if not repo:
        result = run_git(["rev-parse", "--show-toplevel"], cwd=Path.cwd())
        if result.returncode != 0:
            die(2, "not inside a git repository; pass --project-git-repo")
        repo = result.stdout.strip()

    source_is_remote = is_remote_url(repo)
    source_root: Optional[Path] = None
    if source_is_remote:
        source_repo = repo
    else:
        if not Path(repo).is_dir():
            die(2, f"project_git_repo not found: {repo}")
        top = run_git(["rev-parse", "--show-toplevel"], cwd=Path(repo))
        if top.returncode != 0:
            die(2, f"project_git_repo is not a git working tree: {repo}")
        source_root = Path(top.stdout.strip())
        source_repo = str(source_root)

    checkout_root_raw = args.checkout_root
    if not checkout_root_raw:
        if source_is_remote:
            die(2, "--checkout-root is required when project_git_repo is a remote URL")
        assert source_root is not None
        checkout_root_raw = str(
            source_root.parent / f"{source_root.name}-checkouts" / branch
        )

    while checkout_root_raw.endswith("/") and checkout_root_raw != "/":
        checkout_root_raw = checkout_root_raw[:-1]
    if checkout_root_raw == "/":
        die(2, "invalid --checkout-root: /")
    checkout_root = Path(os.path.abspath(checkout_root_raw))

    if checkout_root.exists():
        verify_existing_checkout(checkout_root, branch)
    else:
        if not source_is_remote:
            assert source_root is not None
            check_source_clean(source_root)

        try:
            checkout_root.parent.mkdir(parents=True, exist_ok=True)
        except OSError as exc:
            die(2, f"cannot create the checkout parent directory: {exc}")

        clone_args = ["clone", "--no-local"]
        if not source_is_remote and (source_root / ".gitmodules").is_file():
            clone_args.append("--recurse-submodules")
        clone_args += ["--", source_repo, str(checkout_root)]
        if run_git_streaming(clone_args) != 0:
            die(
                2,
                f"git clone failed: {source_repo} -> {checkout_root} "
                "(remove any partial checkout before retrying)",
            )

        if not checkout_branch(checkout_root, branch):
            die(2, f"failed to check out branch '{branch}' in {checkout_root}")

        if (checkout_root / ".gitmodules").is_file():
            if (
                run_git_streaming(
                    ["submodule", "update", "--init", "--recursive", "--quiet"],
                    cwd=checkout_root,
                )
                != 0
            ):
                die(2, f"failed to initialize submodules in {checkout_root}")

    identity = resolve_git_identity(
        checkout_root, args.git_user_name, args.git_user_email
    )
    if not identity.resolved:
        missing = []
        if not identity.name:
            missing.append("user.name (--git-user-name)")
        if not identity.email:
            missing.append("user.email (--git-user-email)")
        die(
            3,
            f"no git identity in {checkout_root}: missing {' '.join(missing)}; "
            "the Manager's first commit would fail unattended",
        )

    if not source_is_remote:
        assert source_root is not None
        copy_untracked_files(
            source_root,
            checkout_root,
            args.untracked_include,
            args.untracked_exclude,
        )

    print(checkout_root)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
