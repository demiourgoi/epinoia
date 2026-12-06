#!/usr/bin/env python3
"""Container entrypoint: prepare the spec-kit project and run the workflow.

Usage: run_workflow.py   (no arguments)

The PDD_* env vars carry the run parameters (see scripts/run_config.py). The
entrypoint prepares the mounted checkout, then starts or resumes the
`autonomous-pdd-spec-kit` workflow:

1. If `{checkout}/.specify` is missing, copy the baked template
   (/opt/specify-template/.specify) into the checkout. The template was
   produced at image build time (`specify init --integration vibe` plus the
   opencode integration and the workflow install), so no catalog or network
   access is needed at run time.
2. Write the baked harness configs into the checkout: the Vibe tool policy
   at `.vibe/config.toml` and the opencode reviewer permissions at
   `.opencode/opencode.json`.
3. Exclude `.specify/`, `.vibe/`, and `.opencode/` from commits via
   `.git/info/exclude` (local-only, idempotent), so the run infrastructure
   never reaches the pushed branch while the workflow state
   (`.specify/workflows/runs/`) survives container restarts inside the
   mounted checkout.
4. If the persisted run-id file names a paused or failed run, resume it;
   otherwise start a new run and persist its run id.

stdout and stderr are inherited so `docker logs -f` shows progress. Failures
before exec exit 3; the specify CLI's exit code propagates.
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

PROG = "run_workflow.py"

CONTAINER_CHECKOUT = "/workspace"
CONTAINER_HARNESS = "/opt/harness"
DEFAULT_TEMPLATE = "/opt/specify-template/.specify"
RUN_ID_FILE = ".specify/autonomous-pdd-spec-kit-run-id"
WORKFLOW_ID = "autonomous-pdd-spec-kit"
EXCLUDED_PATHS = (".specify/", ".vibe/", ".opencode/")
RESUMABLE_STATES = ("PAUSED", "FAILED")

# The baked paths are constants in the image; the env overrides exist for
# tests and container layouts that mount the template elsewhere.
HARNESS_DIR = os.environ.get("PDD_HARNESS_DIR") or CONTAINER_HARNESS
SPECIFY_TEMPLATE = os.environ.get("PDD_SPECIFY_TEMPLATE") or DEFAULT_TEMPLATE
INPUT_ENV = {
    "max_design_review_rounds": "PDD_MAX_DESIGN_REVIEW_ROUNDS",
    "max_impl_step_review_rounds": "PDD_MAX_IMPL_STEP_REVIEW_ROUNDS",
    "max_final_review_rounds": "PDD_MAX_FINAL_REVIEW_ROUNDS",
    "reviewer_model": "PDD_REVIEWER_MODEL",
    "enable_final_gate": "PDD_ENABLE_FINAL_GATE",
    # Forwarded only when non-empty: an unset verdict keeps the gate paused
    # for an interactive resume, exactly like an omitted --input.
    "final_gate_verdict": "PDD_FINAL_GATE_VERDICT",
}


def die(status: int, message: str) -> int:
    print(f"{PROG}: {message}", file=sys.stderr)
    return status


def copy_template(checkout: Path) -> None:
    """Scaffold the spec-kit project in the checkout from the baked template."""
    if (checkout / ".specify").exists():
        return
    if not Path(SPECIFY_TEMPLATE).is_dir():
        raise FileNotFoundError(f"missing baked template: {SPECIFY_TEMPLATE}")
    shutil.copytree(SPECIFY_TEMPLATE, checkout / ".specify")


def write_harness_configs(checkout: Path) -> None:
    """Install the baked Vibe tool policy and opencode reviewer permissions.

    The Vibe policy is ours alone (the template holds no Vibe config), but
    the opencode.json written by `specify init` carries the integration's
    own keys (for example the events plugin wiring), so the baked reviewer
    permissions are merged over it instead of replacing it.
    """
    (checkout / ".vibe").mkdir(parents=True, exist_ok=True)
    shutil.copyfile(
        f"{HARNESS_DIR}/vibe-config.toml", checkout / ".vibe" / "config.toml"
    )

    opencode_path = checkout / ".opencode" / "opencode.json"
    opencode_path.parent.mkdir(parents=True, exist_ok=True)
    try:
        existing = json.loads(opencode_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        existing = {}
    try:
        baked = json.loads(
            Path(f"{HARNESS_DIR}/opencode.json").read_text(encoding="utf-8")
        )
    except (OSError, json.JSONDecodeError) as exc:
        raise OSError(f"cannot read the baked opencode config: {exc}") from exc
    if not isinstance(existing, dict):
        existing = {}
    existing.update(baked)
    opencode_path.write_text(
        json.dumps(existing, indent=2, sort_keys=True) + "\n", encoding="utf-8"
    )


def exclude_from_commits(checkout: Path) -> None:
    """Keep the run infrastructure out of the agents' commits, locally only.

    `.git/info/exclude` is never tracked or pushed, and the append is
    idempotent, so a resume repeats it as a no-op.
    """
    exclude = checkout / ".git" / "info" / "exclude"
    exclude.parent.mkdir(parents=True, exist_ok=True)
    existing_lines: list[str] = []
    if exclude.is_file():
        existing_lines = exclude.read_text(
            encoding="utf-8", errors="surrogateescape"
        ).split("\n")
    stripped = {line.strip() for line in existing_lines}
    missing = [line for line in EXCLUDED_PATHS if line not in stripped]
    if not missing:
        return
    with exclude.open("a", encoding="utf-8") as handle:
        if existing_lines and existing_lines[-1] != "":
            handle.write("\n")
        handle.write("\n# autonomous-pdd-spec-kit run infrastructure (local only)\n")
        for line in missing:
            handle.write(f"{line}\n")


def apply_vibe_model_settings() -> None:
    """Set the coding steps' model and thinking level, out of band.

    The spec-kit vibe adapter drops the workflow's per-step `model` setting
    and selects Vibe's model via `active_model` (or `VIBE_ACTIVE_MODEL`),
    and neither integration declares the workflow's `reasoning_effort`
    dispatch setting. The launcher therefore passes the model and the
    thinking level as PDD_* env vars, and this function turns them into the
    two channels every `vibe -p` subprocess inherits: `VIBE_ACTIVE_MODEL`,
    and the adapter's `SPECKIT_INTEGRATION_VIBE_EXTRA_ARGS` hook, which
    appends `--thinking <level>` to each invocation. An unset value leaves
    the channel untouched, so Vibe's own defaults apply.
    """
    vibe_model = os.environ.get("PDD_VIBE_MODEL", "").strip()
    if vibe_model:
        os.environ["VIBE_ACTIVE_MODEL"] = vibe_model
    vibe_thinking = os.environ.get("PDD_VIBE_THINKING", "").strip()
    if vibe_thinking:
        extra = os.environ.get("SPECKIT_INTEGRATION_VIBE_EXTRA_ARGS", "").strip()
        flag = f"--thinking {vibe_thinking}"
        os.environ["SPECKIT_INTEGRATION_VIBE_EXTRA_ARGS"] = (
            f"{extra} {flag}".strip() if extra else flag
        )


def workflow_inputs() -> list[str]:
    inputs: list[str] = []
    for name, env in INPUT_ENV.items():
        value = os.environ.get(env, "")
        if value:
            inputs.append(f"{name}={value}")
    return inputs


def specify_argv(mode: str, run_id: str | None, inputs: list[str]) -> list[str]:
    argv = ["specify", "workflow", mode]
    if mode == "resume":
        argv.append(run_id or "")
        for item in inputs:
            argv.extend(["--input", item])
    else:
        argv.append(WORKFLOW_ID)
        for item in inputs:
            argv.extend(["--input", item])
    return argv


def run_status(run_id: str) -> str:
    result = subprocess.run(
        ["specify", "workflow", "status", run_id],
        capture_output=True,
        text=True,
        check=False,
    )
    return f"{result.stdout}\n{result.stderr}"


def persist_run_id(checkout: Path, run_id: str) -> None:
    path = checkout / RUN_ID_FILE
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(f"{run_id}\n", encoding="utf-8")


def saved_run_id(checkout: Path) -> str | None:
    path = checkout / RUN_ID_FILE
    if not path.is_file():
        return None
    run_id = path.read_text(encoding="utf-8").strip()
    return run_id or None


def runs_dir(checkout: Path) -> Path:
    return checkout / ".specify" / "workflows" / "runs"


def list_run_ids(checkout: Path) -> set[str]:
    runs = runs_dir(checkout)
    if not runs.is_dir():
        return set()
    return {child.name for child in runs.iterdir() if child.is_dir()}


def main() -> int:
    checkout = Path(os.environ.get("PDD_CHECKOUT") or CONTAINER_CHECKOUT)
    if not checkout.is_dir():
        return die(3, f"PDD_CHECKOUT is not a directory: {checkout}")
    if shutil.which("specify") is None:
        return die(3, "specify is not installed on PATH; rebuild the image")

    try:
        copy_template(checkout)
        write_harness_configs(checkout)
        exclude_from_commits(checkout)
    except OSError as exc:
        return die(3, f"cannot prepare the checkout {checkout}: {exc}")

    apply_vibe_model_settings()

    inputs = workflow_inputs()
    run_id = saved_run_id(checkout)
    if run_id and any(state in run_status(run_id) for state in RESUMABLE_STATES):
        argv = specify_argv("resume", run_id, inputs)
        print(
            f"{PROG}: resuming workflow {WORKFLOW_ID} run {run_id}",
            file=sys.stderr,
        )
    else:
        argv = specify_argv("run", None, inputs)
        print(f"{PROG}: starting workflow {WORKFLOW_ID}", file=sys.stderr)

    try:
        os.chdir(checkout)
    except OSError as exc:
        return die(3, f"cannot enter the project checkout {checkout}: {exc}")

    # The engine persists each run under .specify/workflows/runs/<run_id>/,
    # so the run id of a fresh run is the new directory: diff the listing
    # around the invocation instead of parsing the CLI's output, which would
    # require capturing (and hiding) the live log stream.
    before = list_run_ids(checkout)
    result = subprocess.run(argv, check=False)

    # Persist the run id of a fresh run whatever its outcome: a paused gate
    # or a failed step must resume on the next launch, and a completed run is
    # simply not resumed (the status check starts a new run instead).
    new_ids = list_run_ids(checkout) - before
    if not run_id and new_ids:
        persist_run_id(checkout, min(new_ids))
    return result.returncode


if __name__ == "__main__":
    sys.exit(main())
