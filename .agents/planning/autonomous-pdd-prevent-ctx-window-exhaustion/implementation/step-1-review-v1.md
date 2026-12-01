# Step 1 review — round 1

Reviewed change: commit `1e8d8cb` ("PDD implementation step 1").
Contract: `implementation/plan.md` → Step 1 (objective, files touched, test
requirements, integration) and its Implementation notes; design sections C1,
C2, C4, D1, D2, D3 and the Error Handling row for the pre-change run
directory.

Files read beyond the diff: all four scripts end to end
(`run_config.py`, `scaffold_pdd.py`, `gen_container_config.py`,
`launch_container.py`), the hermetic suite's helpers (`tests/lib.sh`,
`tests/skills/autonomous-pdd/lib.sh`), the scaffold / generator / launcher
groups of `test-autonomous-pdd.sh` including the docker stub and fixture set,
`tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh`, `AGENTS.md`,
`ruff.toml`, `Makefile`.

## How I checked

- Read the delta (`git show HEAD`): 281 insertions, 1 deletion; the one
  deletion is the plan's `- [ ] Step 1` → `- [x]` tick. **Zero** deleted
  lines in the four scripts and the test suite, so no existing assertion or
  behaviour was weakened or reworded.
- Files outside the plan's "Files touched": only `implementation/plan.md`
  and `summary.md`, which the Working agreements require (checklist tick,
  Implementation notes, judgement calls). Nothing else moved.
- Call-graph check: `run_env` has exactly one caller
  (`launch_container.py:442`), `create_project.py` and `run_manager.py` are
  untouched, so the new required parameters cannot leave a stale call site.
- Counted the new assertions mechanically: 43 added `assert_*` calls, which
  matches the notes' "43 new assertions (646 → 689)". Placement matches the
  notes too (scaffold explicit/defaults/guards, generator params/env
  table/guards + the extra `4`/`1` fixture, launcher `-e`, two drift cases,
  one old-format case, two guard cases).
- Verification limit: this review sandbox denies executing the suite and the
  scripts beyond `--help` (approval callback and the `rm`/`sed` denylist), so
  the "689 assertions, 0 failures / ruff clean / mypy clean" result is
  confirmed only by inspection. Everything I could check statically is
  consistent with it (argparse dest names, ruff's 88-column wrapping of the
  `--max-review-rounds-per-reviewer` call in all three scripts, `set -u`-only
  test file so the old-format backup/restore survives a failed assertion).

## Contract conformance

Every C1/D1/D2/D3 surface exists, with the contracted spelling, default and
ordering:

| Surface | Where | Test |
| --- | --- | --- |
| Flags, defaults 2/3, `positive_int` | `scaffold_pdd.py:73-77`, `gen_container_config.py:126-130`, `launch_container.py:89-93` | three guard groups |
| `summary.md` lines after `max_final_review_rounds` | `scaffold_pdd.py:107-108` | `:594-595` + `:618-621`, `:647-650` |
| `params.json` keys (ints) | `gen_container_config.py:415-416` | `:810-813`, `:1044-1047` |
| Drift guard `given` fields after `max_final_review_rounds` | `launch_container.py:290-291` | `:1481-1518` |
| Env vars appended after `PDD_MAX_FINAL_REVIEW_ROUNDS` | `run_config.py:62-63, 75-76` (signature order identical to D3) | `:1331-1334` |
| Generator env table rows | `gen_container_config.py:315-321` | `:1014-1015`, `:1048-1051` |
| `values` placeholders | `gen_container_config.py:373-374` | unused until Step 2 by design; renderer still fails loudly on unknown placeholders |

Specific checks the task asked for:

- **Drift guard, changed flag:** `--max-coding-rounds-per-coder 5` and
  `--max-review-rounds-per-reviewer 1` against the run dir's defaults exit 2
  through `check_generated_parameters`, whose message interpolates the field
  name (`(max_coding_rounds_per_coder: 2 != 5)`), and the stub log has no
  `run ` line. Both cases genuinely fail without the change (the guard would
  find nothing to compare and the launch would exit 0), so they are real.
