# Detailed Design — `autonomous-pdd-spec-kit` agent skill

<!-- Standalone document: readable without the other PDD project files. -->

## Status note

This design was written after the implementation, reconstructing the
decisions from the source design note
(`autonomous-pdd-on-spec-kit.md`, Google Drive folder `Mistral/spec-kit`)
and the research files. The adversarial design review rounds were not run;
see `../summary.md` for the recorded follow-ups. Where this document and
the shipped artifacts disagree, the artifacts win.

## Overview

`autonomous-pdd-spec-kit` is a distributable agent skill (installed at
`skills/autonomous-pdd-spec-kit/`) that runs the Prompt-Driven Development
(PDD) process **fully unattended** on a target repository and branch, with
the same supervised host-side SOP and trust boundary as the sibling
`autonomous-pdd` skill, but with the in-container orchestration owned by a
**spec-kit workflow** instead of a Manager agent session.

Key properties:

- **Trust boundary**: unchanged. Remote git access, credentials, and the
  clone happen on the host under human supervision; inside the container
  git is local-only (push, branch, and remote operations denylisted in the
  baked Vibe and opencode tool policies); the raw key in `~/.mistral_key`
  reaches the container as `--env MISTRAL_API_KEY` (name only).
- **Engine as Manager**: the workflow owns sequencing, persisted run state,
  checkpoints, resume, and the review loops. The entrypoint starts or
  resumes a run; there is no Manager agent.
- **Cross-harness review**: coding steps dispatch to `vibe`, review steps
  to `opencode`, so reviewer and coder failure modes stay uncorrelated.
- **Artifacts as the contract**: no state passes in-context. Every step
  prompt names its persona file plus the scaffold's `run-context.md`, then
  reads the PDD artifacts and `git log`.

## Component layout

```text
skills/autonomous-pdd-spec-kit/
├── SKILL.md                 # host-side SOP (4 steps, RFC 2119 constraints)
├── README.md                # manual: setup, parameters, how it works
├── LICENSE                  # MIT sidecar
├── assets/
│   ├── Dockerfile           # FROM autonomous-pdd:latest + specify-cli + template
│   ├── vibe-config.toml     # baked Vibe tool policy (baseline denylist)
│   └── opencode.json        # baked reviewer permissions + Mistral provider
├── personas/
│   ├── architect.md         # intake, design, PR summary
│   ├── coder.md             # implementation steps, rebuttals/fixes
│   └── reviewer.md          # adversarial reviews (read-only)
├── workflow/
│   └── workflow.yml         # the spec-kit workflow (the orchestrator)
├── references/references.md # Docker, Vibe, opencode, spec-kit links
└── scripts/
    ├── setup.py             # install (guards the sibling skill) + build
    ├── build_image.py       # build/tag autonomous-pdd-spec-kit:*
    ├── scaffold_pdd.py      # PDD tree + summary.md + run-context.md
    ├── gen_container_config.py  # {checkout_root}.run/params.json
    ├── launch_container.py  # verify, mount, start, report
    ├── run_workflow.py      # baked container entrypoint
    ├── run_config.py        # shared constants and env contract
    └── git_identity.py      # identity resolution (baseline copy)
```

SOP step 1 runs the sibling skill's `create_project.py` unchanged;
`setup.py` and `launch_container.py` guard its presence. The image builds
`FROM autonomous-pdd:latest`, so the base image must exist first.

## Workflow design

The workflow declares `project_dir` and `branch` inputs plus the three
budgets, `reviewer_model`, `coder_model`, `coder_thinking`,
`enable_final_gate`, and `final_gate_verdict`. Top-level steps:

1. `architect-intake` (prompt, vibe): codebase summary, idea honing,
   research; commit `PDD intake for {branch}`.
2. `architect-design` (prompt, vibe): design + plan; commit `PDD design for
   {branch}`.
3. `design-review` (do-while): round counter (shell) → review (prompt,
   opencode, captured) → rebuttal-if-blocked (prompt, vibe). Condition:
   continue while the verdict is not a clean READY and the artifact-derived
   round number is below `max_design_review_rounds`.
4. `design-budget-note` (if): on a final BLOCKED verdict, append a
   `PDD summary update` note to `summary.md`.
5. `implement` (do-while): one plan step per iteration (`impl-step`,
   captured, replies `STEP`/`DONE`), guarded per-step code review
   (`impl-review-phase` if → reset (shell) + `impl-review` do-while +
   budget note). Condition: continue until a clean `DONE`.
6. `final-gate` (if `enable_final_gate`): a gate step with
   `verdict_input: final_gate_verdict`, `on_reject: abort`.
7. `final-review` (do-while): same shape as the design loop against
   `max_final_review_rounds`.
8. `pr-summary` (prompt, vibe): append `## PR summary`; commit `PDD PR
   summary`.

### Model and thinking-level selection

Per-step model selection is per harness, not per persona, and each channel
is set the way that harness actually reads it (verified in the spec-kit
engine source):

- **Review steps (opencode)**: the `reviewer_model` workflow input
  (default `mistral/zai-glm-5-3#max`, matching the repo's opencode
  reviewer agent) is forwarded per step with `-m`; the `#<effort>` suffix
  is opencode's thinking-effort syntax.
