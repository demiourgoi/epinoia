# Summary: the autonomous-pdd-spec-kit agent skill

## Status

Implementation complete; the review rounds are run, with the process
deviations recorded here rather than hidden.

**Review rounds:** design review rounds 1-2 and the per-step reviews were
run post-hoc by the implementing agent; a third round — an independent PR
review by juanrh (`summary-review-v1.md`) — found four more findings: the
headless gate-approval path was impossible as documented (the gate pause
stops the container, and the resume path never forwarded the verdict), a
timeout-exhausted budget was recorded nowhere, a DONE reply mentioning
"STEP" in prose could trigger a phantom review round, and the
`positive_int` helper was triplicated. The first three are fixed, the
fourth is fixed for `positive_int` and declined for
`normalize_checkout_root` (it exits through each script's own `die()`;
the sibling skill keeps it local per script for the same reason); see
`summary-review-v1-rebuttal.md`. Design review round 1
(`design/detailed-design-review-v1.md`) found eight real findings —
including a Dockerfile user-ordering bug that would have failed a clean
image build, an opencode-config replacement that dropped the integration's
own keys, a non-idempotent git-exclude append, a missing `specify` guard,
and a verdict-token false-ship hole — all accepted and fixed in the
rebuttal; round 2 ships. Per-step code reviews exist for all eight
implementation steps (`implementation/step-N-review-v1.md`), all shipping,
with the findings cross-referenced to design round 1. Round 2 records the
residual: the verdict rules are prompt-level enforcement, not a parser.

A follow-up comparison against the `avoid-env-txt-file` project
confirmed this skill inherits its contract wholesale (the mode-600
`~/.mistral_key` read, `--env MISTRAL_API_KEY` by name only, no key file
ever written, the corrected container-env-var honesty in the pitfalls)
and closed the two deltas found: the stale-layout cleanup (`env.txt`,
sibling `vibe/`) now runs in the launcher as well as the generator — moved
to `run_config.py` as one shared helper — so a launcher-only resume cannot
leave a pre-`avoid-env-txt-file` key copy beside the checkout, and the
launcher docstring's absolute run-directory claim is scoped to what is
actually true (nothing from the run directory is mounted, so no session
logs land there; the key is still a container process env var).

A follow-up comparison against the
`autonomous-pdd-prevent-ctx-window-exhaustion` project closed that
project's Q5 gap in this skill: the reviewer persona, the three review
prompts, and the scaffold's run-context contract now all require a
reviewer writing round N to first read every earlier review file for the
same artifact and its rebuttal — a fresh instance's memory is the file
trail, so a finding already rebutted with evidence is never re-raised.

