# Step 1 review — round 2

Reviewed change: commits `1e8d8cb` ("PDD implementation step 1") and
`361880c` ("PDD code review step 1 round 1", HEAD) — the step and its
round-1 fix. Contract: `implementation/plan.md` → Step 1 (objective, files
touched, test requirements, Implementation notes) and Working agreements;
design C1, C2, C4, D1, D2, D3 and the Error Handling row for a pre-change run
directory.

Files read beyond the diff: all four scripts end to end (`run_config.py`,
`scaffold_pdd.py`, `gen_container_config.py`, `launch_container.py`,
including `check_generated_parameters` and the `docker run` assembly), the
whole hermetic suite's scaffold / generator / launcher groups and their
fixtures, `tests/lib.sh` and `tests/skills/autonomous-pdd/lib.sh` (assertion
semantics), `test-e2e-autonomous-pdd.sh`'s gen/launch invocations, the golden
fixture tree, `AGENTS.md` rules 7/9/14/16, and the design's Testing Strategy
and C7 ownership table.

## Verification limit (unchanged from round 1)

This sandbox denies executing the suite or the scripts (approval callback), so
"687 tests, 0 failures / ruff clean / mypy clean" cannot be re-run here. Every
claim below was therefore re-derived statically rather than trusted, and the
one thing that cannot be recomputed without execution — the loop-expanded
runtime total — is listed under "Not verified".

## Round-1 finding status

### 1 (must fix) — value collisions hid a transposed parameter: **resolved**