- **Drift guard, old format:** the hand-written `params.json` reproduces the
  branch, the three budgets and the read-only path exactly, so the first
  mismatch is the missing `max_coding_rounds_per_coder`
  (`None != 2`); the assertion names that field and
  `gen_container_config.py`, and the file is restored byte-for-byte
  afterwards so the following docker-run-failure case still exercises a valid
  run dir. Without the change this case would exit 0, so it is a real proof.
- **`positive_int` consistency:** identical copy in all three scripts,
  `int()` + `< 1` → `ArgumentTypeError` → argparse exit 2; `0` and a
  non-integer are covered per script, and the "no side effect" claims are
  the right ones (`$SC_CHECKOUT8/.agents` absent, `${GC_INT}.run` absent).
  Nothing can let zero or a non-integer through: `parse_known_args` plus the
  extras check also prevents a mistyped flag from being ignored.
- **No unrelated behaviour:** byte-identical rendering is preserved (the two
  `values` entries are unused, golden fixtures untouched), the e2e suite
  generates and launches with matching defaults (2/3 on both sides, so no new
  drift), and the pre-change compatibility consequence is the one the design
  accepted (`params.json` without the keys is refused until regenerated).
- **Implementation notes vs commit:** accurate on every checkable point —
  placement of the new keys/rows/lines, the `given`-dict order that makes an
  old-format file name `max_coding_rounds_per_coder` first, the extra
  `4`/`1` generator fixture and that it sits in the env-var-table group, the
  assertion count, and the ruff wrapping. One sentence overstates coverage:
  "the scaffold explicit case and the launcher drift cases already cover
  non-default values on their surfaces" — the drift cases only prove that
  non-default values are *rejected*, never that a non-default value reaches
  `docker run -e`. See finding 1.

## Findings

### 1. Value collisions let a transposed parameter pass the whole suite

**What this is.** In the two fixtures that prove the flag → value mapping on
the scaffold and launcher surfaces, the new parameters are given values that
are already used by another budget in the same fixture:
`--max-coding-rounds-per-coder 4` repeats `--max-design-review-rounds 4` and
`--max-review-rounds-per-reviewer 2` repeats `--max-final-review-rounds 2`
(`test-autonomous-pdd.sh:589-595`), and the launcher fixture keeps the new
defaults 2/3 next to `max_final_review_rounds 2` and
`max_impl_step_review_rounds 3` (`:1271-1283`), asserting
`-e PDD_MAX_CODING_ROUNDS_PER_CODER=2` / `-e PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER=3`
(`:1331-1334`).

**The problem.** `launch_container.py:442-450` is the one place where the new
values travel as bare positional arguments to a function that now takes six
ints, and `scaffold_pdd.py:104-108` is a 16-tuple list where the two new
entries were copied in by hand — precisely the two shapes where a duplicate
argument slips in. Because the values collide, that slip is invisible: the
emitted number is the same, so the assertion "passes for the right reason"
only by accident. This is the exact gap the design's "the parameters reach
every surface" claim depends on, and the notes' claim quoted above suggests
it is already covered when it is not.

**The fix.** Break the collisions with one value pair that appears nowhere
else in each fixture: add `--max-coding-rounds-per-coder 6
--max-review-rounds-per-reviewer 7` to the launcher group's run-dir
generation (`:1271-1277`) and to `LAUNCH_ARGS` (`:1280-1283`), and change the
two `-e` assertions at `:1331-1334` to `=6` / `=7`; do the same in the
scaffold explicit fixture (`:594-595`) and its two assertions (`:618-621`).
The design's "whatever values the fixture passes" parenthetical allows this.
Leave the `$GC_RUN` golden fixture on the documented defaults 2/3 so Step 2's
regeneration plan is unaffected, and keep the drift cases on 5 / 1 (both
still differ from 6 / 7) and the old-format heredoc without the two keys (it
still names `max_coding_rounds_per_coder` first).

