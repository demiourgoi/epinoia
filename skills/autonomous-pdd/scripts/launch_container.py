#!/usr/bin/env python3
"""SOP steps 3b-4: launch the container and print the operator report.

Usage:
  launch_container.py --checkout-root DIR --project-git-branch BRANCH [options]

Verifies that the image exists, derives a Docker-safe container name from the
branch, starts the container detached with the R5 mounts and the R6 env vars,
and prints the operator report: the container name, the follow/shell commands,
the PR summary location, the live-mount caution, and the host-side publish
commands.

The Mistral API key is read from `~/.mistral_key` (mode 600) and reaches the
container as `--env MISTRAL_API_KEY` (name only), so the value never enters the
docker argv or the run directory; a stale `env.txt` from an older version is
removed on launch.

stdout carries the report; docker output, hints and errors go to stderr.

Exit codes: 0 success; 2 bad parameters, a missing generated run directory, or
a missing read-only mount; 3 missing docker/image/identity, a missing,
unreadable or wrongly permissioned ~/.mistral_key, or a failed docker
invocation.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shlex
import shutil
import stat
import subprocess
import sys
from pathlib import Path

sys.dont_write_bytecode = True

from git_identity import resolve_git_identity  # noqa: E402
from run_config import (  # noqa: E402
    CONTAINER_CHECKOUT,
    DEFAULT_IMAGE,
    map_read_only_mounts,
    run_dir_for,
    run_env,
    split_csv,
)

PROG = "launch_container.py"

CONTAINER_HOME = "/home/agent"
DEFAULT_TOOL_CONFIGS = (".npmrc", ".gitconfig", ".cargo", ".gradle")
MAVEN_CACHE = ".m2"

# The API key's only on-disk home: a raw key in one line, readable by the
# operator only. The launcher exports it and docker passes the name through.
KEY_FILE_NAME = ".mistral_key"
KEY_FILE_MODE = 0o600
KEY_READ_HINT = "the launcher reads the raw key there with mode 600"
# A pasted `MISTRAL_API_KEY=…` (or the old `export MISTRAL_API_KEY=…`) is not
# a raw key: accepting it would put the variable name into the secret.
KEY_ASSIGNMENT_RE = re.compile(r"^(?:export\s+)?MISTRAL_API_KEY\s*=")

# Docker container names must match [a-zA-Z0-9][a-zA-Z0-9_.-]+.
INVALID_NAME_CHARS = re.compile(r"[^A-Za-z0-9_.-]")
VALID_NAME_START = re.compile(r"^[A-Za-z0-9]")

# A git remote URL (scheme:// or scp-like user@host:path), as opposed to the
# local path a clone of a local repository carries as its origin.
REMOTE_URL_RE = re.compile(r"^[A-Za-z][A-Za-z0-9+.-]*://")
SCP_URL_RE = re.compile(r"^[^/@:]+@[^/:]+:")


def die(status: int, message: str) -> None:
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
        description="Launch the autonomous-pdd container and print the report (SOP 3b-4).",
    )
    parser.add_argument("--checkout-root", default="")
    parser.add_argument("--project-git-branch", default="")
    parser.add_argument("--project-git-repo", default="")
    parser.add_argument("--harness", default="vibe")
    parser.add_argument("--max-design-review-rounds", type=positive_int, default=5)
    parser.add_argument("--max-impl-step-review-rounds", type=positive_int, default=5)
    parser.add_argument("--max-final-review-rounds", type=positive_int, default=3)
    parser.add_argument("--max-coding-rounds-per-coder", type=positive_int, default=2)
    parser.add_argument(
        "--max-review-rounds-per-reviewer", type=positive_int, default=3
    )
    parser.add_argument("--read-only-mount-paths", default="")
    parser.add_argument("--tools-mount-paths", default="")
    parser.add_argument("--git-user-name", default="")
    parser.add_argument("--git-user-email", default="")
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


def git_stdout(args: list[str], cwd: Path | None = None) -> str:
    result = run_git(args, cwd=cwd)
    if result.returncode != 0:
        return ""
    return result.stdout.strip()


def is_remote_url(value: str) -> bool:
    return bool(REMOTE_URL_RE.match(value) or SCP_URL_RE.match(value))


def run_docker(args: list[str]) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["docker", *args],
        capture_output=True,
        text=True,
        errors="surrogateescape",
        check=False,
    )


def image_exists() -> bool:
    result = run_docker(["image", "inspect", DEFAULT_IMAGE])
    if result.returncode != 0 and result.stderr.strip():
        print(result.stderr.rstrip(), file=sys.stderr)
    return result.returncode == 0


def load_mistral_api_key() -> str:
    """Read the raw key from ~/.mistral_key and export it to the container.

    The validation order is fixed: exists, regular file, mode exactly 0600
    (checked before the contents are read), readable as UTF-8 text, non-empty,
    a single line, free of NUL bytes, and not a `MISTRAL_API_KEY=…`
    assignment; a leading UTF-8 BOM is ignored. Every failure exits 3 before
    docker runs, so the container never starts without API access.
    """
    path = Path.home() / KEY_FILE_NAME
    try:
        info = os.stat(path)
    except FileNotFoundError:
        die(
            3,
            f"MISTRAL_API_KEY is not set: {path} is missing; create it with an "
            f"editor (one raw key line) and run: chmod 600 {path}",
        )
    except OSError as exc:
        die(3, f"cannot read {path}: {exc}; {KEY_READ_HINT}")
    if not stat.S_ISREG(info.st_mode):
        die(3, f"cannot read {path}: not a regular file; {KEY_READ_HINT}")
    mode = stat.S_IMODE(info.st_mode)
    if mode != KEY_FILE_MODE:
        die(3, f"{path} must have mode 600 (got 0{mode:o}); run: chmod 600 {path}")
    try:
        # A binary file must end in the launcher's message, not a traceback.
        text = path.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError) as exc:
        die(3, f"cannot read {path}: {exc}; {KEY_READ_HINT}")
    # A BOM is an editor artefact, never part of the key.
    key = text.removeprefix("\ufeff").strip()
    if not key:
        die(
            3,
            f"MISTRAL_API_KEY is not set: {path} is empty; put the raw key in it "
            "as a single line",
        )
    if "\n" in key or "\r" in key:
        die(
            3,
            f"{path} must contain a single line (the raw key), not an export "
            "statement or multiple lines",
        )
    if "\x00" in key:
        die(
            3,
            f"{path} must hold the raw key without NUL bytes; save it as one "
            "plain-text line",
        )
    if KEY_ASSIGNMENT_RE.match(key):
        die(
            3,
            f"{path} must contain the raw key only, not a 'MISTRAL_API_KEY=…' "
            "assignment; remove the variable name and '='",
        )
    os.environ["MISTRAL_API_KEY"] = key
    return key


def container_names() -> set[str]:
    result = run_docker(["ps", "-a", "--format", "{{.Names}}"])
    if result.returncode != 0:
        if result.stderr.strip():
            print(result.stderr.rstrip(), file=sys.stderr)
        die(3, "cannot list Docker containers; is the Docker daemon running?")
    return {line.strip() for line in result.stdout.splitlines() if line.strip()}


def sanitize_container_name(branch: str) -> str:
    """Apply Docker's name rule without changing the branch parameter itself."""
    name = INVALID_NAME_CHARS.sub("-", branch)
    if len(name) < 2 or not VALID_NAME_START.match(name):
        name = f"pdd-{name}" if name else "pdd"
    return name