- **Coding steps (vibe)**: the vibe adapter deliberately drops the
  per-step `model:` setting (it "selects its model out of band via
  `active_model` in its config (or `VIBE_ACTIVE_MODEL`)"), so the
  `coder_model` and `coder_thinking` inputs travel out of band: the
  launcher exports `PDD_VIBE_MODEL`/`PDD_VIBE_THINKING`, and the
  entrypoint's `apply_vibe_model_settings()` translates them into
  `VIBE_ACTIVE_MODEL` and appends `--thinking <level>` to
  `SPECKIT_INTEGRATION_VIBE_EXTRA_ARGS` (the adapter shlex-splits and
  appends that variable to every `vibe -p` invocation). Unset or empty
  values leave both channels untouched.
- Neither integration declares `supported_dispatch_settings`, so the
  workflow-level `reasoning_effort`/`context_size` settings are rejected
  by the engine and are not used.

Defaults mirror the baseline's dominant choices (`deepseek-v4-1-flash-1017`
with thinking `max` for the vibe steps). **Recorded divergence:** the
baseline's per-agent Vibe presets (architect on `mistral-large-4-0` with
`high` thinking, coder on `deepseek-v4-1-flash-1017` with `max`) cannot be
reproduced here — all vibe-dispatched steps share one model and one
thinking level, because the adapter provides no per-step channel. This is
documented as an upstream feature request in the README's known
divergences.

### Loop mechanics

- **Round derivation**: the counter shell step counts the phase's review
  files on disk (`ls | grep -c`) and prints `{"round": n}` with
  `output_format: json`. The comparison against the string input uses the
  expression language's numeric-string coercion.
- **Safe-biased conditions**: a loop exits only on
  `exit_code == 0 and stdout contains 'VERDICT: READY' and not
  stdout_truncated and not timed_out`. Filter chains are parenthesized.
- **Literal caps**: `max_iterations` (25 / 50 / 25 / 10 by loop) is the
  engine's safety bound only; the real budgets live in the conditions.
- **State files**: the per-step code-review round counter lives at
  `{{ context.workflow_dir }}/.state/impl-review-round`, reset per
  implementation step by a shell step.

### Commit grammar

Fixed messages, committed by the coding steps with an exact-message check
against `git log` first (idempotent under at-least-once resume):
`PDD project setup for {branch}` (host), `PDD intake for {branch}`,
`PDD design for {branch}`, `PDD design review round {n}`,
`PDD implementation step {n}: {title}`, `PDD code review {k}`,
`PDD final review round {n}`, `PDD PR summary`.

## Container design

### Image

`FROM autonomous-pdd:latest` inherits the pinned Vibe CLI, opencode,
Node/npx, uv, and the baked base skills. New layers: `uv tool install
specify-cli==${SPECIFY_CLI_VERSION}` (the only new pin, an `ARG`), the
workflow package, personas, entrypoint, and harness configs, then the
template project: `specify init /opt/specify-template --integration vibe`;
`cd /opt/specify-template && specify integration install opencode
--integration-options="--configure-ignore-file"`; `cd
/opt/specify-template && specify workflow add /opt/workflow --dev`. No
catalogs are consulted at run time.

### Entrypoint (`run_workflow.py`)

1. Copy `/opt/specify-template/.specify` into the checkout when missing.
2. Write the baked `vibe-config.toml` to `.vibe/config.toml` and the baked
   `opencode.json` to `.opencode/opencode.json` (the reviewer permission
   set: read-only git, edit only review artifacts, Mistral provider bound
   to `MISTRAL_API_KEY`).
3. Append `.specify/`, `.vibe/`, `.opencode/` to `.git/info/exclude`
   (local-only, idempotent), so run infrastructure never reaches the
   pushed branch while run state survives container restarts.
4. Start `specify workflow run autonomous-pdd-spec-kit --input …` from the
   PDD_* env vars, or resume the saved run id when its status is paused or
   failed. The run id is derived from the new
   `.specify/workflows/runs/<run_id>/` directory (streaming-safe; no
   output parsing) and persisted in
   `.specify/autonomous-pdd-spec-kit-run-id`.

### Host scripts

The generator writes only the host-only `params.json` (the launcher's drift
guard compares it) and removes a stale `env.txt` or sibling `vibe/` tree;
the launcher mirrors the baseline's verification, key-by-name, mount, and
report contracts against `autonomous-pdd-spec-kit:latest`, adding the
workflow status/resume hints.

## Requirements traceability

| # | Requirement | Mechanism |
| --- | --- | --- |
| 1 | Bounded multi-agent review loops | Three `do-while` loops; artifact-derived round numbers vs budget inputs; literal `max_iterations` safety caps |
| 2 | Vibe + opencode in one workflow | Per-step `integration:`; official multi-install keys |
| 3 | Custom personas on both | `personas/*.md` referenced by step prompts |
| 4 | Fresh reviewer per step | Fresh CLI invocation per step (structural) |
| 5 | Skills as steps, deterministic host logic | Persona/prompt instructions reference the baked skills; `shell` steps own counters and notes |
| 6 | Autonomous gating | Captured `VERDICT:` lines + safe-biased conditions with truncation/timeout guards; prompt `timeout:` values sized for coding (7200/3600) |
| 7 | Stop/resume + optional gate | Engine run state + saved run id; `gate` with `verdict_input`, headless resume |
| 8 | Docker, no cloud, no telemetry, no catalogs | Template project built at image build time; `--dev` workflow install; no catalog calls at run time |

## Open items (recorded, not resolved)

- The live unattended E2E run (the rough idea's success criteria) has not
  been executed, including the interrupt/resume and gate variants.
- The adversarial design/code/final review rounds were not run.
- The `reviewer_model` default must be confirmed servable by a raw Mistral
  API key.
- Nested `do-while` execution is verified structurally against the engine
  source but not yet exercised in a live run.
