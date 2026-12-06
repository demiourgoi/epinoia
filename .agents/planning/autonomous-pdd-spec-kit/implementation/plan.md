# Implementation Plan: autonomous-pdd-spec-kit agent skill

Design reference: `../design/detailed-design.md`. The design governs on any
conflict; deviations are recorded per step in the "Implementation notes"
below.

## Checklist

- [x] Step 1: Shared helpers and the scaffold (`run_config.py`,
  `git_identity.py`, `scaffold_pdd.py` with `run-context.md`)
- [x] Step 2: The workflow definition (`workflow/workflow.yml`) and the
  personas
- [x] Step 3: The generator and launcher (`gen_container_config.py`,
  `launch_container.py`)
- [x] Step 4: The image recipe, entrypoint, and build/install scripts
  (`assets/*`, `run_workflow.py`, `build_image.py`, `setup.py`)
- [x] Step 5: `SKILL.md`, `README.md`, `references/`, `LICENSE`, `.gitignore`
- [x] Step 6: Repo wiring (Makefile, `tests/test-install.sh`, `REUSE.toml`,
  knowledge base, `tests/README.md`)
- [x] Step 7: The hermetic test suite
- [x] Step 8: Validation gates (ruff, mypy, suites, skill validation,
  spec-kit `validate_workflow`)

## Working agreements

- All skill scripts: Python 3.11+ standard library only; deterministic
  logic in `scripts/`, never in prose.
- The sibling `autonomous-pdd` skill is a dependency, not a fork: step 1
  runs its `create_project.py` unchanged; `git_identity.py` is the only
  copied helper, and `setup.py` guards the sibling's presence.
- Every Markdown write is followed by the lint-markdown skill.

## Step 1: Shared helpers and the scaffold

`run_config.py` holds the container paths, the workflow id, the image name,
the mount mapping, and the PDD_* env contract shared by the generator and
launcher. `git_identity.py` is copied from the baseline (68 lines, stable
API) rather than imported across skill trees, so a standalone install of
this skill works. `scaffold_pdd.py` mirrors the baseline's validation and
guards, adds the spec-kit parameter set (budgets, `reviewer_model`,
`enable_final_gate`; no harness or respawn parameters), and writes the
`run-context.md` contract.

**Implementation notes**: the persona-presence guard moved before the git
checks so a broken install fails before touching the checkout (the first
test run caught the ordering). The unused `personas_root` parameter was
removed during the ruff pass.

## Step 2: Workflow and personas

`workflow/workflow.yml` implements the design's step list with per-step
`integration:`, captured verdict steps, artifact-derived round counters
(`output_format: json`), safe-biased do-while conditions, a guarded
per-step review sub-loop, the optional gate, and generous literal
`max_iterations` safety caps. `personas/{architect,coder,reviewer}.md` carry
scope, working rules (including the lint-markdown requirement), and the
reply discipline.

