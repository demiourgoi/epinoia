# Rebuttal: summary review round 1 (PR review, round 3 on this change)

All four findings reviewed; 1, 2, and 3 are accepted and fixed in the
same pass. Finding 4 is accepted for `positive_int` and declined for
`normalize_checkout_root`, with the reason below.

1. **Gate approval dead path** — accepted, fixed exactly as proposed.
   `final_gate_verdict` is now in the entrypoint's `INPUT_ENV` (env
   `PDD_FINAL_GATE_VERDICT`, forwarded only when non-empty, so an unset
   verdict keeps a paused gate waiting), `run_env` always carries the
   variable, and `launch_container.py` takes `--final-gate-verdict`
   (default empty). The docs that advertised the impossible paths were
   corrected too: SKILL.md's parameter description, hand-off constraint,
   and troubleshooting entry, the README's gate how-to, and the gate's own
   `message` now all say the same thing — the gate stops the container, so
   approval is a re-launch with `--final-gate-verdict approve`. One design
   note: the verdict is deliberately **not** part of `params.json` or the
   drift guard. An approval never changes what the run does, only that it
   may continue, so making it a guarded parameter would refuse the exact
   re-launch the fix exists to enable (the first gated launch has an empty
   verdict, the approving re-launch has `approve`). The reasoning is
   recorded in `run_config.py`'s `run_env` docstring and the knowledge
   base's interface entry.

2. **Timeout-exhausted budgets recorded nowhere** — accepted, fixed. All
   three budget-note conditions are now the exact inverse of their loop's
   clean-exit condition (`not (exit 0 and contains('VERDICT: READY') and
   not truncated and not timed out)`), and the note texts say "exhausted
   without a clean approval" instead of claiming an explicit BLOCKED. The
   suite gained per-note assertions that the condition references the
   READY token and the `timed_out` guard.

3. **Phantom review from "STEP" in prose** — accepted, fixed with the
   proposed sentence: "The words STEP and DONE must each appear exactly
   once in your reply and only as that final line; never use them in
   prose, or the loop could stop early or review a step twice." The suite
   pins the sentence.

4. **`positive_int` triplication** — accepted for `positive_int`: it is a
   pure function, so it moved to `run_config.py` and the three scripts
   import it (the generator and launcher already imported the module, and
   the scaffold now does too). **Declined for `normalize_checkout_root`:**
   unlike `positive_int`, it is not pure — it exits the process through
   each script's own `die()`, whose messages carry the per-script `PROG`
   prefix, and moving it would either couple the helper to one script's
   `die` or thread a failure callback through it for two call sites. The
   sibling skill keeps the same function local per script for the same
   reason, so the duplication is the established pattern here, not drift.

Verification after the fixes: `make lint` and `make typecheck` clean, the
hermetic suite now at 103 checks / 0 failures (six new assertions: the
three budget-note conditions, the STEP/DONE pin, the forwarded gate
verdict, the unset-verdict non-forwarding, and the launcher flag reaching
the container env), `validate-skill.py` 0/0, and spec-kit's
`validate_workflow` still accepts the workflow definition.
