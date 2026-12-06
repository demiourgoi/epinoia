Reviewer: juanrh (ponytail review, round 3 on this change, posted on PR #9;
quoted from the PR with light formatting only)

What this change does: it adds the `autonomous-pdd-spec-kit` skill, which
runs the unattended PDD process inside a container, with a spec-kit workflow
(not a Manager agent session) as the orchestrator. The workflow loops over
design, per-step code review, and final review; the image bakes the
workflow, personas, and a template spec-kit project; host scripts scaffold
the PDD tree, generate the run config, and launch the container.

I assumed the load from the README: one operator, one container per branch,
runs lasting hours with resume. I read the diff and the connected code
(entrypoint, launcher, generator, scaffold, workflow, personas, tests), and
ran `make lint`, `make typecheck`, and the hermetic suite (95/95 pass).

## Must fix

1. **The headless gate approval cannot actually happen**
   (`scripts/run_workflow.py`, `workflow/workflow.yml`,
   `scripts/launch_container.py`)
   - **What this is:** with `enable_final_gate: true`, the run pauses at
     the gate. The operator is told to approve headless with `specify
     workflow resume <run_id> --input final_gate_verdict=approve`.
   - **Problem:** at the gate the specify CLI exits (that is why a
     *resume* is needed), so the detached container stops. `docker exec`
     then fails on a stopped container, and `specify` is not installed on
     the host. The fallback — re-launch — runs the entrypoint's resume
     path, but `workflow_inputs()` only forwards the five `PDD_*` inputs;
     `final_gate_verdict` is not in `INPUT_ENV` and the launcher has no
     flag for it. So the resume re-enters the gate with an empty verdict
     and pauses again: a gated run is stuck in a pause-restart cycle.
   - **Fix:** add `final_gate_verdict` to `INPUT_ENV` (env
     `PDD_FINAL_GATE_VERDICT`, forwarded only when set), and add a matching
     `--final-gate-verdict` option to `launch_container.py` so a re-launch
     can pass the approval.

## Should fix

2. **A budget exhausted by a timeout is recorded nowhere**
   (`workflow/workflow.yml`, the three budget-note steps)
   - **Problem:** each note fires only when the last verdict was exit 0
     *and* its output contains `VERDICT: BLOCKED`. A verdict step that
     times out (or is truncated, or exits non-zero) on the last allowed
     round also exhausts the budget, but none of the notes fire, so the
     run proceeds silently against the documented promise.
   - **Fix:** make each note's condition the exact inverse of the loop's
     clean-exit condition ("not a clean READY").

3. **A DONE reply that mentions "STEP" in prose triggers a phantom code
   review** (`workflow/workflow.yml`)
   - **Problem:** the `impl-step` prompt pins the word `DONE` to a single
     final occurrence, but puts no such rule on `STEP`. A legitimate DONE
     reply can say "STEP 4 was the last step"; `contains('STEP')` then
     fires the review phase on an already-reviewed step.
   - **Fix:** extend the prompt: "The words STEP and DONE must each appear
     exactly once in your reply and only as that final line."

## Nice to have

4. **`positive_int` exists three times in one scripts directory**
   (`scripts/scaffold_pdd.py`, `scripts/gen_container_config.py`,
   `scripts/launch_container.py`)
   - **Fix:** move `positive_int` into `run_config.py` and import it.
     `normalize_checkout_root` can move too, or stay if you prefer scripts
     self-contained.

What I checked and found solid: the trust boundary (key by name only, never
in the docker argv — the test even asserts it), the git denylist baked into
`vibe-config.toml` and `opencode.json`, the safe-biased loop conditions,
the idempotent per-line exclude append, the merge instead of replace for
the opencode config, and the run-id persistence/resume logic.

Verdict: fix 1 first; 2 and 3 are small and worth taking in the same pass.
Lean: -30 lines possible.
Not checked: a live container run — no Docker daemon or Mistral key here.
