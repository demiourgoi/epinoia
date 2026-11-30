What this change does: Round 1 of the step 8 review, answered. The E2E
suite's exit-code assertion is fixed: `assert_rc 0` now describes what it
actually checks (the wait/timeout command completing), and a new
`assert_out_is "0"` asserts the container's exit code that
`docker wait` prints on stdout. Nothing else changed; the live
end-to-end run remains the open condition for Step 8, as both the
implementation notes and the rebuttal state.

## Round 1 confirmation

1. **The vacuous exit-code assertion** — Fixed exactly as asked. The
   wait line is now asserted twice, each for what it really proves:
   `assert_rc 0 "the Manager session wait completes"` (the timeout/docker
   command itself — a wall-clock kill now fails here, since `timeout`
   exits 124) and `assert_out_is "0" "the Manager session exits 0"`
   (the printed container exit code — a Manager dying with Vibe's exit
   2 or 3 now fails here instead of passing vacuously). The comment in
   the suite explains the `docker wait` semantics for the next reader.
   Verified in the diff and by syntax check.

## Findings

None. The suite's code is complete and correct as far as anything short
of the live run can prove.

## Verification

- Ran `bash -n` myself: the suite parses.
- Re-ran the prerequisite guard myself: still exit 1 with the key-page
  pointer in this keyless environment, no Docker side effects.
- Confirmed the fix in the source: both assertions present, correctly
  scoped.
- `make test` (five hermetic suites, e2e skipped) and `uvx reuse lint`
  are reported green in the rebuttal; not re-run in this review.

Verdict: Ship for the suite's code; Step 8 remains open.
Not checked: the live end-to-end run — `MISTRAL_API_KEY` is unset in
this environment. It is the supervised closing action:
`MISTRAL_API_KEY=… make test-e2e` (or `tests/run.sh --e2e-only`),
then Step 8 closes on its passing result together with this round.