**If it is skipped.** Any future edit that reorders or duplicates the
positional `run_env` arguments, or the `render_summary` tuples, ships green
through `make test`. The live e2e suite cannot close the gap either: Step 4's
design launches with both new limits at `1` while every budget is also `1`,
so a transposition there is indistinguishable too. The failure mode is
silent — the run simply respawns the Coder or a Reviewer at the wrong cadence
for the whole session.

**Concrete failing case.** In `launch_container.py:447` replace
`args.max_coding_rounds_per_coder` with `args.max_final_review_rounds`
(a plausible copy-paste slip): the container still receives
`PDD_MAX_CODING_ROUNDS_PER_CODER=2`, `assert_file_grep '-e
PDD_MAX_CODING_ROUNDS_PER_CODER=2'` still matches, and all 689 assertions
pass — yet a real run launched with `--max-coding-rounds-per-coder 6
--max-final-review-rounds 2` would tell the Manager to respawn the Coder
every 2 coding rounds. Same shape in `scaffold_pdd.py:107`: using
`args.max_design_review_rounds` there still renders
`- max_coding_rounds_per_coder: 4` and passes.

### 2. Optional — two new log assertions cannot fail

**What this is.** The two new launcher guard cases truncate `$LAUNCH_LOG` and
then assert `assert_file_not_grep '^run ' "$LAUNCH_LOG"`
(`test-autonomous-pdd.sh:1684-1690` and `:1692-1702`).

**The problem.** Those runs deliberately use the ambient environment: no
`${LAUNCH_ENV[@]}`, so `$LAUNCH_BIN` is not on `PATH` and `DOCKER_STUB_LOG`
is unset. The stub can therefore never write to the log, and the launcher
fails at argparse before any `docker` call anyway, so the file stays empty
(and `assert_file_not_grep` also passes on a missing file). The assertion is
a restatement of `assert_rc 2`, not evidence that no container starts.

**The fix.** Drop the two log assertions, or run the cases through
`"${LAUNCH_ENV[@]}" MISTRAL_API_KEY=fixture-key` so the stub is reachable and
a `run ` line would actually appear.

**If it is skipped.** Nothing breaks; the suite just reads as if it proved
"no container is started" when it proves nothing, which is the kind of
assertion that later hides a real regression.

**Concrete failing case.** Delete `type=positive_int` from the two new flags
in `launch_container.py:89-93` and re-run the suite: `0` is now accepted,
the launcher exits 3 (`docker is required` in the suite's environment) with
an empty log, and `assert_file_not_grep '^run '` still PASSes while
`assert_rc 2` fails — the log assertion contributed no signal.

## Observations (not findings)

- This run's own `summary.md` cannot gain the two new lines (rule 16 forbids
  re-scaffolding, and the block is written once by `scaffold_pdd.py`). Step 3
  must keep reading the respawn limits from the rendered prompt — which the
  design already makes authoritative — and must not assume the
  `## Project parameters` block of a pre-change run carries them.
- The step's declared test command (`make lint typecheck && tests/run.sh`)
  cannot be green in the author's environment: `make` is absent, so
  `tests/test-install.sh` fails 42/54 with rc=127. That suite contains no
  `max_*` / `PDD_*` references, so the change cannot have caused it, and the
  gap is recorded in both the plan notes and `summary.md`; no action for this
  step beyond keeping the record.
- The `reuse lint` gap for this run's planning directory is pre-existing and
  already has a Manager decision (Step 5 scope); this step added no files
  outside `skills/` and `tests/`, so it is correctly out of scope here.
- `harness/vibe/config.toml.tpl`'s comment "the three review budgets travel as
  `PDD_MAX_*_ROUNDS` env vars" stays accurate (the two new vars are respawn
  limits, not review budgets) and the file is deliberately unchanged.

Verdict: fix 1