def unique_container_name(base: str) -> str:
    names = container_names()
    if base not in names:
        return base
    suffix = 1
    while f"{base}-{suffix}" in names:
        suffix += 1
    return f"{base}-{suffix}"


def expand_host_path(raw: str) -> Path:
    return Path(os.path.abspath(os.path.expanduser(raw)))


def tool_container_path(host: Path) -> str:
    """Tool configs under the host home appear at the same path in the container."""
    home = Path(os.path.expanduser("~"))
    try:
        rel = host.relative_to(home)
    except ValueError:
        return str(host)
    return f"{CONTAINER_HOME}/{rel.as_posix()}"


def build_mounts(
    checkout_root: Path, run_dir: Path, args: argparse.Namespace
) -> list[tuple[str, str, str]]:
    """The R5 mount table as (host_path, container_path, mode) triples."""
    mounts: dict[str, tuple[str, str]] = {}

    def add_mount(host: Path, container: str, mode: str) -> None:
        mounts[container] = (str(host), mode)

    add_mount(checkout_root, CONTAINER_CHECKOUT, "rw")

    raw_read_only = split_csv(args.read_only_mount_paths)
    try:
        read_only = map_read_only_mounts(raw_read_only)
    except ValueError as exc:
        die(2, str(exc))
    for raw, container_path in read_only:
        host = expand_host_path(raw)
        if not host.exists():
            die(2, f"read_only_mount_paths entry does not exist: {host}")
        add_mount(host, container_path, "ro")

    home = Path(os.path.expanduser("~"))
    for name in DEFAULT_TOOL_CONFIGS:
        candidate = home / name
        if candidate.exists():
            add_mount(candidate, f"{CONTAINER_HOME}/{name}", "ro")

    for raw in split_csv(args.tools_mount_paths):
        candidate = expand_host_path(raw)
        if not candidate.exists():
            continue
        add_mount(candidate, tool_container_path(candidate), "ro")

    maven = home / MAVEN_CACHE
    if maven.exists():
        add_mount(maven, f"{CONTAINER_HOME}/{MAVEN_CACHE}", "rw")

    add_mount(run_dir / "vibe", f"{CONTAINER_HOME}/.vibe", "rw")

    return [(host, container, mode) for container, (host, mode) in mounts.items()]


