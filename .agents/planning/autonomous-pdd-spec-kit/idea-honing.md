# Idea honing: autonomous-pdd-spec-kit

The questions below were answered by the implementing agent from the source
design note and the spec-kit engine source; every answer that was not
explicitly decided by the note is marked **assumption** and is open to
revision in review.

## Q1: Does a Manager agent remain at all?

**A:** No. The workflow engine is the Manager; the SOP-level host agent does
only launch and monitor. The source note leans this way ("Current lean: the
engine is the Manager") and the engine's resumable run state plus
expression-driven control flow covers everything the Manager session did
except persona instructions, which move into the step prompts. There is no
residual role that a Manager agent would fill without duplicating the
engine.

## Q2: Keep the PDD artifact set or adopt spec-kit's own?

**A:** Keep the PDD artifacts (rough-idea/idea-honing/research/design/
implementation) as the project's artifact layer; the spec-kit integration
files (`.specify/`, `.vibe/`, `.opencode/`) are run infrastructure, excluded
from commits via `.git/info/exclude`. **Assumption:** the note calls the
comparison "not mutually exclusive" and asks for one manual end-to-end run
before deciding; this skill keeps the PDD artifact set because the rough
idea explicitly says the artifacts-on-disk contract stays as-is.

## Q3: How do the review-round caps reach the loops?

**A:** The expression language is pure (no mutable counter), so the round
number is derived from the artifacts on disk: a `shell`
step counts the existing review files and prints JSON via
`output_format: json`, and the loop condition compares that number against
the `max_*_review_rounds` workflow input. This replaces the note's
counter-file idea and is stronger: the cap holds across engine resumes
because the counter is a function of the committed artifacts, not of
volatile state. `max_iterations` stays as a literal engine-level safety cap
because the engine validates it as a literal integer >= 1 only.

## Q4: How do verdicts avoid the prompt-parsing failure modes?

**A:** Review steps are `capture: true` prompt steps instructed to end with
exactly `VERDICT: READY` or `VERDICT: BLOCKED`; the loop conditions are
safe-biased: a loop exits only on a *clean* READY (exit code 0, not
truncated, not timed out, and the READY line present). A truncated or
timed-out capture can therefore never read as approval. The baseline's
`verdict.py` ship/fix grammar is not reused: the verdict is a property of
the step reply, not of a parsed review file.

## Q5: How is the implementation phase driven without a dynamic step list?

**A:** The plan's `- [ ]` checkbox list is the state. An outer `do-while`
runs one coder step per iteration (implement the next unchecked step,
commit idempotently, reply `STEP` or `DONE`); the loop exits on a clean
`DONE`. A nested `do-while` runs the per-step code review; its per-step
round counter is a state file under `context.workflow_dir/.state`, reset by
a shell step at the start of each outer iteration. **Assumption:** nested
`do-while` loops are supported; the engine executes loop bodies through the
same generic step machinery (verified structurally in the engine source,
not yet exercised in a live run).

## Q6: Where do the personas live, and how do steps find them?

**A:** The personas are baked at
`/opt/skills/autonomous-pdd-spec-kit/personas/{architect,coder,reviewer}.md`
and every step prompt names its persona file plus the scaffold-generated
`run-context.md`, which carries the parameters, artifact layout, commit
grammar, and verdict contract. This mirrors the baseline's summary.md
contract and avoids duplicating the rules per step.

## Q7: How does the run avoid catalogs and network access beyond the API?

**A:** The Dockerfile builds a template spec-kit project at image build
time (`specify init --integration vibe`, `specify integration install
opencode --integration-options="--configure-ignore-file"`,
`specify workflow add /opt/workflow --dev`); the entrypoint copies that
template into the checkout when `.specify` is missing. **Assumption:** the
`specify` subcommands act on the current project (verified in the engine
source: no `--project` flag), so the Dockerfile `cd`s into the template
directory for each step.

## Q8: What happens to the baseline's model aliases and tool policies?

**A:** Vibe ignores the workflow `model` setting, so coder steps run on
Vibe's active model (no aliases); the reviewer model is a parameter
(`reviewer_model`, forwarded per step with `-m`; superseded by Q11 for the
model defaults and the vibe-side channels). Tool policies stay
config-level exactly as in the baseline's R6 correction: the baked
`vibe-config.toml` carries the same global `[tools.*]` denylist, and the
baked `opencode.json` restricts the reviewer to read-only git commands and
writing review artifacts only. **Assumption for the default:** the reviewer
model default `mistral/mistral-large-latest` must be servable by the raw
Mistral API key; it is a parameter precisely so this can be corrected
without code changes.

## Q9: How does resume work without the Manager's git-log reconstruction?

**A:** The entrypoint persists the run id (derived from the new
`.specify/workflows/runs/<run_id>/` directory) inside the checkout and
resumes it when `specify workflow status` reports paused or failed;
completed steps are replayed without re-execution. The engine's resume is
at-least-once, which the commit grammar absorbs: every commit instruction
requires checking `git log` for the exact message first, so a repeated side
effect is a no-op.

## Q10: Was this project run through the full PDD process?

**A:** No, and that is recorded rather than hidden. The planning artifacts
in this directory were reconstructed after the implementation was written
against the source design note; the adversarial review rounds (design,
per-step code review, final review) and the live unattended E2E run were
not executed and remain open follow-ups. The `summary.md` status section
and the skill README's "Known divergences" section both state this.

## Q11: How are the coder model and thinking level set?

**A (answered post-hoc, after the PR review of the model-selection gap):**
per harness, not per persona. Verified in the spec-kit engine source:
the vibe adapter deliberately drops a per-step `model:` setting (it
"selects its model out of band via `active_model` in its config (or
`VIBE_ACTIVE_MODEL`)"), and appends the shlex-split
`SPECKIT_INTEGRATION_VIBE_EXTRA_ARGS` to every `vibe -p` invocation;
neither integration declares `supported_dispatch_settings`, so the
workflow-level `reasoning_effort`/`context_size` settings are rejected.
Therefore the reviewer model stays the `reviewer_model` input (default
`mistral/zai-glm-5-3#max`, opencode's `#<effort>` syntax, matching the
repo's own opencode reviewer agent), while the vibe steps get two new
parameters — `coder_model` (default `deepseek-v4-1-flash-1017`) and
`coder_thinking` (default `max`) — plumbed launcher → env
(`PDD_VIBE_MODEL`/`PDD_VIBE_THINKING`) → entrypoint
(`apply_vibe_model_settings()`), which sets `VIBE_ACTIVE_MODEL` and
appends `--thinking <level>` to `SPECKIT_INTEGRATION_VIBE_EXTRA_ARGS`.
Defaults mirror the baseline's dominant choices. **Recorded divergence:**
the baseline's per-agent presets (architect `mistral-large-4-0`/`high`,
coder `deepseek-v4-1-flash-1017`/`max`) cannot be reproduced — all
vibe-dispatched steps share one model and one thinking level, an
upstream adapter limitation recorded as an upstream feature request.
Thinking effort matters dramatically, which is why it is a first-class
parameter rather than a fixed value.