**Implementation notes**: `specify workflow add` and `specify integration
install` act on the current project (verified in the engine source), so
the Dockerfile steps `cd` into the template. The initial `impl-review`
loop ran even when the coder replied `DONE`; an `impl-review-phase` `if`
guard now skips the review steps in that case, which also keeps the budget
note from referencing steps that never executed. The model/thinking
follow-up added the `coder_model`/`coder_thinking` inputs (the prompts are
unchanged; the model travels out of band) and changed the `reviewer_model`
default to `mistral/zai-glm-5-3#max` (opencode's effort syntax), matching
the repo's own opencode reviewer agent.

## Step 3: Generator and launcher

`gen_container_config.py` writes only `params.json` (plus stale-layout
cleanup) and prints the env table. `launch_container.py` mirrors the
baseline launcher: image/key/identity verification, the drift guard, the
`:z` mount table, `--env MISTRAL_API_KEY` by name, host uid/gid, the
sanitized container name, and the operator report with the workflow
status/resume hints.

**Implementation notes**: the `sys.path` import of the sibling's
`git_identity` was replaced by the local copy (mypy and standalone-install
robustness). No run-dir harness mount exists: the harness configs are baked
image files written into the checkout by the entrypoint. The model/thinking
follow-up added `--coder-model`/`--coder-thinking` flags to both scripts
(defaults in `run_config.py`), recorded them in `params.json` and the drift
guard, and added both to the env table and operator report.

## Step 4: Image, entrypoint, build and install

`assets/Dockerfile` starts `FROM autonomous-pdd:latest`, pins
`specify-cli` via `ARG SPECIFY_CLI_VERSION`, bakes the workflow/personas/
entrypoint/harness configs, and builds the template spec-kit project.
`run_workflow.py` prepares the checkout (template copy, harness configs,
`.git/info/exclude` entries) and starts or resumes the workflow run,
deriving the run id from the new runs directory instead of parsing CLI
output. `build_image.py` guards the base image and tags both tags;
`setup.py` guards the sibling skill and installs the tree.

**Implementation notes**: the first entrypoint draft parsed `Run ID:` from
`specify workflow status` output; that was replaced by the runs-directory
diff, which keeps the log stream live and works when the CLI's output
format changes. Baked paths are env-overridable (`PDD_SPECIFY_TEMPLATE`,
`PDD_HARNESS_DIR`) for the hermetic tests. The model/thinking follow-up
added `apply_vibe_model_settings()`, called after checkout preparation:
it sets `VIBE_ACTIVE_MODEL` from `PDD_VIBE_MODEL` and appends
`--thinking <level>` to `SPECKIT_INTEGRATION_VIBE_EXTRA_ARGS` from
`PDD_VIBE_THINKING`; unset or empty values leave both channels untouched.

## Step 5: Skill documents

`SKILL.md` follows the SOP structure (parameters with RFC 2119 acquisition
constraints, four steps with constraints, pitfalls, examples,
troubleshooting); `README.md` documents setup, parameters, running, how it
works, and the known divergences from the baseline.

**Implementation notes**: the Agent Skills specification validation
rejected the first `description` value (a `": "` sequence broke the YAML
mapping); reworded. The markdown lint findings (long lines, list spacing)
match the baseline SKILL.md's profile, so they were left consistent with
the repo's status quo.

## Step 6: Repo wiring

Makefile `SKILLS` and `PYTHON_SCRIPTS`, the `tests/test-install.sh` mirror
list, `REUSE.toml` annotations, the knowledge base
(`.agents/summary/{index,codebase_info,components,dependencies,interfaces,
workflows}.md`, `AGENTS.md`), and `tests/README.md`.

**Implementation notes**: `make typecheck` failed with a mypy duplicate
module error (the two unattended skills share script names), so the target
now runs mypy once per scripts directory.

## Step 7: The hermetic suite

`tests/skills/autonomous-pdd-spec-kit/`: structural assertions over the
workflow YAML (unique ids, literal caps, budget inputs and guards in the
loop conditions, dispatch, captured verdicts, gate wiring), scaffold
guards and artifacts, the generator's parameter record and stale cleanup,
launcher guards and report with a stubbed `docker` (including the
key-by-name claim), build guards, entrypoint prepare/resume with a stubbed
`specify`, setup's sibling guard, Dockerfile layer checks, and skill
validation. 112 checks after the model/thinking follow-up.

**Implementation notes**: the stubbed-`docker` PATH trick required an
empty-PATH case with a `python3` symlink for the missing-docker test; the
specify stub's `case` pattern had a syntax error that surfaced as the
entrypoint's exit code. The model/thinking follow-up extended the specify
stub to log `VIBE_ACTIVE_MODEL`/`SPECKIT_INTEGRATION_VIBE_EXTRA_ARGS` and
added four assertions: the `#max` default in the workflow YAML, the
entrypoint translating `PDD_VIBE_MODEL`/`PDD_VIBE_THINKING` into both
channels, unset values leaving both channels empty, and the launcher's
`--coder-model`/`--coder-thinking` reaching the docker argv (with a
matching `params.json` regeneration first, so the drift guard passes).

## Step 8: Validation gates

`make lint`, `make typecheck`, `tests/run.sh` (all suites green except the
pre-existing opencode-dependent ponytail suite failure, which fails
identically on `main` in this environment), `validate-skill.py` (0 errors,
0 warnings), and spec-kit's `validate_workflow` over `workflow.yml` (run
against `github/spec-kit@main`'s engine source: zero errors).

**Implementation notes**: the live gates remain open: no Docker image was
built and no unattended run was executed in this environment (no mode-600
`~/.mistral_key`, token cost), and the adversarial review rounds were not
run. Both are recorded in `../summary.md` as follow-ups.