def identity_env(
    checkout_root: Path, args: argparse.Namespace
) -> list[tuple[str, str]]:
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

    values: list[tuple[str, str]] = []
    # Pass both resolved fields unconditionally: the clone may have resolved
    # them from a scope the container cannot see (~/.config/git/config, the
    # system config, or a redirected GIT_CONFIG_GLOBAL). When the mounted
    # ~/.gitconfig also provides them, the env vars are redundant but
    # harmless. R3 requires this fallback regardless of a ~/.gitconfig.
    values.append(("GIT_AUTHOR_NAME", identity.name))
    values.append(("GIT_COMMITTER_NAME", identity.name))
    values.append(("GIT_AUTHOR_EMAIL", identity.email))
    values.append(("GIT_COMMITTER_EMAIL", identity.email))
    return values


def check_generated_parameters(run_dir: Path, args: argparse.Namespace) -> None:
    """Refuse to launch with parameters the run directory was not generated for."""
    params_path = run_dir / "params.json"
    if not params_path.is_file():
        die(
            2,
            f"the generated run directory is incomplete ({params_path}); run "
            "gen_container_config.py with the same parameters first",
        )
    try:
        generated = json.loads(params_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        die(
            2,
            f"cannot read {params_path}: {exc}; re-run gen_container_config.py "
            "with the same parameters",
        )

    given = {
        "project_git_branch": args.project_git_branch,
        "max_design_review_rounds": args.max_design_review_rounds,
        "max_impl_step_review_rounds": args.max_impl_step_review_rounds,
        "max_final_review_rounds": args.max_final_review_rounds,
        "max_coding_rounds_per_coder": args.max_coding_rounds_per_coder,
        "max_review_rounds_per_reviewer": args.max_review_rounds_per_reviewer,
        "read_only_mount_paths": split_csv(args.read_only_mount_paths),
    }
    for field, value in given.items():
        if generated.get(field) != value:
            die(
                2,
                "the run directory was generated with different parameters "
                f"({field}: {generated.get(field)!r} != {value!r}); re-run "
                "gen_container_config.py with the current parameters",
            )


def source_repo_root(project_git_repo: str) -> Path | None:
    if project_git_repo and is_remote_url(project_git_repo):
        return None
    cwd = Path(project_git_repo) if project_git_repo else Path.cwd()
    result = run_git(["rev-parse", "--show-toplevel"], cwd=cwd)
    if result.returncode != 0:
        return None
    return Path(result.stdout.strip())


def publish_lines(checkout_root: Path, branch: str, project_git_repo: str) -> list[str]:
    checkout = shlex.quote(str(checkout_root))
    push = f"git -C {checkout} push -u origin {shlex.quote(branch)}"

    clone_origin = git_stdout(["remote", "get-url", "origin"], cwd=checkout_root)
    if not clone_origin:
        return [
            f"# {checkout_root} has no origin remote.",
            f"# Add one first: git -C {checkout} remote add origin <url>",
            push,
        ]
    if is_remote_url(clone_origin):
        # The clone was made from a remote URL; its origin is already the
        # publish target.
        return [push]

    source_root = source_repo_root(project_git_repo)
    if source_root is None:
        return [
            "# The clone's origin is a local path and the source repository",
            "# could not be located; point the clone at the real remote first:",
            f"#   git -C {checkout} remote set-url origin <url>",
            push,
        ]
    source_origin = git_stdout(["remote", "get-url", "origin"], cwd=source_root)
    if not source_origin:
        return [
            f"# The source repository {source_root} has no origin remote.",
            f"# Add one first: git -C {shlex.quote(str(source_root))} "
            "remote add origin <url>",
            push,
        ]
    return [
        f"git -C {checkout} remote set-url origin {shlex.quote(source_origin)}",
        push,
    ]


def render_report(
    name: str, checkout_root: Path, branch: str, project_git_repo: str
) -> str:
    summary = checkout_root / ".agents" / "planning" / branch / "summary.md"
    lines = [
        f"Container: {name}",
        f"Image: {DEFAULT_IMAGE}",
        "",
        f"Follow logs: docker logs -f {name}",
        f"Open a shell: docker exec -it {name} bash",
        f"PR summary: {summary} (section: ## PR summary)",
        "",
        f"Live mount: {checkout_root} is mounted read-write at /workspace.",
        "Inspect it freely, but do not run git or edit files there while the",
        "run is active: the Manager is committing in the same tree. After the",
        "run ends it is an ordinary git checkout on the host.",
        "",
        "Publish the branch from the host when the run finishes:",
    ]
    lines.extend(
        f"  {line}" for line in publish_lines(checkout_root, branch, project_git_repo)
    )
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

    if shutil.which("docker") is None:
        die(3, "docker is required")
    if shutil.which("git") is None:
        die(3, "git is required")

    if not image_exists():
        setup_py = Path(__file__).resolve().parent / "setup.py"
        die(
            3,
            f"docker image {DEFAULT_IMAGE} not found; build it with: "
            f"python3 {shlex.quote(str(setup_py))}",
        )

    load_mistral_api_key()

    run_dir = run_dir_for(checkout_root)
    vibe_dir = run_dir / "vibe"
    required = [
        vibe_dir / "config.toml",
        vibe_dir / "manager-prompt.md",
        vibe_dir / "agents",
    ]
    missing = [path for path in required if not path.exists()]
    if missing:
        die(
            2,
            f"the generated run directory is incomplete ({missing[0]}); run "
            "gen_container_config.py with the same parameters first",
        )
    # R6: env.txt is no longer part of the run directory layout; remove a
    # leftover from an older version so no copy of the key survives beside the
    # checkout. A failed unlink only warns: it must never block a resume.
    env_file = run_dir / "env.txt"
    if env_file.exists():
        try:
            env_file.unlink()
        except OSError as exc:
            print(
                f"{PROG}: warning: cannot remove the stale {env_file} ({exc}); "
                "the API key now comes from ~/.mistral_key only",
                file=sys.stderr,
            )
        else:
            print(
                f"{PROG}: removed stale {env_file}; the API key now comes from "
                "~/.mistral_key only",
                file=sys.stderr,
            )

    check_generated_parameters(run_dir, args)

    mounts = build_mounts(checkout_root, run_dir, args)
    read_only_pairs = [
        (host, container)
        for host, container, mode in mounts
        if mode == "ro" and container.startswith("/ro/")
    ]

    env_values = run_env(
        args.project_git_branch,
        args.max_design_review_rounds,
        args.max_impl_step_review_rounds,
        args.max_final_review_rounds,
        args.max_coding_rounds_per_coder,
        args.max_review_rounds_per_reviewer,
        read_only_pairs,
    )
    env_values.extend(identity_env(checkout_root, args))

    name = unique_container_name(sanitize_container_name(args.project_git_branch))

    # Run as the invoking host user so the session can read and write the
    # host-owned checkout and run directory, and so files the agents create
    # stay owned by the operator. The image's baked tools are world-readable
    # and executable, so the uid switch does not hide them.
    host_user = f"{os.getuid()}:{os.getgid()}"

    docker_args = [
        "run",
        "-d",
        "-i",
        "-t",
        "--name",
        name,
        "--user",
        host_user,
        # Name only: the docker client resolves the value from this process's
        # environment, so the key never appears in the argv.
        "--env",
        "MISTRAL_API_KEY",
    ]
    for key, value in env_values:
        docker_args.extend(["-e", f"{key}={value}"])
    for host, container, mode in mounts:
        # `z` relabels the bind source container_file_t on SELinux hosts
        # (the standard devcontainer tradeoff); Docker ignores it elsewhere.
        docker_args.extend(["-v", f"{host}:{container}:{mode},z"])
    docker_args.append(DEFAULT_IMAGE)

    result = run_docker(docker_args)
    if result.stderr.strip():
        print(result.stderr.rstrip(), file=sys.stderr)
    if result.returncode != 0:
        die(
            3,
            f"docker run failed (exit {result.returncode}); the container was not started",
        )

    print(
        render_report(
            name, checkout_root, args.project_git_branch, args.project_git_repo
        )
    )
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