A follow-up model-selection comparison against the baseline closed the
per-harness parity gap. The baseline sets each Vibe agent's model and
thinking effort via per-agent `active_model` presets (architect
`mistral-large-4-0` with `high`, coder `deepseek-v4-1-flash-1017` with
`max`, reviewers on opencode `mistral/zai-glm-5-3#max`); the spec-kit vibe
adapter deliberately drops a per-step `model:` setting (it selects its
model out of band via `VIBE_ACTIVE_MODEL`) and neither integration
declares `supported_dispatch_settings`, so workflow `reasoning_effort` is
unusable. Parity is therefore per harness, not per persona: the reviewer
model stays the `reviewer_model` input (default now
`mistral/zai-glm-5-3#max`, matching the repo's opencode reviewer), and
the vibe steps gain `coder_model` (default `deepseek-v4-1-flash-1017`) and
`coder_thinking` (default `max`), plumbed launcher → env
(`PDD_VIBE_MODEL`/`PDD_VIBE_THINKING`) → entrypoint
(`apply_vibe_model_settings()` → `VIBE_ACTIVE_MODEL` and
`SPECKIT_INTEGRATION_VIBE_EXTRA_ARGS="--thinking <level>"`). The one thing
that cannot be reproduced — a distinct architect model, since all
vibe-dispatched steps share one model and thinking level — is recorded as
a known divergence and an upstream feature request in the README.

**Gates:** `make lint` and `make typecheck` clean after the fixes, the
hermetic suite at 112 checks / 0 failures, `validate-skill.py` at 0 errors /
0 warnings, and spec-kit's `validate_workflow` accepting
`workflow/workflow.yml` with zero errors (run against
`github/spec-kit@main`'s engine source). The full `tests/run.sh` is green
except the pre-existing opencode-dependent ponytail suite, which fails
identically on `main` in the development environment.

**Not done, as explicit follow-ups:**

- The live unattended E2E run was **not** executed: the rough idea's
  success criteria (one full run on a real repo with commits per phase and
  bounded rounds across vibe and opencode; an interrupt/resume cycle; the
  gate variant) are unverified against a real container, image build, and
  Mistral API key. The round-1 finding 1 fix (the image build) is verified
  against the Dockerfile's layer semantics, not a real build.
- The planning artifacts in this directory were reconstructed after the
  implementation was written against the source design note, not produced
  step by step as the work progressed; `idea-honing.md` Q10 states this.

## Artifacts created (planning phase)

- `rough-idea.md` — the goal, ported from the source design note
  `autonomous-pdd-on-spec-kit.md` (Google Drive folder `Mistral/spec-kit`),
  with the stays/changes split, the eight requirements, and the success
  criteria.
- `idea-honing.md` — eleven answered questions (Q1–Q11, the last added
  post-hoc with the model/thinking parity decision); the answers not
  decided by the source note are marked **assumption**.
- `research/spec-kit-workflows.md` — the workflow engine's model, step
  types, expression language, integration dispatch, and the
  current-project command semantics, verified against the engine source.
- `research/baseline-skill.md` — what the `autonomous-pdd` baseline
  contributes verbatim, what is deliberately dropped, and what changes
  mechanism.
- `design/detailed-design.md` — the component layout, the workflow design
  (steps, loop mechanics, commit grammar), the container design, and the
  requirements traceability table, with its status note stating that the
  design review rounds were not run.
- `implementation/plan.md` — 8 steps, all complete, each with its
  "Implementation notes" recording the deviations (the persona-guard
  ordering, the `impl-review-phase` guard, the git_identity copy, the
  runs-directory run-id derivation, the per-directory mypy target, and the
  test-stub fixes).
- This summary.

## Overview of the design

The host-side SOP, trust boundary, and artifacts-on-disk contract stay as
in `autonomous-pdd`; SOP step 1 runs the sibling skill's
`create_project.py` unchanged. The in-container Manager agent session is
replaced by the `autonomous-pdd-spec-kit` spec-kit workflow: coding steps
dispatch to `vibe`, adversarial review steps to `opencode` (model from the
`reviewer_model` input), and the engine owns sequencing, persisted run
state, checkpoints, and resume. Three `do-while` review loops (design,
per-step code review inside the implementation loop, final review) branch
on captured `VERDICT: READY`/`VERDICT: BLOCKED` replies with safe-biased
conditions — a truncated or timed-out capture can never read as READY —
and their round numbers are derived from the review artifacts on disk, so
the `max_*_review_rounds` caps hold across resumes; an exhausted budget
records open findings in a `PDD summary update` note and proceeds. Every
step is a fresh CLI invocation, so the baseline's respawn limits
disappear. The image builds `FROM autonomous-pdd:latest` plus a pinned
`specify-cli` and a build-time spec-kit template project, so runs make no
catalog calls; the entrypoint copies the template into the checkout,
writes the baked harness tool policies, keeps `.specify/`, `.vibe/`, and
`.opencode/` out of commits via `.git/info/exclude`, and starts or resumes
the workflow run. See `design/detailed-design.md` for the full design and
`skills/autonomous-pdd-spec-kit/README.md` for the shipped manual,
including the "Known divergences from autonomous-pdd" section.

## PR summary

Add a new distributable skill, `skills/autonomous-pdd-spec-kit/`, that runs
Prompt-Driven Development fully unattended with a spec-kit workflow engine
as the orchestrator — a port of `autonomous-pdd` per the
`autonomous-pdd-on-spec-kit` design note.

What it adds:

- `workflow/workflow.yml`: the PDD phases as prompt steps with per-step
  integration dispatch — intake/design/coding on `vibe`, adversarial
  reviews on `opencode` — three bounded review loops with machine-readable
  `VERDICT:` replies and safe-biased conditions, per-step code review
  inside the implementation loop, an optional headless-resumable human
  gate before the final review, and a PR-summary step. Validated with
  spec-kit's own `validate_workflow` (zero errors).
- `personas/` (architect, coder, reviewer) and the scaffold-generated
  `run-context.md`: the unattended preamble, artifact layout, commit
  grammar with its idempotent exact-message check (absorbing the engine's
  at-least-once resume), and verdict contract; no state passes in-context,
  and every step is a fresh CLI instance.
- `scripts/`: the host-side SOP (scaffold, generator, launcher) mirroring
  the baseline's guards and key-by-name contract, plus the
  `run_workflow.py` container entrypoint that prepares the checkout
  (template copy, baked Vibe/opencode tool policies, local-only git
  excludes) and starts or resumes the workflow run.
- `assets/Dockerfile`: `FROM autonomous-pdd:latest`, a pinned
  `specify-cli` (`ARG SPECIFY_CLI_VERSION`), and a build-time spec-kit
  template project (`specify init --integration vibe`, opencode with
  `--configure-ignore-file`, `workflow add --dev`) — no catalogs at run
  time.
- A 112-check hermetic test suite, Makefile/`test-install`/`REUSE.toml`
  wiring, and knowledge-base updates (`AGENTS.md`,
  `.agents/summary/*`, and this PDD project).

Trust boundary unchanged: git stays local-only inside the container, the
push stays on the host, and the Mistral key reaches the container only as
`--env MISTRAL_API_KEY` (name only), read from a mode-600
`~/.mistral_key`.

Known gaps, recorded in the README and this summary: the review rounds
were run post-hoc by the implementing agent (not independent reviewer
instances), and the live unattended E2E run (full run, interrupt/resume,
gate variant) has not been executed — both are follow-ups before this
skill should be trusted for real work.
