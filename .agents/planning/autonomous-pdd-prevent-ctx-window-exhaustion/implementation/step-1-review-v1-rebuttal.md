# Step 1 review round 1 — rebuttal

Answers `implementation/step-1-review-v1.md` (`Verdict: fix 1`). Both
findings accepted; nothing rejected.

## Finding 1 (must fix) — value collisions hide a transposed parameter

**Accepted, fixed as proposed.** The two fixtures that prove the flag → value
mapping now use one value pair that appears nowhere else in them, `6`/`7`:

- `tests/skills/autonomous-pdd/test-autonomous-pdd.sh` scaffold explicit
  fixture (`--max-coding-rounds-per-coder 6`,
  `--max-review-rounds-per-reviewer 7`) and its two `summary.md`
  assertions (`^- max_coding_rounds_per_coder: 6$`,
  `^- max_review_rounds_per_reviewer: 7$`); the fixture's other budgets stay
  `4`/`3`/`2`.
- Same file, launcher fixture: the two flags are added to the run-dir
  generation and to `LAUNCH_ARGS`, and the two `-e` assertions became
  `-e PDD_MAX_CODING_ROUNDS_PER_CODER=6` /
  `-e PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER=7`. The fixture's other budgets stay
  `4`/`3`/`2`, so all five values are distinct.
- Untouched, per the finding: the `$GC_RUN` golden fixture still renders the
  documented defaults 2/3 (Step 2's regeneration plan unaffected), the drift
  cases still use `5` and `1` (both differ from 6/7 and still name their
  field), and the old-format `params.json` heredoc still omits both keys (it
  still names `max_coding_rounds_per_coder` first).

**Verified the assertions can fail for the reason they claim** (each mutation
applied in the working tree, suite run, mutation reverted):

| Mutation | Suite result |
| --- | --- |
| `launch_container.py` `run_env` call: `args.max_final_review_rounds` in place of the coding-round argument (the finding's concrete case) | 1 failure: `passes the coding-round limit` |
| `launch_container.py` `run_env` call: the two new positional arguments swapped | 2 failures: `passes the coding-round limit`, `passes the reviewer-round limit` |
| `scaffold_pdd.py` `render_summary`: coding-round entry rendered from `args.max_design_review_rounds` | 2 failures: `records max_coding_rounds_per_coder`, `defaults max_coding_rounds_per_coder to 2` |

The reverted tree is byte-identical to the reviewed commit for all four
scripts (`git diff` shows only the test file and `summary.md`), and the
unmutated suite is green.

## Finding 2 (optional) — two new log assertions cannot fail

**Accepted, fixed by dropping them.** The launcher guard cases for
`--max-coding-rounds-per-coder 0` and `--max-review-rounds-per-reviewer x`
no longer truncate `$LAUNCH_LOG` or assert `^run ` in it. The reviewer's
other option (run the cases through `${LAUNCH_ENV[@]}`) would not have helped:
with the validator removed, both a `0` and a non-integer fall through to
`check_generated_parameters`, which refuses them as drift (exit 2, no
`docker run`), so the log assertion cannot fail either way. The real signals
are `assert_rc 2` plus `assert_err_grep 'positive integer'`, which remain, and
the cases now match the shape of the neighbouring
`--max-final-review-rounds 0` guard.

## Effect on the step's records

- New assertion count: 43 → 41 (suite 646 → 687, was 646 → 689); the plan's
  Step 1 Implementation notes were updated with the new values, the corrected
  claim about non-default coverage on all three surfaces (the drift cases only
  show rejection), the mutation checks above, and the reason the two log
  assertions were dropped. No other plan text changed.
- Gates re-run after the fix (this sandbox has no `make`):
  `uvx ruff check` → pass; `uvx ruff format --check` → pass;
  `uvx mypy --python-version 3.11 skills/autonomous-pdd/scripts` → pass;
  `tests/run.sh` → `test-autonomous-pdd.sh: 687 tests, 0 failures` and 4 of 5
  suites OK; `tests/test-install.sh` still fails 42/54 for the pre-existing
  `make: command not found` reason recorded in the plan notes.