I re-derived each of the three mutations the rebuttal claims, against the code
as committed (not against the rebuttal's description):

| Mutation | Emitted value | Failing assertion(s) | Matches rebuttal |
| --- | --- | --- | --- |
| `launch_container.py:447` `args.max_final_review_rounds` in the coding slot | `-e PDD_MAX_CODING_ROUNDS_PER_CODER=2` | `passes the coding-round limit` only (drift guard uses the unchanged `given` dict, so it still passes; reviewer slot still `7`) | yes |
| the two new positional arguments swapped at the `run_env` call | `=7` / `=6` | both `-e` assertions | yes |
| `scaffold_pdd.py:107` entry rendered from `args.max_design_review_rounds` | `- max_coding_rounds_per_coder: 4` (explicit fixture), `: 5` (defaults fixture) | `records max_coding_rounds_per_coder` and `defaults max_coding_rounds_per_coder to 2` | yes |

The three checks the task asked for:

- **Emitted value.** The launcher fixture now generates its run directory with
  `6`/`7` (`test-autonomous-pdd.sh:1274-1275`) and launches with the same two
  values in `LAUNCH_ARGS` (`:1285`), next to budgets `4`/`3`/`2`. All five
  numbers differ, so the flag → `params.json` → drift-guard → `run_env` chain
  carries a distinct value at every hop, and a duplicated argument anywhere in
  it changes the emitted number. Same for the scaffold explicit fixture
  (`4`/`3`/`2` + `6`/`7`, `:591-596`).
- **Assertion.** `-e PDD_MAX_CODING_ROUNDS_PER_CODER=6` / `-e
  PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER=7` (`:1334-1337`) are literal, anchored on
  the `-e ` prefix, so either a bad value or a bad name fails them; the summary
  patterns are `^…$`-anchored (`:618-621`).
- **Can another assertion match the same line?** No. I checked the four
  distinct line shapes: `summary.md` lines are whole-line anchored and each
  carries exactly one number; `params.json` patterns include the quoted key
  name; the generator's env-table rows carry the backticked var name plus a
  single backticked value and digit-free prose ("Coding rounds before the Coder
  instance is respawned" — no incidental digits that could satisfy `.*4` /
  `.*1`); the docker stub log is one line per invocation and no other `-e`
  literal is a prefix or suffix of the new ones. A swap between the two new
  entries inside `run_config.run_env`'s return list is caught the same way.

The generator surface keeps its default-values assertions on `2`/`3` (which
collide with the final and step budgets) exactly as round 1 instructed; the
added explicit fixture (`:1032-1051`, `4`/`1` against defaults `5`/`5`/`3`)
covers both `params.json` and the env table with unique values, so a
transposition on that surface fails too.

### 2 (optional) — two log assertions that could not fail: **correctly dropped, no coverage lost**

The two `assert_file_not_grep '^run ' "$LAUNCH_LOG"` lines are gone
(`:1685-1698`) and nothing replaced them. That is right, and dropping them cost
nothing:

- The guard cases invoke `"$LAUNCH"` directly, not through `LAUNCH_ENV`, so the
  stub is not on `PATH` and `DOCKER_STUB_LOG` is unset — the log can never be
  written.
- Even with the stub reachable, `parse_args` is the first statement in `main`,
  so argparse exits 2 before any subprocess.
- With `type=positive_int` removed, `0` / `x` fall through as strings into
  `check_generated_parameters`, which refuses them as drift (`6 != '0'`) and
  still exits 2 before `docker run` — so the reviewer's other option
  (`"${LAUNCH_ENV[@]}"`) would not have produced a fail-able assertion either.

The discriminating signals remain `assert_rc 2` + `assert_err_grep 'positive
integer'`, which do fail for the right reason in all three scripts (removing
the validator makes the scaffold create `.agents` and the generator write the
run dir, failing `assert_missing`; in the launcher the message check fails).
Dropping them also matches the shape of the neighbouring
`--max-final-review-rounds 0` case, which never had one.

## Contract conformance (Step 1 surfaces → a test that can fail for the right reason)

| Surface (C1/D1/D2/D3) | Code | Test |
| --- | --- | --- |
| Flags, defaults 2/3, `positive_int` in all three scripts | `scaffold:73-77`, `gen:126-130`, `launch:89-93` | `:757/:766`, `:1186/:1194`, `:1689/:1694` (rc 2 + `positive integer`, plus `assert_missing` on the scaffold/generator) |
| `summary.md` lines after `max_final_review_rounds` | `scaffold:107-108` | `:618-621` (explicit `6`/`7`), `:647-650` (defaults `2`/`3`) |
| `params.json` keys as ints | `gen:415-416` | `:1044-1047` (explicit `4`/`1`), `:810-813` (defaults) |
| Generator env-table rows, rendered values | `gen:315-321` | `:1048-1051` (explicit `4`/`1`), `:1014-1015` (defaults) |
| Drift guard fields | `launch:290-291` | `:1484-1495` (both fields named), old-format `:1500-1519` (names `max_coding_rounds_per_coder`, `gen_container_config.py`, no `run ` line, fixture restored) |
| Env vars appended after `PDD_MAX_FINAL_REVIEW_ROUNDS`, signature order per D3 | `run_config:62-63,75-76`; call site `launch:442-449` | `:1334-1337`; defaults equality is additionally pinned by the fixtures that omit the flags on both sides (`LAUNCH_PLUS`, `LAUNCH_SHORT`, `LAUNCH_BARE` — a launcher default that disagreed with the generator would trip the drift guard there) |
| `values` placeholders | `gen:373-374` | Unused by templates until Step 2; the plan records that and the golden comparison is therefore unaffected — correct for this step |

- **Old-format ordering claim holds.** `given` is built in insertion order with
  `max_coding_rounds_per_coder` before `max_review_rounds_per_reviewer`, both
  before `read_only_mount_paths`, and the heredoc reproduces every other field
  byte-for-byte (`$LAUNCH_DIR/ro-src/dep` is what `split_csv` stored), so the
  first reported mismatch is the missing coding key as the notes state.
- **No stale expectations.** `rg` over the suite shows only `6`/`7` (delivery),
  `2`/`3` (defaults), `4`/`1` (explicit), `5`/`1` (drift) — no leftover `4`/`2`
  from the pre-fix scaffold fixture.

## The plan's Implementation notes vs the code and its counts

- **Counts.** Static assertion call sites: `551` at the pre-step base
  (`f380100`) → `592` now, i.e. `+41` added and `0` removed, which reproduces
  the notes' "41 new assertions (suite 646 → 687)". The pre-fix commit
  `1e8d8cb` shows `+43`, matching the rebuttal's "43 → 41 (was 646 → 689)".
  None of the new assertions sits in a loop, so the runtime delta equals the
  site delta and `687` follows arithmetically from the recorded baseline.
- **Placement and values.** Every factual claim in the notes checks out: the
  `given` order, the "names the coding field first" consequence, the explicit
  generator fixture living in the env-var-table group, the drift cases on `5` /
  `1`, the old-format heredoc without the keys and its restore, and the ruff
  wrapping of the `--max-review-rounds-per-reviewer` call in all three scripts.
- **The over-claim round 1 flagged is fixed.** The notes no longer say the
  drift cases prove delivery; they now say the drift cases show rejection, not
  delivery, and name the three surfaces that do carry non-default values.

## Did the fix reach outside step 1? No

`git show --name-only HEAD` = the two review files, `plan.md`, `summary.md`,
and `tests/skills/autonomous-pdd/test-autonomous-pdd.sh`. The four scripts are
byte-identical to `1e8d8cb`, and no file under
`tests/skills/autonomous-pdd/fixtures/` changed. The golden group compares only
the seven rendered `vibe/` files (`:819-826`, `:863`), the templates still do
not reference the two new placeholders, and the golden generator invocation
passes no new flags, so regeneration output stays byte-identical: the golden
fixtures cannot have been affected. The e2e suite generates and launches with
matching values on both sides (both omit the new flags → `2`/`3`), so no new
drift is introduced there and Step 4's `1`/`1` assertions are still open work
by design.

## What I considered and did not raise

- The defaults-case assertions (`2`/`3`) and the golden fixture still use
  values that repeat other budgets on the same fixture, so those particular
  assertions cannot detect a transposition on their own. That is the state
  round 1 explicitly asked to keep (Step 2's regeneration plan depends on the
  rendered defaults), and the explicit fixtures make the same code paths
  fail-able, so there is nothing left to fix here.
- No test pins that the two `summary.md` lines or the two env-table rows come
  *after* `max_final_review_rounds`, nor that `run_env`'s list order matches
  D3. Order has no consumer here (everything reads by name / per `-e` flag) and
  the suite has never asserted ordering for the pre-existing budgets, so this
  is style, not coverage.
- The step's declared command `make lint typecheck && tests/run.sh` still
  cannot be green in this environment (`make` absent; `test-install.sh`
  42/54). That is the recorded sandbox gap, not a regression, and nothing in
  the changed files touches that suite.

## Not verified here

- The runtime total `687`, `0 failures`, and the ruff/mypy results — the
  sandbox denies executing the scripts and the suite. The static delta and
  loop-freeness make `646 + 41 = 687` consistent, and round 1 reached the same
  baseline independently; the numbers are not contradicted anywhere.
- The step's demo values (`summary.md` lines `4`/`2` from a scratch run) —
  plausible and consistent with `render_summary`, but not re-run.

## Findings

None. The round-1 must-fix is genuinely resolved (the values now make a
transposed argument fail through both the emitted value and the assertion),
the optional finding was dropped for the right reason and deleted no coverage,
every Step 1 surface has a test that fails for the reason it names — including
both drift refusals naming their field and all six `positive_int` rejections —
the plan's Implementation notes match the code and the counts, and the fix
touched nothing outside the step's files or the golden fixtures.

Looks good. Ship.
