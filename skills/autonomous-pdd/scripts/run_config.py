"""Shared run-directory and container configuration for the autonomous-pdd skill.

The generator (SOP step 3a) and the launcher (SOP steps 3b-4) derive the same
run directory, container paths, read-only mount names, and R6 env vars from
this one module, so the printed env table and the `docker run` invocation
cannot drift. The module holds no side effects; scripts that import it disable
bytecode writes first to keep the installed skill tree clean.
"""

from __future__ import annotations

import os
from pathlib import Path

CONTAINER_CHECKOUT = "/workspace"
CONTAINER_SKILLS = "/opt/skills"
VERDICT_SCRIPT = "/opt/skills/verdict.py"
DEFAULT_IMAGE = "autonomous-pdd:latest"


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
    max_coding_rounds_per_coder: int,
    max_review_rounds_per_reviewer: int,
    mounts: list[tuple[str, str]],
) -> list[tuple[str, str]]:
    """The R6 env-var contract, in a stable order."""
    return [
        ("PDD_PROJECT_DIR", project_dir_for(branch)),
        ("PDD_CHECKOUT", CONTAINER_CHECKOUT),
        ("PDD_BRANCH", branch),
        ("PDD_RO_PATHS", ",".join(container for _, container in mounts)),
        ("PDD_MAX_DESIGN_REVIEW_ROUNDS", str(max_design_review_rounds)),
        ("PDD_MAX_IMPL_STEP_REVIEW_ROUNDS", str(max_impl_step_review_rounds)),
        ("PDD_MAX_FINAL_REVIEW_ROUNDS", str(max_final_review_rounds)),
        ("PDD_MAX_CODING_ROUNDS_PER_CODER", str(max_coding_rounds_per_coder)),
        ("PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER", str(max_review_rounds_per_reviewer)),
    ]
