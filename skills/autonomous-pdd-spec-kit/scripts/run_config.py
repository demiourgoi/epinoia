"""Shared run-directory and container configuration for the
autonomous-pdd-spec-kit skill.

The generator (SOP step 3a) and the launcher (SOP steps 3b-4) derive the same
run directory, container paths, read-only mount names, and env-var contract
from this one module, so the printed env table and the `docker run` invocation
cannot drift. The module holds no side effects; scripts that import it disable
bytecode writes first to keep the installed skill tree clean.
"""

from __future__ import annotations

import argparse
import os
from pathlib import Path

CONTAINER_CHECKOUT = "/workspace"
CONTAINER_PERSONAS = "/opt/skills/autonomous-pdd-spec-kit/personas"
CONTAINER_SPECIFY_TEMPLATE = "/opt/specify-template"
CONTAINER_HARNESS = "/opt/harness"
DEFAULT_IMAGE = "autonomous-pdd-spec-kit:latest"
WORKFLOW_ID = "autonomous-pdd-spec-kit"
RUN_ID_FILE = ".specify/autonomous-pdd-spec-kit-run-id"
DEFAULT_REVIEWER_MODEL = "mistral/zai-glm-5-3#max"
# The vibe adapter drops the workflow's per-step `model` setting, so the
# coding steps' model and thinking level travel out of band: the entrypoint
# exports VIBE_ACTIVE_MODEL and appends --thinking to every `vibe -p` via
# the adapter's SPECKIT_INTEGRATION_VIBE_EXTRA_ARGS channel. The defaults
# mirror the baseline's coder/manager preset (deepseek flash, thinking max).
DEFAULT_VIBE_MODEL = "deepseek-v4-1-flash-1017"
DEFAULT_VIBE_THINKING = "max"

# The workflow-engine scratch state (loop counters) lives inside the mounted
# checkout but outside git: the entrypoint excludes `.specify/` from commits
# via .git/info/exclude, so the state survives container restarts and never
# reaches the pushed branch.
EXCLUDED_PATHS = (".specify/", ".vibe/", ".opencode/")


def split_csv(raw: str) -> list[str]:
    return [item.strip() for item in raw.split(",") if item.strip()]


def map_read_only_mounts(paths: list[str]) -> list[tuple[str, str]]:
    """Map each host path to its container path, suffixing basename clashes.

    Returns (host_path, container_path) pairs. Raises ValueError for a path
    with no basename (for example "/").
    """
    used: set[str] = set()
    mapped: list[tuple[str, str]] = []
    for host_path in paths:
        base = os.path.basename(host_path.rstrip("/"))
        if not base:
            raise ValueError(f"invalid read_only_mount_paths entry: {host_path}")
        name = base
        suffix = 1
        while name in used:
            suffix += 1
            name = f"{base}_{suffix}"
        used.add(name)
        mapped.append((host_path, f"/ro/{name}"))
    return mapped


def run_dir_for(checkout_root: Path) -> Path:
    """The run directory is a sibling of the checkout, never inside it."""
    return Path(f"{checkout_root}.run")


def project_dir_for(branch: str) -> str:
    """The in-container PDD project directory for a branch."""
    return f"{CONTAINER_CHECKOUT}/.agents/planning/{branch}"


def run_env(
    branch: str,
    max_design_review_rounds: int,
    max_impl_step_review_rounds: int,
    max_final_review_rounds: int,
    reviewer_model: str,
    coder_model: str,
    coder_thinking: str,
    enable_final_gate: bool,
    final_gate_verdict: str,
    mounts: list[tuple[str, str]],
) -> list[tuple[str, str]]:
    """The env-var contract read by the baked entrypoint, in a stable order.

    Only values the launcher derives from parameters or the checkout need to
    travel as env vars; the entrypoint knows the baked image paths itself.
    `final_gate_verdict` is the one input that is not a run parameter: it
    is an approval for a gate the previous launch reached, so it travels on
    a re-launch and is deliberately absent from `params.json` and the drift
    guard (an approval never changes what the run does, only that it may
    continue).
    """
    return [
        ("PDD_PROJECT_DIR", project_dir_for(branch)),
        ("PDD_CHECKOUT", CONTAINER_CHECKOUT),
        ("PDD_BRANCH", branch),
        ("PDD_RO_PATHS", ",".join(container for _, container in mounts)),
        ("PDD_MAX_DESIGN_REVIEW_ROUNDS", str(max_design_review_rounds)),
        ("PDD_MAX_IMPL_STEP_REVIEW_ROUNDS", str(max_impl_step_review_rounds)),
        ("PDD_MAX_FINAL_REVIEW_ROUNDS", str(max_final_review_rounds)),
        ("PDD_REVIEWER_MODEL", reviewer_model),
        ("PDD_VIBE_MODEL", coder_model),
        ("PDD_VIBE_THINKING", coder_thinking),
        ("PDD_ENABLE_FINAL_GATE", "true" if enable_final_gate else "false"),
        ("PDD_FINAL_GATE_VERDICT", final_gate_verdict),
    ]


def positive_int(value: str) -> int:
    """The argparse type shared by the host scripts' budget options."""
    try:
        number = int(value)
    except ValueError as exc:
        raise argparse.ArgumentTypeError(
            f"expected a positive integer, got: {value}"
        ) from exc
    if number < 1:
        raise argparse.ArgumentTypeError(f"expected a positive integer, got: {value}")
    return number


STALE_RUN_ENTRIES = ("env.txt", "vibe")


def remove_stale_entries(run_dir: Path, warn) -> None:
    """Delete artifacts of an older or sibling-skill run layout.

    This skill's run directory holds only `params.json`: the key never
    lived here, but an `env.txt` from a very old autonomous-pdd version
    did, and a `vibe/` tree belongs to the sibling skill's layout, not
    this one. Both are unlinked so a shared checkout cannot carry two run
    layouts; a failed unlink only warns (`warn` is the caller's stderr
    printer), because neither regeneration nor a resume launch must ever
    be blocked by a stale artefact.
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
            warn(f"cannot remove the stale {path} ({exc})")
            continue
        warn(f"removed stale {path}")
