# Step 1 review — round 3 (advanced)

Reviewed change: implementation step 1 plus its round-1 fix — commits
`1e8d8cb` ("PDD implementation step 1") and `361880c` ("PDD code review step
1 round 1"); HEAD `951a017` adds only the round-2 review file. Files the
change touches: `skills/autonomous-pdd/scripts/run_config.py`,
`scaffold_pdd.py`, `gen_container_config.py`, `launch_container.py`,
`tests/skills/autonomous-pdd/test-autonomous-pdd.sh` (net +132 lines, 0
deletions vs `f380100`), plus the plan/summary records the Working
agreements require. Golden fixtures and every other script are untouched
(`git diff` empty). Contract: `implementation/plan.md` → Step 1 and Working
agreements; design C1, C2, C4, D1, D2, D3, the Error Handling row for a
pre-change run directory, and the Testing Strategy rows Step 1 must satisfy.

Files read beyond the diff: all four scripts end to end (including
`check_generated_parameters`, the `docker run` assembly, and the `values` /
`params` dicts), `create_project.py` and `run_manager.py` in full (the
no-new-flags compatibility claim), the suite helpers (`tests/lib.sh`,
`tests/skills/autonomous-pdd/lib.sh`, the docker stub), the whole scaffold /
generator / launcher groups with their fixtures, the golden-fixture group,
`test-e2e-autonomous-pdd.sh`'s scaffold/generate/launch invocations,
`AGENTS.md` rules 14-19, `SKILL.md`'s resume and error sections, and the
e2e/gen/golden invocation paths the notes make claims about.

## What this change does

The two new run parameters (`max_coding_rounds_per_coder` default 2,
`max_review_rounds_per_reviewer` default 3) are threaded through the four
host scripts exactly the way the three existing review budgets travel: CLI
flags with `positive_int` validation, `summary.md` parameter lines,
`params.json` keys, generator env-table rows, drift-guard fields, and two new
`PDD_MAX_*` env vars — with 41 new hermetic assertions pinning each surface.

## Verification limit

This sandbox denies executing the scripts and the suite, so "687 tests, 0
failures / ruff clean / mypy clean" is confirmed only by record plus static
re-derivation: I counted the new assert call sites mechanically (exactly 41
added, 0 removed; none sits in a loop), reproduced 646 + 41 = 687, and
checked every claim below against the committed code rather than either
rebuttal's description. What I could not do: run the suite, run ruff/mypy,
or run a live container (Step 4's e2e anyway).

## Round status

### Round 1, finding 1 (value collisions) — resolved, re-derived

I re-derived the three recorded mutations against the committed code and
added four of my own; every one fails a named assertion:

| Mutation | Failing assertion(s) |
| --- | --- |
| `launch_container.py:447` coding slot ← `args.max_final_review_rounds` | `passes the coding-round limit` only (the drift guard reads `args` directly, so it still passes; reviewer slot unaffected) |
| the two new `run_env` positionals swapped | both `-e` assertions |
| `scaffold_pdd.py:107` ← `args.max_design_review_rounds` | `records max_coding_rounds_per_coder` + `defaults … to 2` |
| gen `params` dict coding ← `args.max_review_rounds_per_reviewer` | both generator fixtures (`"max_coding_rounds_per_coder": 2` / `: 4`) |
| gen `env_var_table` coding value ← `args.max_final_review_rounds` | explicit fixture (`.*4`); the defaults fixture passes (2 == 2) but is not the only net |
| launch `given` dict coding ← `args.max_review_rounds_per_reviewer` | the happy-path launch (`rc 2` drift instead of `rc 0`) |
| scaffold summary entries swapped | both explicit and defaults whole-line assertions |
| `type=positive_int` dropped from one new gen flag | the gen guard cases (`rc` + `assert_missing "${GC_INT}.run"`) |

The explicit fixtures (scaffold `6`/`7` beside budgets `4`/`3`/`2`; generator
`4`/`1` beside defaults `5`/`5`/`3`; launcher `6`/`7` beside `4`/`3`/`2`) keep
all five values distinct on each surface, so any substitution or transposition
changes an emitted number that a name-carrying assertion checks. The defaults
cases cannot cross-match either: every pattern includes the field or var
name, the summary patterns are whole-line anchored, and the env-table prose
("Coding rounds before the Coder instance is respawned") contains no digits.

### Round 1, finding 2 (unfailable log assertions) — correctly dropped

The two launcher guard cases invoke `"$LAUNCH"` without `LAUNCH_ENV`, so the
stub is unreachable; worse for the alternative, with the validator removed a
`0`/`x` value falls through to `check_generated_parameters` and is refused as
drift before `docker run` — so `^run ` could not have failed either way. The
remaining signals (`assert_rc 2` + `positive integer` stderr + the
side-effect assertions) do fail for the right reason, and the shape matches
the neighbouring `--max-final-review-rounds 0` guard. Nothing to add.

### Round 2's declined items — justifications still hold

- **No ordering assertions.** Every consumer reads by name or per `-e` flag;
  the suite never asserted order for the pre-existing budgets. One useful
  accident I verified: the old-format case does pin the drift guard's field
  order — `given` lists the three budgets (which match) before the two new
  fields, so a reviewer-before-coding swap there would make the error name
  `max_review_rounds_per_reviewer` and fail
  `assert_err_grep 'max_coding_rounds_per_coder'`. Not repeated.
- **Defaults cases keep budget-colliding values.** Required by the design's
  hermetic list (`"…": 2`, `.*2`) and by Step 2's golden-regen plan; the
  explicit fixtures carry the transposition net. Not repeated.

## The advanced checks

### 1. A surface that exists but is not load-bearing

Two candidates, both in the design's accepted state:

- The two `values[...]` entries in `gen_container_config.py:373-374` are
  rendered by no template until Step 2, so nothing in this step can exercise
  them. That is the design's explicit sequencing (C1's table; the plan's
  "Integration" line; the notes' implications section), and the net is real:
  the moment Step 2's templates use the placeholders, the rendered-content
  assertions and the regenerated byte-for-byte golden comparison pin them. A
  mutation inside the `values` pair today is invisible to `make test` — for
  exactly one step, by design, with a loud net at the end of it.
- The two `PDD_MAX_*` env vars are read by no in-container code
  (`run_manager.py` reads only `PDD_CHECKOUT` and `PDD_RO_PATHS`; the Manager
  gets its budgets from the rendered prompt and `summary.md`). That is
  D3/C2's contract: the pre-existing three `PDD_MAX_*` vars have the same
  informational role, the generator's env table documents them, and the e2e
  env dump (Step 4) asserts them. No consumer was promised inside the
  container, so none is missing.

### 2. Ordering, signature drift, silent defaulting

- `run_env`'s signature is exactly D3 — `branch, max_design…, max_impl…,
  max_final…, max_coding_rounds_per_coder, max_review_rounds_per_reviewer,
  mounts` — and its single caller (`launch_container.py:442`, the only one in
  the repo) passes the six args in that order with the correct dest names.
- The drift guard's field names match `gen_container_config.py`'s `params`
  keys byte-for-byte; the guard iterates `given.items()`, so an old-format
  file names `max_coding_rounds_per_coder` first (pinned by the old-format
  case above).
- `positive_int` is byte-identical in all three scripts; `parse_known_args`
  plus the extras check turns a mistyped flag into exit 2 rather than a
  silent default.
- No silent-defaulting path exists for the two fields: every value that
  reaches `docker run -e` passed the launcher's `positive_int` and (for a
  generated run dir) the drift guard against a `params.json` written from
  gen's own validated args. The one place two invocations can disagree —
  scaffold flags vs generator flags, i.e. `summary.md` vs `params.json` — has
  no cross-check, exactly as for the three pre-existing budgets; the SOP
  passes the same flags to both, and the design threads the new parameters
  "exactly like the existing" ones. Not a new gap.

### 3. Compatibility

- **Pre-change run directory.** A `params.json` missing both keys exits 2
  with `(max_coding_rounds_per_coder: None != 6)` plus "re-run
  gen_container_config.py with the current parameters", before any
  `docker run` — exactly the Error Handling row's behavior, remedy, and
  "no container is started" claim, and the remedy is already documented in
  SKILL.md's "Resume is launcher-only" section ("If the launcher reports a
  missing or drifted run directory (`params.json`, `env.txt`), re-run
  `gen_container_config.py` first"), so the operator story is consistent even
  before Step 5's docs pass. Regenerating the run dir overwrites only
  `vibe/{config.toml,agents/*,manager-prompt.md}`, `params.json`, and
  `env.txt`; the Vibe session state under the mounted `vibe/` subtree is not
  deleted, so the resume path preserves session artifacts.
- **`create_project.py`** takes no budget flags at all and shells out to
  nothing that does; **`run_manager.py`** takes no arguments and reads only
  `PDD_CHECKOUT`/`PDD_RO_PATHS`. Both are byte-identical to the pre-step
  revision; neither can notice the new parameters.
- **Old CLI invocations.** Omitting the two flags works everywhere with
  defaults 2/3: the scaffold defaults case, the generator's `$GC_RUN` fixture,
  and the launcher's `LAUNCH_PLUS`/`LAUNCH_SHORT`/`LAUNCH_BARE` fixtures all
  omit them on both sides — which also means a launcher default that
  disagreed with the generator's would trip the drift guard there. The e2e
  suite's scaffold/generate/launch invocations all omit the new flags on both
  sides (defaults 2/3 match; no new drift), so Step 4's `1`/`1` assertions
  remain the open work they are planned to be.
- `params.json` has exactly two consumers in the repo (gen writes it, the
  launcher reads it); nothing else parses it, so the two new keys cannot
  break a hidden reader. AGENTS.md rules 14-19 enumerate no env vars and no
  params keys, so no pinned contract went stale.

### 4. Test quality beyond the happy path

The mutation matrix above is the evidence: every load-bearing line added by
this step — flags, summary lines, `params` keys, env-table rows, `given`
fields, `run_env` args and names, and the validators — has at least one
assertion that fails when it is mutated, on at least one fixture whose five
values are distinct. The only unpinned mutation today is the `values`-pair
(covered in check 1). The drift cases append their flag after `LAUNCH_ARGS`,
so argparse's last-wins gives `5`/`1` against a `6`/`7` run dir — real drift,
naming its own field each. The old-format heredoc reproduces every other
field (including the read-only list) so the first mismatch is the missing
coding key, and the fixture is restored afterwards; the suite counts
failures without aborting, so an intermediate failure cannot leave the
restore skipped for the remaining cases.

### 5. Implementation notes and plan checklist

- Checklist: Step 1 ticked, Steps 2-6 open. Notes: "Done exactly as planned;
  scripts follow design C7" — verified (`create_project.py`, `run_manager.py`
  untouched).
- The 41-assertion count, the 646 → 687 arithmetic, the placement claims
  (flags after `--max-final-review-rounds`; summary lines and `given` fields
  after `max_final_review_rounds`; env vars after
  `PDD_MAX_FINAL_REVIEW_ROUNDS`), the "old-format file names
  `max_coding_rounds_per_coder` first" consequence, the explicit `4`/`1`
  generator fixture living in the env-var-table group, the drift cases on
  `5`/`1`, the golden fixture staying on defaults 2/3, and the ruff wrapping
  in all three scripts — each checked against the committed code and correct.
- The notes do not mislead Step 2: the golden fixture's invocation genuinely
  passes no new flags (so the golden regen must use the rendered defaults
  2/3, or the byte-compare fails loudly), and the two options the notes give
  for Step 2 are both accurate. One caution to carry forward, recorded below
  as an observation.

## Observations (not findings)

- **For Step 2's Coder:** the `values`-pair is untestable until the templates
  render it, and the plan's Step 2 requirement ("each rendered file contains
  both rendered numbers") is pairing-blind if read as "contains a 2 and a 3".
  Step 2's assertions should pin the number-to-role pairing — e.g. grep the
  rendered sentence ("respawn the Coder after 2 coding rounds") rather than
  bare numbers — so a crossed `values` entry cannot pass rendered-content
  checks on the strength of the prose alone. The golden byte-compare pins it
  regardless once regenerated.
- SKILL.md, README.md, and the knowledge base do not name the two new
  parameters yet. That is Step 5's planned scope, not a Step 1 gap; until
  then a user following the docs gets defaults 2/3, which work.

## Not checked

Runtime results (687/0, ruff, mypy) — the sandbox denies executing the suite
and the scripts; all counts and shapes were re-derived statically, and rounds
1 and 2 reached the same numbers independently. The live e2e suite needs
Docker and is Step 4's scope.

## Findings

None. The plumbing is complete per C1/C2/C4/D1/D2/D3 with the contracted
names, defaults, and order; the pre-change compatibility behavior matches the
Error Handling row end to end and is tested; every load-bearing new line has
a fail-able test; both prior rounds' findings are resolved for the reasons
their rebuttals give; and the records are accurate for the steps that follow.

Looks good. Ship.
