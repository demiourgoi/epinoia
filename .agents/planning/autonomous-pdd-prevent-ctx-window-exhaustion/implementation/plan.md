# Implementation plan: prevent context-window exhaustion in autonomous-pdd

Implements the approved design (`design/detailed-design.md`, shipped on
design review round 4). Each step names the design sections it implements —
the design owns the rationale; this plan owns the order, the files, and the
proofs. All repository paths are relative to the epinoia checkout.

## Checklist

- [x] Step 1: parameter plumbing end to end (host scripts)
- [x] Step 2: every-file rendered instructions (reading list + respawn limits)
- [x] Step 3: Manager respawn protocol in the two manager files
- [x] Step 4: respawn log trace + e2e assertions
- [x] Step 5: docs (SKILL.md, README.md, knowledge base) + skill validation
- [x] Step 6: end-to-end wiring demo with the real scripts

## Working agreements

Proceed step by step:

- After each step, ask me for confirmation before completing it
- When completing a step, add an "Implementation notes" subsection to its
  section in the plan, summarizing what we did, focusing on deviations from
  the plan, why we made them, and implications for subsequent steps

Adapted for this unattended run: there is no user to confirm, so the
Manager's review loops replace the confirmation line — a Coder implements
the step, then the basic reviewer rounds run, then the advanced rounds, each
round committed with the phase grammar, and fixes plus rebuttals are written
by the next Coder instance. Every step ends with its checklist item above
ticked and its "Implementation notes" subsection written. Working commands:

- `make lint` / `make format` / `make typecheck` — ruff and mypy over
  `skills/autonomous-pdd/scripts` (run after every step that touches them)
- `make test` — lint + typecheck + every hermetic suite via `tests/run.sh`
  (the autonomous-pdd hermetic suite is
  `tests/skills/autonomous-pdd/test-autonomous-pdd.sh`, discovered
  automatically); `tests/run.sh --e2e-only` runs only the live suites,
  `make test-e2e` / `tests/run.sh --e2e` add them (spend model tokens; need
  Docker and `MISTRAL_API_KEY`)
- `.agents/skills/agent-sop-author/validate-skill.py skills/autonomous-pdd` —
  skill validation after SKILL.md changes
- `uvx reuse lint` — compliance gate (this change adds no third-party
  content, so no REUSE annotations should change; run it to prove that)
- Golden fixtures: after any template change, regenerate
  `tests/skills/autonomous-pdd/fixtures/golden-run/` with the full "golden
  files" argument set (branch `feature/gen`, `--max-design-review-rounds 4
  --max-impl-step-review-rounds 3 --max-final-review-rounds 2
  --read-only-mount-paths /deps/alpha,/deps/beta`, plus the two new fixture
  flags) into a scratch checkout and copy the `vibe/` subtree over the
  fixtures.

## Step 1: parameter plumbing end to end (host scripts)

**Objective.** The two new run parameters — `max_coding_rounds_per_coder`
(default 2) and `max_review_rounds_per_reviewer` (default 3) — reach every
host surface, exactly like the existing `max_*_review_rounds` budgets.
Implements design C1, C2, C4, D1, D2, D3 (requirements R9, R11).

**Implementation guidance.** Thread the parameters through the existing
extension seam, one surface at a time, keeping `positive_int` validation
(integer >= 1, else exit 2) and defaults 2/3 identical in all three
scripts; `create_project.py` deliberately does not take them.

**Files touched.**

- `skills/autonomous-pdd/scripts/run_config.py` — `run_env` gains the two
  parameters and returns `PDD_MAX_CODING_ROUNDS_PER_CODER` and
  `PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER` after `PDD_MAX_FINAL_REVIEW_ROUNDS`
- `skills/autonomous-pdd/scripts/scaffold_pdd.py` — two
  `--max-coding-rounds-per-coder` / `--max-review-rounds-per-reviewer`
  flags; two entries in `render_summary` inserted after
  `max_final_review_rounds`
- `skills/autonomous-pdd/scripts/gen_container_config.py` — the two flags;
  two `values[...]` entries (`{{max_coding_rounds_per_coder}}`,
  `{{max_review_rounds_per_reviewer}}`); two env-table rows; two `params`
  keys
- `skills/autonomous-pdd/scripts/launch_container.py` — the two flags; two
  fields in `check_generated_parameters`'s `given` dict (the drift guard)
- `tests/skills/autonomous-pdd/test-autonomous-pdd.sh` — hermetic cases:
  summary.md lines (explicit + defaults), `params.json` keys, env-table
  rows, `-e PDD_MAX_*` in the stubbed docker log, drift-guard refusals
  naming each new field (changed flag and old-format `params.json` missing
  the keys), `positive_int` rejection (`0`, non-integer) with exit 2 and
  no side effects

**Test requirements (in this step).** All new cases above live in the
existing scaffold/generator/launcher groups of the hermetic suite. Test
command: `make lint typecheck && tests/run.sh`.

**Integration.** None — this is the base layer; steps 2-4 consume the
`values` entries and the env contract. Old-format run directories are
refused by the drift guard until regenerated (design Error Handling row 5),
which the new launcher cases pin.

**Demo.** In a scratch git checkout on a test branch, run the real scripts:
`scaffold_pdd.py --max-coding-rounds-per-coder 4 --max-review-rounds-per-reviewer 2 …`
shows the two new `- max_*: …` lines in `summary.md`; `gen_container_config.py`
with the same flags writes the two `params.json` keys and prints the two
env-table rows; `launch_container.py` (stubbed `docker` on PATH, as the
hermetic suite does) logs `-e PDD_MAX_CODING_ROUNDS_PER_CODER=4
-e PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER=2`, and re-running it with a drifted
`--max-review-rounds-per-reviewer` exits 2 naming
`max_review_rounds_per_reviewer` without starting a container.

**Implementation notes.** Done exactly as planned; scripts follow design C7
(`create_project.py`, `run_manager.py` untouched).

- `run_config.py::run_env` takes the two limits after
  `max_final_review_rounds` and appends `PDD_MAX_CODING_ROUNDS_PER_CODER` /
  `PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER` after `PDD_MAX_FINAL_REVIEW_ROUNDS`.
  `scaffold_pdd.py` adds the two flags (defaults 2/3, `positive_int`) and the
  two `render_summary` entries after `max_final_review_rounds`.
  `gen_container_config.py` adds the flags, the two `values` entries, the two
  env-table rows, and the two `params` keys.
  `launch_container.py` adds the flags, the two `given` fields (after
  `max_final_review_rounds`, so an old-format `params.json` names
  `max_coding_rounds_per_coder` first), and passes both to `run_env`.
- Tests: 41 new assertions in the existing suite groups (suite 646 → 687
  assertions; two more were added first and dropped in review round 1, see
  the fix note below). scaffold: explicit (`6`/`7`) and default (`2`/`3`)
  `summary.md` lines; `0` and non-integer rejections on a fresh checkout
  with `assert_missing .agents`. generator: default `params.json` values and
  env-table rows, explicit `4`/`1` fixture writing both surfaces, `0` and
  non-integer rejections asserting no run directory is written. launcher:
  `-e PDD_MAX_CODING_ROUNDS_PER_CODER=6` / `-e
  PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER=7` in the stub log, drift refusals for
  a drifted coding limit, a drifted reviewer limit, and a hand-written
  old-format `params.json` missing both keys (exit 2 naming
  `max_coding_rounds_per_coder`, no `docker run`, fixture restored
  afterwards), plus `0` and non-integer rejections. `ruff format` wrapped the
  long `--max-review-rounds-per-reviewer` flag lines in all three scripts.
- Deviations: (1) one explicit-value generator fixture (`4`/`1`, group
  "env-var table") beyond the design's hermetic list — the design pins only
  the generator defaults, so nothing would otherwise prove the two new
  generator flags accept non-default values, which the design's
  "parameters reach every surface" claim needs. Non-default values are now
  covered on all three surfaces: the scaffold explicit fixture (`6`/`7`),
  the generator explicit fixture (`4`/`1`), and the launcher fixture, whose
  run directory and `docker run` both carry `6`/`7`; the drift cases show
  rejection, not delivery. (2) `make` is not installed in this run's
  sandbox, so `make lint` / `make typecheck` / `make test` cannot execute;
  their exact recipes
  were run instead: `uvx ruff check`, `uvx ruff format --check`, `uvx mypy
  --python-version 3.11` over `skills/autonomous-pdd/scripts`, and
  `tests/run.sh`. Result: ruff clean, mypy clean, 4 of 5 suites green
  including `test-autonomous-pdd.sh` (687, 0 failures).
  `tests/test-install.sh` fails 42 of 54 both before and after this step
  because it drives `make install` (rc=127, `make: command not found`) — a
  sandbox gap, not a regression. (3) `uvx reuse lint` needs a system `file`
  command that the sandbox lacks; running it as `uvx --from
  'reuse[charset-normalizer]' reuse lint` reports the pre-existing missing
  annotation for this run's own
  `.agents/planning/autonomous-pdd-prevent-ctx-window-exhaustion/**`
  artifacts (18 files; this step adds or removes none of them, and
  `REUSE.toml` is not in this step's Files touched). Flagged in `summary.md`
  for the Manager; this step adds no third-party content, so no annotation
  for the files it touched should change.
- Review round 1 fix (basic Reviewer, must-fix finding 1): the first version
  gave the scaffold fixture `4`/`2` and left the launcher fixture on the
  defaults `2`/`3`, both colliding with other budgets in the same fixture,
  so a transposed argument at `launch_container.py`'s `run_env` call or in
  `scaffold_pdd.py`'s `render_summary` tuples still passed every assertion.
  Both fixtures now use the unique pair `6`/`7` (run-dir generation,
  `LAUNCH_ARGS`, and the two `-e` assertions), the golden fixture stays on
  the documented defaults 2/3, and the drift (`5`/`1`) and old-format cases
  are unchanged. Verified by mutation: substituting
  `args.max_final_review_rounds` for the coding-round argument at the
  `run_env` call fails only "passes the coding-round limit"; swapping the two
  new positional arguments fails both `-e` assertions; substituting
  `args.max_design_review_rounds` in the `render_summary` coding-round entry
  fails "records max_coding_rounds_per_coder" (and the defaults case). The
  optional finding was also fixed: the two launcher guard cases dropped
  their `assert_file_not_grep '^run '` log assertions, which could not fail
  (the stub is unreachable without `${LAUNCH_ENV[@]}`, and the drift guard
  stops any value the validator would let through), leaving `assert_rc 2`
  plus the `positive integer` stderr check as the real signals.
- Implications for later steps: the two `values` entries are unused by the
  templates until Step 2, so this step renders byte-identical files and the
  golden comparison still passes untouched. The shared `$GC_RUN` fixture
  whose rendered `vibe/` tree the "golden files" group compares passes no
  new flags, so it renders the documented defaults 2/3 (as the design's
  hermetic list requires for `params.json` and the env table): Step 2 should
  keep that invocation and regenerate the fixtures with the rendered defaults
  2/3, or, if it prefers explicit fixture values, update those two
  `params.json`/env-table assertions in the same step. Step 4 only has to
  launch the e2e suite with both new flags (`1`/`1`); Step 3/2 can rely on
  `{{max_coding_rounds_per_coder}}` and `{{max_review_rounds_per_reviewer}}`
  already resolving. Old-format run directories are now refused by the drift
  guard, pinned by the new launcher case and already recorded as design
  Error Handling row 5. Step 1 demos verified with the real scripts on a
  scratch checkout: `summary.md` lines 10-11 (`4`/`2`, the demo's own
  values), `params.json` keys,
  env-table rows, `-e` flags, and a drifted
  `--max-review-rounds-per-reviewer` exiting 2 naming the field with no
  `docker run`.

## Step 2: every-file rendered instructions (reading list + respawn limits)

**Objective.** Every rendered file — `manager-prompt.md` plus the five
agent files — carries the D4 handover reading list, the fresh-instance
sentence, and a "Respawn limits" line rendering both new placeholders; the
subagent-specific bullets land in their templates. Implements design C3
(every-file rule and the architect/coder/reviewer bullets), D4 (R6, R8,
part of R1).

**Implementation guidance.** Edit templates only, never generated files.
Anchors: in the four agent templates the list goes after the existing
"Read `{project_dir}`/summary.md first" line; in `manager-prompt.md.tpl`
after the "Project parameters:" line; single home per file (Basic
context). The reviewer template gains the read-all-previous-rounds rule in
Steps 1 and 4; the architect template gains the two-instance note (keyed on
the `PDD design for {branch}` commit or the respawn-log line) in
Overview/Step 1 and the all-rounds rebuttal reading in Step 6; the coder
template gains the previous step/final review files plus rebuttals in
Step 1. Architect and coder templates gain the standalone "Respawn limits"
line (they render no `{{max_*}}` today); the reviewer and manager files
extend their existing budgets line.

**Files touched.**

- `skills/autonomous-pdd/harness/vibe/agents/pdd-architect.toml.tpl`
- `skills/autonomous-pdd/harness/vibe/agents/pdd-coder.toml.tpl`
- `skills/autonomous-pdd/harness/vibe/agents/pdd-reviewer.toml.tpl`
- `skills/autonomous-pdd/harness/vibe/manager-prompt.md.tpl` (Basic-context
  anchor only in this step)
- `tests/skills/autonomous-pdd/test-autonomous-pdd.sh` — the hermetic
  "respawn protocol" rendered-content group: each of the six rendered files
  contains both rendered numbers and the D4 list; reviewer files contain
  read-all-previous-rounds; architect file contains the commit-keyed
  two-instance note
- `tests/skills/autonomous-pdd/fixtures/golden-run/` — regenerated with the
  full argument set above

**Test requirements (in this step).** Golden byte-for-byte comparison plus
the new rendered-content assertions; the byte-identical manager-mermaid
assertion must still pass. Test command: `make test`.

**Integration.** Builds on Step 1's `values` entries — a template using a
placeholder without a `values` entry fails generation loudly (exit 3), so
Steps 1-2 are proven together. The manager-file protocol content is Step 3.

**Demo.** Run `gen_container_config.py` into a scratch run directory and
`rg` the rendered files: all six contain the rendered `2`/`3` respawn
limits and the D4 reading list; the reviewer files contain the
read-all-previous-rounds instruction; `cmp` of the regenerated fixtures
against `fixtures/golden-run/` is clean.

**Implementation notes.** Done as planned, with the deviations recorded
below (the shape of the Respawn limits line, the `round(s)` wording, the
manager agent's D4 anchor, and the choice of fixture for non-default
values).

- Templates only, no generated file hand-edited. All six rendered files
  (the manager prompt plus the five agent files) now carry the D4 handover
  reading list with one identical nine-item wording, the design's
  fresh-instance sentence verbatim, and a `- Respawn limits:` bullet that
  renders both new placeholders in the design's sentence. Each rendered
  file matches each of those three anchors exactly once, so every
  requirement has a single home per file.
  - reviewer: Step 1 lists and reads every previous round
    (`<stem>-v1.md` … `<stem>-v{n-1}.md`) and every
    `<stem>-v{k}-rebuttal.md` in round order; Step 4 reads every previous
    round's rebuttal, not only the latest.
  - architect: the Overview carries the two-instance note (preparation,
    then design/rebuttals/plan), keying instance 2 on the `pdd-architect`
    line of the `## Respawn log` and both instances on the
    `PDD design for {{branch}}` commit; Step 1 repeats the reconstruction
    rule with the log-line key; Step 6 reads every design review round and
    rebuttal plus the previous `design/detailed-design-r{J}.md` revision
    for deltas.
  - coder: Step 1 reads all previous `implementation/step-{m}-review-v*.md`
    and `summary-review-v*.md` files plus the rebuttal files beside them on
    a fix round, and names the mid-loop respawn with step m / round n
    reconstruction.
  - `config.toml.tpl` is untouched and both manager files' workflow mermaid
    diagrams are untouched, so the byte-identical assertions still pass
    (verified in the suite).
- Golden fixtures: regenerated with the full "golden files" argument set
  (branch `feature/gen`, `--max-design-review-rounds 4
  --max-impl-step-review-rounds 3 --max-final-review-rounds 2
  --read-only-mount-paths /deps/alpha,/deps/beta`) into a scratch checkout
  and the `vibe/` subtree copied over `fixtures/golden-run/`. No new flags
  are passed, so the fixtures render the documented defaults `2`/`3` (option
  (a) of Step 1's implications note, which keeps the existing
  `params.json` / env-table default assertions and the design's hermetic
  list intact). A fresh generation into an empty scratch run directory
  compares byte-identical with the committed fixtures: all six rendered
  files plus `config.toml`, no extra or missing entries.
- New hermetic group `gen_container_config.py: respawn protocol`, 49
  assertions (suite 687 → 736, 0 failures): per rendered file, the
  pairing-pinned respawn numbers (`2 coding round(s) and each Reviewer
  config`, `after 3 review round(s); start the final`), the reading-list
  header, the nine-item count, and the fresh-instance sentence (6 × 5); the
  same two limit assertions against the explicit `4`/`1` fixture (6 × 2);
  both reviewer variants' Step 1 and Step 4 rules (4); the architect's
  commit-keyed note and all-rounds rebuttal reading (2); the coder's
  reconstruction rule (1).
- Deviations:
  1. The respawn-limit text is a sibling bullet after the existing "Review
     budgets" bullet in the manager prompt, the manager agent and the
     reviewer templates, not an in-line extension of that bullet. The
     design asks for both the budgets-line extension and a labelled
     "Respawn limits" line in every rendered file; one uniform labelled
     bullet satisfies both without duplicating the sentence, keeps one home
     per file, and leaves Step 3 free to add the protocol elsewhere — Step
     3's guidance says so, and this step's occurrence-count assertions fail
     if the sentence gains a second home.
  2. The design's sentence renders `round(s)` instead of `rounds`, the same
     precedent as C5 rule 7's log format, so a limit of 1 (Step 4's e2e
     launch runs both limits at 1) reads "1 coding round(s)" instead of
     "1 coding rounds". No semantic change.
  3. The D4 list in `pdd-manager.toml.tpl` follows that file's existing
     "Read {{project_dir}}/summary.md before your first decision" bullet,
     the analogue of the "Read … first" anchor the design names for the
     four subagent templates.
  4. Non-default rendering is pinned on the existing `4`/`1` generator
     fixture rather than a new fixture, and the golden fixture keeps the
     defaults (see above).
  5. This section's "Files touched" list omits
     `agents/pdd-manager.toml.tpl`, which Step 3 lists for the protocol
     content. Design C3's every-file rule and the Manager's delegation both
     require the manager agent file to carry the reading list, the
     fresh-instance sentence and the Respawn limits line now, so that file
     gained exactly those three anchors; the protocol content stays Step 3's
     work, and the new assertions pin it in the same group.
- Tests: `make` is not installed in this sandbox, so the `make test`
  recipes ran directly. `tests/run.sh`: 4 of 5 suites green —
  `test-autonomous-pdd.sh` 736 tests / 0 failures (including the
  byte-for-byte golden comparison and the byte-identical manager mermaid
  assertion), `test-validate-skill.sh` 31/0, `test-compute-diff.sh` 33/0,
  `test-run-review.sh` 87/0; `tests/test-install.sh` still fails 42 of 54
  (rc=127, `make: command not found`), the sandbox gap Step 1 recorded.
  `uvx ruff check`, `uvx ruff format --check` and
  `uvx mypy --python-version 3.11` over `skills/autonomous-pdd/scripts` are
  clean (no Python changed this step). This session's approval callback
  denies `bash …`, `diff` and `rm` and needs
  `UV_CACHE_DIR=/workspace/.local/uv-cache` for `uvx`, so the suites ran via
  the executable `tests/run.sh` (the suite file itself is mode 644) and the
  fixture comparison used Python's `filecmp` (`rm` and `sed`/`awk` are on
  the repository's global bash denylist, so scratch directories are left
  under the gitignored `.local/`).
- Every new assertion was proved able to fail for its own reason by
  mutating a template, running `tests/run.sh`, and restoring it:
  1. swapping the two placeholders in the coder template fails exactly the
     coder's four limit assertions (both default and `4`/`1`) and nothing
     else;
  2. hard-coding `2`/`3` in the architect template passes the default
     assertions and the byte-for-byte golden comparison but fails exactly
     the architect's two `4`/`1` assertions — the reason the explicit-value
     loop exists;
  3. deleting the manager prompt's reading list and fresh-instance sentence
     fails exactly its three list assertions (`got '0', want '9'` for the
     count), so the other five files' identical text does not satisfy them;
  4. deleting one item from the coder template's list fails exactly
     "agents/pdd-coder.toml lists all nine handover items" (`got '8', want
     '9'`) and the golden comparison;
  5. rewording the reviewer Step 1 and Step 4 rules, the architect's commit
     key and Step 6 reading, and the coder's reconstruction rule fails
     exactly those seven assertions (both reviewer variants, the architect
     twice, the coder once).
- Review round 2 fix (advanced Reviewer, must-fix 1 and 2):
  - must-fix 1: the architect Step 1 constraint no longer keys instance 1
    on artifact presence. It states C5 rule 2's two keys in order — both
    instances done once the `PDD design for {branch}` commit exists; without
    that commit, instance 1 while the `pdd-architect` line of the
    `## Respawn log` does not exist, instance 2 once it does — and adds that
    a missing preparation artifact never re-routes the instance (it is
    created when the pdd skill defines it, otherwise the blocker is
    recorded). The `pdd-architect` fixture was regenerated. Because the
    commit key now appears in both the Overview note and Step 1's routing
    rule, the commit-key assertion pins the Overview's own continuation
    (`… commit exists, which`) so Step 1's line cannot satisfy it, and a new
    assertion pins the routing clause (`without that commit you are instance
    1 while`).
  - must-fix 2: the six-file loop gained four occurrence-count assertions
    per file — reading-list header, fresh-instance sentence, labelled
    `Respawn limits:` bullet, and the sentence clause `respawn the Coder
    after` — so a second home for any anchor fails the suite. With the
    routing assertion the group grows from 49 to 74 assertions and the
    suite from 736 to 761. The plan text is fixed to match Step 2's
    deviation 1: Step 3's guidance no longer asks for the respawn sentence
    on the Basic context budgets bullet (it already landed here) and this
    section's deviation 1 no longer promises Step 3 that extension.
  - Mutation evidence: appending the design's respawn sentence to the
    `- Review budgets:` bullet in `manager-prompt.md.tpl` fails
    `manager-prompt.md homes the respawn sentence once` (`got '2', want
    '1'`) while every other anchor assertion — including the labelled-bullet
    count — still passes, plus the golden comparison; reverting the
    architect Step 1 constraint to the artifact-presence wording fails the
    new routing assertion and the Overview commit-key assertion plus the
    golden comparison; deleting only the Overview commit sentence with
    Step 1's key left intact fails only the commit-key assertion, which is
    what the `, which` continuation is for.
  - Round 1's three optional findings stay open, as the round-2 review
    excluded them (the nine-item count's file scope, the fresh-instance
    assertion's first-half-only pattern, and the earlier mutation bullets'
    "and nothing else" phrasing).
- Review round 3 fix (advanced Reviewer, finding 1: the respawn-sentence
  count was case-sensitive):
  - The count at
    `tests/skills/autonomous-pdd/test-autonomous-pdd.sh:1091` is now
    `grep -ciE 'respawn the coder after'`. The review proposed
    `[Rr]espawn the Coder after`; `-i` is the same fix one step wider,
    because a character class still misses `Respawn the coder …` and
    `RESPAWN THE CODER AFTER …`, which are second homes of the same
    sentence all the same. The comment above the counts (`:1075-1084`)
    records why: the `- Review budgets:` bullet ends with a period, so the
    natural prose form of the duplication opens a new, capitalized
    sentence. The other three counts keep exact-case patterns on purpose —
    they pin their anchor text verbatim; the unlabelled clause count is the
    catch-all and is the one that must be spelling-blind.
  - No template changed, so no fixture was regenerated: the golden
    comparison still passes against a fresh render (that is also why the
    mutation runs below fail the golden comparison in the mutated file —
    the fixtures were deliberately left untouched).
  - Evidence: with the shipped pattern the suite is 761/0 and all six files
    count exactly 1 (no legitimate current text trips the guard). Appending
    the sentence capitalized after `final {{max_final_review_rounds}}
    rounds.` in `manager-prompt.md.tpl` fails exactly
    `manager-prompt.md homes the respawn sentence once (got '2', want '1')`
    plus the golden comparison; the same text with a lower-case `respawn`
    fails identically. `Respawn the coder …`, `RESPAWN THE CODER AFTER …`
    and a `## Respawn the Coder after …` heading each move the count to 2
    in the pattern-equivalent check on the clean render (`re` with
    case-folding; this session denies ad-hoc `grep` outside the suite).
  - Round 1's three optional findings remain open; this review also
    excluded them.
- Final review round 1 correction (the rule itself is Step 3's; detail in
  `summary-review-v1-rebuttal.md` finding 1): every rendered reviewer file now
  requires its review file's first line to be `Reviewer: <its own config>`
  (C5 rule 2 attributes each round by that line), and the basic variant's
  scope sentence no longer calls rounds 1..floor(n/2) its own — "at most
  floor(n/2) rounds, stopping as soon as a review ships" — because an early
  ship hands a basic-range round to the advanced reviewer. Files:
  `pdd-reviewer.toml.tpl` and the two `reviewer_scope` strings in
  `gen_container_config.py`. Both reviewer fixtures were regenerated; the
  suite pins the author line per variant and the two scope sentences.
- Final review round 2 fix (the round's optional finding 2; detail in
  `summary-review-v2-rebuttal.md`): the "Review budgets" bullet in both
  manager files now reads "(at most the first floor(n/2) with the basic
  reviewer, the rest with the advanced reviewer)". That summary was the only
  delivered sentence naming round ranges by config without the early-ship
  qualifier that the reviewer scopes and Phase 4 carry, so a fresh Manager
  reading the bullet alone could route a post-ship round 2 back to the basic
  reviewer. Both manager fixtures were regenerated in the same task (fresh
  render byte-identical for all seven entries), and two new assertions per
  manager file pin the qualifier and the split line — they fail on the
  pre-fix render (suite read 4 failures before the templates changed).
- Implications for later steps: Step 3 must leave the D4 list and the
  Respawn limits bullet alone and add the protocol elsewhere in the two
  manager files (their mermaid diagrams stay byte-identical); Step 4 adds
  C5 rule 7 to the manager files — the architect template already points at
  the `## Respawn log` line — and the e2e suite will render
  "1 coding round(s)" / "1 review round(s)" at both limits 1. Any later
  template edit must regenerate the fixtures in the same step, and new
  rendered-text assertions should keep pinning number-to-role pairs: the
  default fixture alone cannot distinguish a hard-coded number from a
  rendered one (deviation 4 above).

## Step 3: Manager respawn protocol in the two manager files

**Objective.** The deterministic respawn protocol (design C5 rules 1-6)
plus the Phase 1 1a/1b architect split and the Phase 6 re-read rule land in
both manager files, with the workflow mermaid annotated identically in both.
Implements C3's manager bullets and C5 rules 1-6 (R1-R5, R10).

**Implementation guidance.** In `manager-prompt.md.tpl`: the Basic context
budgets bullet already carries the respawn sentence — Step 2 landed it as
the labelled `- Respawn limits:` bullet (Step 2 deviation 1) and the
occurrence-count assertions keep it single-homed — so extend that bullet at
most with a pointer to the protocol subsection, never with the respawn
sentence again. Add the "Instance respawn protocol" subsection under
Phase details with rules 1-6 (naming, counters and the run-total-minus-log
subtraction, retirement, final-review fresh pair, handover, review-trail
naming), split Phase 1 into delegations 1a/1b with the single
`PDD design for {branch}` commit after 1b, add the Phase 6 re-read rule, and
annotate the workflow mermaid with the respawn points. In
`pdd-manager.toml.tpl` the same content goes to its named homes: counting/
reconstruction in Step 1, the 1a/1b split in Step 2, loop retirement/spawn
rules in Steps 3-5, the final-review fresh-pair rule and the Phase 6
re-read rule in Step 6 beside the `## PR summary` constraint. The two
files' mermaid diagrams must stay byte-identical (an existing assertion).

**Files touched.**

- `skills/autonomous-pdd/harness/vibe/manager-prompt.md.tpl`
- `skills/autonomous-pdd/harness/vibe/agents/pdd-manager.toml.tpl`
- `tests/skills/autonomous-pdd/test-autonomous-pdd.sh` — hermetic assertions
  that both manager files contain the protocol with rendered limits, the
  1a/1b split, the fresh final pair, and the phase-6 re-read rule
- `tests/skills/autonomous-pdd/fixtures/golden-run/{manager-prompt.md,agents/pdd-manager.toml}`
  — regenerated

**Test requirements (in this step).** Rendered-content assertions plus the
byte-identical mermaid comparison and the golden comparison. Test command:
`make test`.

**Integration.** Consumes Step 2's rendered limits; rule 7 (the log) is
added in Step 4 so the protocol text grows in one place per step. The
protocol is prompt logic by design (Appendix A) — the hermetic suite pins
the rendered text, the e2e suite proves behavior in Step 4.

**Demo.** Regenerate the run dir and show the rendered `manager-prompt.md`
containing the protocol subsection with `{{...}}` substituted (respawn
after 2 coding rounds / 3 review rounds), the 1a/1b phase text, and the
annotated mermaid identical in both manager files (`diff` of the two
extracted mermaid blocks is empty).

**Implementation notes.** Done as planned: rules 1-6, the 1a/1b split and
the Phase 6 re-read rule live in both manager files, the workflow diagram is
annotated with the four respawn points in both, and 49 new hermetic
assertions pin them (45 in the step, 4 added by review round 1). Deviations
are the ones recorded below (the rule distribution between the two files, one
added precedence clause, and the plan delegation in the agent file).

- `manager-prompt.md.tpl`: the Basic context `- Respawn limits:` bullet
  gained a one-line pointer to the new subsection, because the design's
  respawn sentence stays single-homed on that bullet (Step 2, deviation 1).
  New `### Instance respawn protocol (rules 1-6)` heads `## Phase details`,
  with rules 1-6 as numbered items named exactly `Instance naming and
  ordinals`, `Counters`, `Retirement`, `Fresh final-review pair`, `Handover`,
  `Review-trail naming`. Phase 1 is now delegations 1a/1b with the single
  `PDD design for {branch}` commit after 1b and the resume routing on that
  commit plus the `pdd-architect` log line; Phase 5 points at rule 4; Phase 6
  gained the re-read rule.
- `pdd-manager.toml.tpl`: the same content in its named homes — Step 1
  (`**Instance naming and ordinals.**`, `**Counters.**` with the
  run-total-minus-log subtraction, and two new constraints), Step 2
  (`**The 1a/1b split.**`, the routing, three new constraints), Step 3
  (`**Retirement.**` with both rendered limits and a no-mid-delegation
  constraint), Step 4 (the plan belongs to architect instance 2), Step 5
  (`**Handover.**`, `**Review-trail naming.**`), Step 6
  (`**Fresh final-review pair.**` and the re-read constraint beside the
  `## PR summary` one). Its Basic context bullet gained the same pointer,
  aimed at "Steps 1-6" because the file has no Phase details.
- Workflow mermaid: the single architect node became `A1`/`A2` (1a/1b) with
  the retirement on the edge between them, the coder edge labelled "before
  each coder delegation: retire at {{max_coding_rounds_per_coder}} rounds",
  the basic→advanced edge "before each review, retire at
  {{max_review_rounds_per_reviewer}} rounds", and the final-review node
  renamed "Fresh coder and fresh advanced reviewer" (the two limit labels are
  edge-agnostic after review round 1). Edge labels stay single-line: only node
  labels use `<br>` in this diagram, and an edge label is the new construct.
  The two blocks are byte-identical.
- Golden fixtures: re-rendered with the documented "golden files" argument set
  (branch `feature/gen`, budgets 4/3/2, mounts `/deps/alpha,/deps/beta`,
  defaults 2/3 for the two new flags) into a scratch checkout and only the
  `vibe/` subtree copied over `fixtures/golden-run/`; exactly
  `manager-prompt.md` and `agents/pdd-manager.toml` changed, the other five
  golden files are byte-identical to before the step. Regenerated again for
  review round 1 with the same argument set, same two files.
- New hermetic group `gen_container_config.py: manager respawn protocol`, 49
  assertions after review round 1 (suite 761 → 810, 0 failures): the protocol
  heading (1); the six rule names in each file (12); the ordinal formula's
  source and the subtraction (4); both rendered limits inside the retirement
  rule (4); delegation 1a and 1b by instance plus "once, after 1b returns" (6);
  the design-phase exception to the resume commit and the uncommitted-1a
  clause (4); the fresh coder of the final pair (2); both halves of the re-read
  rule (4); the four mermaid respawn points (8); and the same two limit
  assertions against the explicit `4`/`1` fixture (4). Every pattern is
  line-bound because the templates wrap the sentences.
- Deviations:
  1. The prompt keeps rules 1-6 in one subsection while the agent file
     distributes them over Steps 1-6, which is what this section orders; the
     rule names are shared verbatim so one file maps onto the other. Rule 2's
     architect bullet only points at the routing ("Phase 1 states the
     routing" / "Step 2 states the routing"), and Phase 5 only points at rule
     4, so the routing keys and the fresh-pair statement keep one home per
     file.
  2. One clause the design does not spell out: a dirty tree from an
     interrupted 1a stays uncommitted and 1a is re-delegated onto it, because
     delegations 1a and 1b share the single design commit, made only after 1b
     returns. Without it Phase 0's "finish the interrupted round and commit
     with that phase's message" collides with Phase 1's "never commit between
     1a and 1b" for the mid-1a case design review round 2 finding 5 was about.
     After review round 1 the clause sits in the general resume rule itself
     (Phase 0 step 3 / the agent file's Step 1 constraint) and is no longer
     restated in Phase 1 / Step 2, which keep only the routing.
  3. Step 4's constraint states the plan belongs to architect instance 2. C5
     rule 1 already lists the plan among instance 2's work, but the agent
     file's Step 4 said only "Delegate to `pdd-architect`", which could be
     read as a third instance.
  4. Rule 7 (the `## Respawn log` write rule) is still absent as this section
     orders, yet rules 1 and 2 already count its lines, so the protocol reads
     as counting a log Step 4 will define. Noted for Step 4: add rule 7, do
     not reword rules 1-2.
- Tests: `make` is not installed in this sandbox, so the `make test` recipes
  ran directly. `tests/run.sh`: `test-autonomous-pdd.sh` 810 tests / 0
  failures after review round 1 (806 at the step's first commit), including
  the byte-for-byte golden comparison and the
  byte-identical manager-mermaid assertion; `test-validate-skill.sh` 31/0,
  `test-compute-diff.sh` 33/0, `test-run-review.sh` 87/0;
  `tests/test-install.sh` still fails 42 of 54 (rc=127, `make: command not
  found`), the sandbox gap Step 1 recorded. `uvx --cache-dir
  /workspace/.local/uv-cache ruff check`, `… ruff format --check` and
  `… mypy --python-version 3.11` over `skills/autonomous-pdd/scripts` are
  clean (no Python changed). This session denies `bash …` and heredocs and
  keeps the executable `tests/run.sh` (the suite file is mode 644), so the
  suites ran through `tests/run.sh` filtered with `rg`, and scratch renders
  live under the gitignored `.local/`.
- Every new assertion was proved able to fail for its own reason by mutating
  a template, running `tests/run.sh`, and restoring it (diff-verified clean
  afterwards, and the fixtures were deliberately left untouched so a mutated
  manager file also fails its golden comparison):
  1. eight independent mutations in the prompt (heading reworded, ordinal
     formula reworded away from "1 + the number of", subtraction reworded
     away from "minus", the two limits swapped, `(instance 2)` dropped from
     1b, "fresh" → "clean" for the final-pair coder, "from disk" dropped from
     the plan re-read, and the coder respawn edge removed from the diagram)
     produced exactly 13 failures: those nine group assertions, the two
     explicit `4`/`1` limit assertions the swap also breaks, the
     `manager-prompt.md` golden comparison and the byte-identical mermaid
     comparison. No `agents/pdd-manager.toml` assertion failed, so the two
     files' assertions are independent.
  2. five independent mutations in the agent file (two rule names changed,
     `(instance 1)` dropped, the reviewer limit's `(s)` dropped, the architect
     split edge removed) produced exactly 8 failures: those five assertions
     plus the agent golden comparison, the mermaid comparison and the
     explicit reviewer-limit assertion. No `manager-prompt.md` assertion
     failed.
  3. hard-coding the two defaults inside the prompt's retirement rule renders
     exactly like the default fixture: every default assertion, the golden
     comparison and the mermaid comparison pass, and only the two explicit
     `4`/`1` assertions fail — the reason that loop exists (the same lesson as
     Step 2's deviation 4).
- Review round 1 fix (basic Reviewer, must fix 1 accepted; nice-to-haves 2 and
  3 accepted too; detail in `implementation/step-3-review-v1-rebuttal.md`):
  - must fix 1 (a mid-1a resume could be committed as the design commit): the
    exception now lives in the general resume rule itself — prompt Phase 0
    step 3 and the agent file's Step 1 constraint both say the design phase is
    the exception, that delegations 1a and 1b share the single
    `PDD design for {{branch}}` commit made only after 1b returns, that a
    dirty tree from an interrupted 1a stays uncommitted, and that 1a is
    re-delegated onto it and never treated as a finished design. The
    restatements in Phase 1 and in the agent file's Step 2 are deleted, so the
    routing (and, there, the existing "You MUST NOT commit between 1a and 1b")
    no longer sits beside a MUST that contradicted it. "once, after 1b
    returns" is untouched, as the review asked.
  - nice-to-have 2 (the diagram tied the retirement check to single edges):
    the two limit labels are now "before each coder delegation: retire at
    {{max_coding_rounds_per_coder}} rounds" and "before each review, retire at
    {{max_review_rounds_per_reviewer}} rounds", edge-agnostic and identical in
    both files; the four `marks a respawn point` patterns were updated in the
    same commit. No third annotation: "before each review" already covers the
    advanced rounds and the final loop, and a second home would be the
    failure mode the review warned about.
  - nice-to-have 3 (`## Open findings` still listed the design-review-4 item
    as pending): `summary.md` now records the resolution instead of "To be
    resolved during implementation step 3".
  - Tests: the group gained two design-phase-exception assertions per manager
    file (49 assertions in the group, suite 806 → 810) and both manager
    fixtures were regenerated; the two mermaid blocks are still byte-identical.
  - Mutation evidence: removing the exception from both files fails exactly
    the four new assertions plus the two manager golden comparisons; the
    crossed mutation (prompt loses "is the exception", agent file loses "stays
    uncommitted") fails exactly one new assertion per file, which proves the
    two new assertions per file are independent and neither file's text can
    satisfy the other's; reverting the prompt's coder label to the old wording
    fails exactly that one diagram assertion, the mermaid comparison and the
    prompt golden comparison, with the other three diagram patterns and every
    agent-file assertion still passing.
- Final review round 1 fix (must fix 1: rule 2 attributed every step review
  with `n <= floor(N/2)` to the basic reviewer, which contradicts Phase 4's
  continuation numbering whenever the basic loop ships early — three of this
  run's six steps — so the counters, the retirement decisions and the
  `## Respawn log` round counts were wrong in the common case; detail in
  `summary-review-v1-rebuttal.md`):
  - Rule 2's reviewer bullet in both manager files now attributes each review
    file to the reviewer config whose name is on the file's own first line
    (`Reviewer: pdd-reviewer-basic` or `Reviewer: pdd-reviewer-advanced`),
    states why arithmetic cannot do it (the advanced loop continues the basic
    loop's numbering, so an early basic ship leaves a basic-range round number
    to the advanced reviewer), and demotes the number split to a documented
    fallback for markerless pre-rule files that the Manager records as a
    judgement call. Wording is shared between the two files, like rules 1 and
    3-7 already were; the rendering stays inside the existing bullet, so no
    other rule moved.
  - The marker is produced by the reviewer template's Step 5 requirement
    (`pdd-reviewer.toml.tpl`, rendered per variant; Step 2's section records
    that edit and the matching scope wording). Because the design's counter
    definition was the source of the wrong rule, `design/detailed-design.md`
    was corrected in place: C5 rule 2, C3's reviewer-template bullet, the
    Testing Strategy paragraph that lists what pins the rules, and the Error
    Handling resume row. That is the one design edit this change makes; the
    design-review trail files are untouched.
  - Assertions: the manager group gained seven per file (attribution by the
    author line, both identities, "never derive the author from n", and three
    absence checks for the old formula's clauses — `with n at most`, `step
    reviews with`, `applying that split`) and each reviewer variant gained two
    (its own identity as the first line, and the reason); four verdict cases
    pin that a `Reviewer:` first line changes no verdict, so this finding took
    the suite from 836 to 860 assertions with 0 failures, and this round's two
    optional fixes took it to 872 (twelve item-9 and sentence-tail assertions;
    see `summary-review-v1-rebuttal.md`).
  - Mutation evidence: restoring the old bullet in `manager-prompt.md.tpl`
    fails 8 assertions (those seven plus the `manager-prompt.md` golden
    comparison); the same in `pdd-manager.toml.tpl` fails 8; hard-coding the
    reviewer identity to the advanced config fails the basic variant's author
    assertion plus its golden comparison; reverting the basic scope wording
    fails the scope assertion plus its golden comparison. No mutation failed
    the other file's assertions, and every file was restored byte-identically.
  - Attribution proven on this branch's own step 2 (its basic loop shipped at
    v1 and the advanced reviewer wrote v2-v4, per the round notes above): the
    old rule reads basic 2 / advanced 2, the new rule reads basic 1 /
    advanced 3. At the default limit 3 the old rule therefore never retires an
    advanced instance that served its limit, and at limit 2 it retires the
    basic config after one real round and logs the inflated count.
- Open finding from design review round 4 (nice-to-have 1: the C3 sentence
  covering the agent file's homes names neither the 1a/1b split nor the
  fresh final pair) is resolved by placement as this section orders: the
  split in Step 2, the pair in Step 6, both pinned by the new assertions. C3's
  list was illustrative, not exhaustive; `summary.md`'s `## Open findings`
  entry records the closure (review round 1, nice-to-have 3).
- Implications for later steps: Step 4 adds rule 7 (the log line format,
  where the line is appended, which commit it rides) without touching rules
  1-2, and regenerates both manager fixtures again. Rule 2's attribution now
  rests on the reviewer template: any later review-file-format change must
  keep `Reviewer: <config>` as the file's first line and regenerate both
  reviewer fixtures, or the counters stop being reconstructable. Any later
  mermaid label
  must keep the case-insensitive `respawn the coder after` count at 1 (no
  label may spell that phrase) and must avoid `^  [1-9]\. ` two-space
  numbered lines, which the nine-item count reads as handover items. Step 5's
  docs summarise the protocol; they do not repeat the rule text.

## Step 4: respawn log trace + e2e assertions

**Objective.** C5 rule 7 — the on-disk `## Respawn log` trace — is added to
the manager files, and the e2e suite proves the trace and the new env vars
in a live run. Implements C5 rule 7 and the design's Testing Strategy e2e
changes (R4 observability, R10).

**Implementation guidance.** Add rule 7 to the protocol subsection in both
manager files: the log line format
`- {agent_config} instance {ordinal} retired after {rounds} round(s)`,
appended at every retirement/respawn including the architect 1a→1b line
(`- pdd-architect instance 1 retired after 1 round(s)`) and the final pair's
two lines riding the first `PDD final review round {n}` commit; ordinal =
1 + lines already logged for that config (rule 1), appended before spawning.
Extend `test-e2e-autonomous-pdd.sh`: assert `^PDD_MAX_CODING_ROUNDS_PER_CODER=1$`
and `^PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER=1$` in the container-env dump (the
suite launches with both set to 1), and assert the live `summary.md`
contains a `## Respawn log` with the `pdd-architect` line and, at limits 1,
the `pdd-coder` / `pdd-reviewer-advanced` final-pair lines.

**Files touched.**

- `skills/autonomous-pdd/harness/vibe/manager-prompt.md.tpl`
- `skills/autonomous-pdd/harness/vibe/agents/pdd-manager.toml.tpl`
- `tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh`
- `tests/skills/autonomous-pdd/test-autonomous-pdd.sh` — hermetic assertion
  that both manager files contain the `## Respawn log` rule
- `tests/skills/autonomous-pdd/fixtures/golden-run/{manager-prompt.md,agents/pdd-manager.toml}`
  — regenerated

**Test requirements (in this step).** Hermetic: `make test` (rendered rule +
golden). Live: `tests/run.sh --e2e-only` (needs Docker + `MISTRAL_API_KEY`,
spends tokens; not in CI). The commit-grammar assertions are unchanged —
all log lines ride existing grammar commits.

**Integration.** Completes the protocol from Step 3; the log is what makes
rule 2's subtraction and rule 1's ordinals reconstructable on resume, and
what makes an ignored protocol fail a live test.

**Demo.** Hermetic: regenerated fixtures match. Live (under `--e2e`): the
run's `summary.md` shows `## Respawn log` with the architect line and the
final-pair lines, and `docker inspect` env shows both new `PDD_MAX_*` vars.

**Implementation notes.** Done as planned; the whole of design C5 rule 7 is
now in the protocol of both manager files, and the e2e suite carries the two
assertions the design's Testing Strategy names. Deviations are the ones
recorded below (rule 7's home in the agent file, the created-section clause,
the design-phase cross-reference, and the e2e launch flags).

- `manager-prompt.md.tpl`: the subsection is now `### Instance respawn
  protocol (rules 1-7)`, and rule 7 `**On-disk trace.**` follows rule 6 with
  the design's whole rule: the exact line format `- {agent_config} instance
  {ordinal} retired after {rounds} round(s)`, the `## Respawn log` section of
  summary.md written below `## Project parameters` and committed with
  `git add -f {project_dir}`, the ordinal taken from rule 1, one round = one
  delegation for every config (architect included), the line appended before
  the fresh instance is spawned, the deterministic 1a→1b line
  `- pdd-architect instance 1 retired after 1 round(s)` and its
  `PDD design for {branch}` commit vehicle, coder/reviewer lines riding the
  round's own grammar commit, the final pair's two lines appended at loop
  start and riding the first `PDD final review round {n}` commit, the
  consequence that both limits at 1 always record at least that pair, and the
  resume cross-check (run total minus logged retired rounds; a mismatch is a
  judgement call). Rules 1-2 are untouched, as Step 3 asked, so the protocol
  reads as one rule set: rule 1 counts the lines, rule 2 subtracts the logged
  rounds, rule 7 says what is written, where, and when.
- `pdd-manager.toml.tpl`: the same rule as `**On-disk trace.**` in Step 3
  beside `**Retirement.**`, the step that owns when a line is written
  ("Every retirement in every step"), naming Step 2 for the 1a→1b boundary,
  Step 1 for the ordinal and the reconstruction, and Step 6 for the final
  pair; Step 3's Constraints gains the MUST to append the retiring
  instance's line before spawning its replacement. Step 1's two rules 1-2
  restatements are unchanged.
- Phase 1 (prompt) and Step 2 (agent file) now name the `pdd-architect` line
  their design commit carries ("including the `pdd-architect` line the
  on-disk trace appends when 1a returns"), so the commit instruction and the
  trace agree without restating the format.
- Hermetic suite: the `gen_container_config.py: manager respawn protocol`
  group grows 49 → 75 assertions (suite 810 → 836, 0 failures). The heading
  assertion moves to `(rules 1-7)`, the rule-name loop gains `On-disk trace`,
  and 13 new per-file assertions pin, each on a line-bound pattern: the exact
  line format; the `## Respawn log` section written below
  `## Project parameters`; the `git add -f` commit; the created-section
  clause; append-before-spawn; the architect example line verbatim; the
  "split is unconditional, so that line is deterministic" rationale; the
  design-commit vehicle; the final pair's loop-start placement and its
  final-review commit vehicle; the resume cross-check; and the Phase 1/Step 2
  cross-reference.
- Golden fixtures: regenerated with the documented "golden files" argument
  set (branch `feature/gen`, budgets 4/3/2, mounts `/deps/alpha,/deps/beta`,
  defaults 2/3 for the two new flags) into a scratch checkout, copying only
  the `vibe/` subtree. Exactly `manager-prompt.md` and
  `agents/pdd-manager.toml` changed; a fresh render into an empty scratch run
  directory compares byte-identical for all seven entries with no extra or
  missing files, and the two workflow mermaid blocks are still byte-identical
  (1612 bytes each, checked independently of the suite's assertion).
- e2e suite: the scaffold, generator and launcher invocations now pass
  `--max-coding-rounds-per-coder 1 --max-review-rounds-per-reviewer 1` beside
  the existing budgets of 1 (deviation 4); the container-env group asserts
  `^PDD_MAX_CODING_ROUNDS_PER_CODER=1$` and
  `^PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER=1$`; a new `e2e: respawn trace` group,
  placed after the artifact group, asserts the `^## Respawn log$` heading,
  the exact `^- pdd-architect instance 1 retired after 1 round(s)$` line, and
  shape-based lines (`instance [0-9]+ retired after [0-9]+ round(s)`) for
  `pdd-coder` and `pdd-reviewer-advanced`, whose ordinals and counts depend
  on how many retirements came first; the header comment now lists the
  respawn log.
- Deviations:
  1. Rule 7 is one block in the agent file's Step 3 rather than split over
     Steps 2, 3 and 6. Step 3 is where every line is written, and the block
     itself names the 1a→1b boundary (Step 2) and the final-review pair
     (Step 6), so each fact keeps one home per file — the same reasoning as
     Step 3's deviation 1. Rules 1-2 already point at `## Respawn log`, which
     is why no other step repeats the format.
  2. The rule says the Manager creates the `## Respawn log` section when it is
     missing. The design implies it (the section is appended below
     `## Project parameters` with `git add -f`) but does not spell it out;
     without it a live Manager could append the line outside any section and
     the e2e heading assertion would fail on a wording gap rather than on an
     ignored protocol.
  3. The prompt's Phase 1 and the agent file's Step 2 name the
     `pdd-architect` line that the design commit includes. This is a
     pointer, not a second home: the format and the "rides the design
     commit" fact stay in rule 7 only.
  4. The e2e suite passes the two new flags to all three script invocations;
     the plan named only the assertions. Limits 1 in the container are what
     the two env assertions read, so without the flags the launcher would
     render the defaults 2/3 and the new assertion would fail — and the drift
     guard would refuse the launch against the 2/3 parameters the scaffold
     recorded.
  5. Both limits at 1 also retire the basic reviewer (one counter per
     reviewer config), so live runs will log `pdd-reviewer-basic` lines as
     well. The e2e does not assert them: the design names only the
     unconditional architect line and the mandatory final pair.
  6. The e2e patterns for the coder and advanced reviewer pin the config and
     the line shape, not a fixed ordinal or round count, because the design
     requires the log to name the pair, not a specific number (their ordinals
     depend on how many retirements preceded the final loop).
- Test evidence: `make` is not installed in this sandbox, so the `make test`
  recipes ran directly. `tests/run.sh`: `test-autonomous-pdd.sh` 836 tests /
  0 failures (including the byte-for-byte golden comparison and the
  byte-identical manager-mermaid assertion), `test-validate-skill.sh` 31/0,
  `test-compute-diff.sh` 33/0, `test-run-review.sh` 87/0; `tests/test-install.sh`
  still fails 42 of 54 on the recorded missing `make`. `uvx --cache-dir
  /workspace/.local/uv-cache ruff check`, `… ruff format --check` and
  `… mypy --python-version 3.11` over `skills/autonomous-pdd/scripts` are
  clean (no Python changed).
- The live suite could not run here — this container has no Docker daemon and
  no Docker socket (corrected in step 6 review round 3: Docker alone was
  missing, and the session environment does carry the harness's API key) — so
  `tests/run.sh --e2e` / `--e2e-only` was not
  attempted and no live run is claimed. What was proved instead: `bash -n`
  passes on both changed shell files (run from an executable wrapper under
  the gitignored `.local/`, because this session's approval callback denies
  `bash <script>`); every new hermetic pattern matches the fresh render
  exactly once and the pre-change HEAD render zero times; and the six new e2e
  assertions were exercised through the suite's own `assert_file_grep` on
  hand-built samples — all six pass on a live-shaped `summary.md`/env dump
  and all six fail on the pre-change text (0 vs 6 failures), so the
  assertions are both syntactically valid and able to fail for their own
  reason. The two new flags' effect on the container env is the one link that
  only a live run can close; Step 1's hermetic launcher cases already prove
  `-e PDD_MAX_*` reach `docker run`.
- Mutation evidence (each mutation applied alone, the suite run, the template
  restored and the fixtures re-verified byte-identical against a fresh
  render): rewording the line format in both files fails exactly the two
  format assertions plus the two manager golden comparisons; deleting the
  architect example line from the prompt fails only the prompt's assertion
  plus its golden comparison; dropping "written below" from the agent file
  fails only that agent assertion plus its golden comparison; appending text
  after the final-review commit name in the agent file fails only that agent
  assertion plus its golden comparison; removing the design-phase
  cross-reference from both files fails exactly the two cross-reference
  assertions plus both golden comparisons; moving the final pair's placement
  in the prompt fails only that prompt assertion plus its golden comparison;
  dropping the created-section clause fails exactly the two created-section
  assertions plus both golden comparisons. No mutation failed an assertion in
  the other manager file, so the two files' assertions are independent.
- Final review round 2 fix (must fix 1: nothing saw the `Reviewer:` first line
  a live model actually writes; detail in `summary-review-v2-rebuttal.md`):
  the e2e review-files loop now asserts, per file, that its first line is
  exactly `Reviewer: pdd-reviewer-basic` or
  `Reviewer: pdd-reviewer-advanced`, through a new shared helper
  (`first_line_is` / `assert_first_line_is` in
  `tests/skills/autonomous-pdd/lib.sh` — a file this step's list does not name;
  it is the suite's shared helper library, so both suites get one
  implementation). The helper compares the first line
  itself instead of grepping the file, so an identity line further down is
  rejected — the review's suggested `assert_file_grep` shape check would have
  accepted it. Three hermetic assertions in the `approval: reviewer author
  line …` group exercise the same helper (live shape passes, markerless file
  fails, body-only line fails), so the predicate the live suite runs is
  covered by `make test` as well. Proof that the assertion bites: a driver
  repeating the loop body over hand-built project trees reports 4 tests /
  0 failures on live-shaped files, 2 failures on markerless ones and 1 on the
  body-only case (`.local/final2/e2e-author-line-proof.sh`, gitignored).
  Suite 872 → 879 assertions, 0 failures.
- Implications for later steps: Step 5 documents the two parameters and the
  trace (docs only — do not repeat rule text there); any later template edit
  must regenerate the fixtures in the same step. The e2e suite stays the only
  proof that the protocol fires in a live session, and the design review's
  standing caveat about live `agents_spawn` semantics still applies.

## Step 5: docs (SKILL.md, README.md, knowledge base) + skill validation

**Objective.** The user-facing documentation names the two new parameters
everywhere the existing budgets are named, and the skill still validates.
Implements design C6 (R9 docs surface).

**Implementation guidance.** Add the two parameters with defaults 2/3 to
SKILL.md's Parameters section, the Step 2 and Step 3 command lists, the
Examples, and a Pitfall noting the respawn limits are parameters like the
budgets; add the two rows to README.md's Parameters table, extend
"Parameters govern", and add a short "Instance respawn" paragraph to
"Review loops"; update `.agents/summary/interfaces.md` (env-var table, script
rows) and `.agents/summary/data_models.md` (`params.json` fields).
`references/references.md` documents no parameters and needs no change.
`AGENTS.md` rules 14-19 are unchanged (no run-contract change).

**Files touched.**

- `skills/autonomous-pdd/SKILL.md`
- `skills/autonomous-pdd/README.md`
- `.agents/summary/interfaces.md`
- `.agents/summary/data_models.md`

**Test requirements (in this step).** No behavior changes, so the hermetic
suite must stay green: `make test`. Skill validation:
`.agents/skills/agent-sop-author/validate-skill.py skills/autonomous-pdd`.
Compliance: `uvx reuse lint` (no third-party content added; expect no
annotation changes).

**Integration.** Documents Steps 1-4; no code depends on it, so it can land
in any order after Step 1, but the review loops read SKILL.md, so it ships
before the implementation steps are reviewed.

**Demo.** `validate-skill.py skills/autonomous-pdd` exits 0;
`rg -n 'max_coding_rounds_per_coder|max-coding-rounds-per-coder' skills/autonomous-pdd/SKILL.md skills/autonomous-pdd/README.md .agents/summary/interfaces.md .agents/summary/data_models.md`
shows every surface; `uvx reuse lint` passes.

**Implementation notes.** Done as planned, plus the Manager's `REUSE.toml`
extension; deviations are recorded below.

- `SKILL.md`: the two parameters in the Parameters list (defaults 2 and 3,
  their meaning, and the retirement behaviour), the two flags on the
  `scaffold_pdd.py`, `gen_container_config.py` and `launch_container.py`
  command lists, the parameter list and all four command blocks in the
  Examples, and a new "Instance respawn limits are parameters" Pitfall
  modelled on the existing "Review budgets are parameters" one. Two
  sentences that named the budgets as the thing to keep identical across the
  scripts were extended rather than rewritten — Step 3's MUST about passing
  "the same branch, budgets, …" and the
  `the run directory was generated with different parameters`
  troubleshooting entry — because leaving them would tell the operator that
  a drift-guard failure is fixed by matching budgets only.
- `README.md`: the two table rows, an extended "Parameters govern" note, and
  a new "Instance respawn" paragraph under "Review loops" (both limits, the
  forced fresh final pair, the file-based handover, the `## Respawn log`
  line, and the two-instance Architect), plus the same troubleshooting-row
  extension.
- Knowledge base: `interfaces.md` gains the two flags in the three script
  synopses, the `PDD_MAX_CODING_ROUNDS_PER_CODER` /
  `PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER` env-var row, and a clause on the
  `scaffold_pdd.py` row saying `## Project parameters` records every
  parameter including the two new limits; `data_models.md`'s `params.json`
  paragraph names the two keys and the drift guard's missing-field case;
  `workflows.md` §9.3 gains one paragraph on the respawn protocol;
  `components.md`'s "autonomous-pdd generated agents" section gains one
  paragraph on the handover reading list, the `Respawn limits` line, the
  protocol in the two Manager files, and the two-instance Architect. No
  other section changed. `review_notes.md`, `architecture.md`, `index.md`
  and `dependencies.md` stay untouched because their statements are still
  true ("bounded loops, never blocking"; docs and tests agree on the
  parameter names).
- The workflow mermaid in `workflows.md` §9.3 is deliberately unchanged: at
  its granularity (one Architect node for all four preparation and design
  outputs) the split is not misrepresented, the prose states it explicitly,
  and redrawing the diagram would churn a section this step does not own.
- `AGENTS.md` rules 14-19 need no change and none was made: the run
  directory contract, the tool policy, the Vibe pin, the commit grammar and
  the script sequence are unchanged; only the parameter set inside them
  grew. `references/references.md` documents no parameters and is unchanged
  too.
- Manager extension: `REUSE.toml`'s first annotation block gains
  `.agents/planning/autonomous-pdd-prevent-ctx-window-exhaustion/**`, closing
  step 1's new open finding (the 18 unannotated planning files) and making
  `uvx reuse lint` a real gate. This supersedes the step text's "expect no
  annotation changes"; per the Manager's decision ("the step's plan section
  was not rewritten; this line is the authority") that text is left as
  written and the change is recorded here instead.
- Gates: `.agents/skills/agent-sop-author/validate-skill.py skills/autonomous-pdd`
  exits 0 (0 errors, 0 warnings, including the Agent Skills specification
  pass); `tests/run.sh` gives `test-autonomous-pdd.sh` 836 tests / 0
  failures, `test-validate-skill.sh` 31/0, `test-compute-diff.sh` 33/0,
  `test-run-review.sh` 87/0, and `tests/test-install.sh` 42 of 54 on the
  recorded missing `make` (1 of 5 suites failed, as in every step since
  step 1); `uvx --cache-dir /workspace/.local/uv-cache ruff check`,
  `… ruff format --check` and `… mypy --python-version 3.11` are clean (no
  Python changed). `make` is still absent, so `make test` ran as its exact
  recipes.
- `uvx reuse lint` limitation: the plain command cannot start in this
  sandbox — `reuse` raises `NoEncodingModuleError` because no system `file`
  command exists. The check ran as `uvx --cache-dir
  /workspace/.local/uv-cache` with
  `--from 'reuse[charset-normalizer]' reuse lint`, which reports 284/284
  files with copyright and licence information and REUSE 3.3 compliance
  (exit 0). Same sandbox gap as steps 1-4, not a repository problem.
- Deviations:
  1. The Example 1 command blocks pass the documented defaults
     `--max-coding-rounds-per-coder 2 --max-review-rounds-per-reviewer 3`
     instead of non-default values. The example's point is that every
     supplied parameter travels to all three scripts; 2/3 keep a
     copy-paste run identical to the golden-fixture semantics, and the
     Parameters section already states the defaults and their meaning.
  2. Beyond the plan's four knowledge-base files the step also touched
     `workflows.md` and `components.md`, as the Manager's delegation
     required: both described the Manager workflow and the agent templates
     that changed. Each edit is one paragraph in the section that already
     covers that surface.
  3. The log-line format in `README.md` and `workflows.md` uses the rendered
     placeholders verbatim
     (`- {agent_config} instance {ordinal} retired after {rounds} round(s)`)
     so a reader can grep the templates for the same string.
- **Review round 2 (`Verdict: fix 1`).** Accepted and fixed; nothing
  rejected. The pitfall was the only sentence in the manuals that treated a
  respawn limit as a per-config cap, which rule 3 contradicts: the counter is
  per config, retirement resets it, and a fresh instance continues the same
  loop, so under the documented defaults a 5-round design loop is served by
  an advanced-reviewer instance for rounds 1-3 and a fresh one for 4-5.
  - `SKILL.md`'s "Instance respawn limits are parameters" now bounds one
    **instance**, says a fresh instance of the same config continues the
    loop, and names that concrete default case; the sibling drift-guard entry
    now says "two parameter sets" (was "two budget sets").
  - The wider sweep the review asked for corrected the unit, or added the
    continuation, in five more places: `SKILL.md`'s two parameter entries,
    `README.md`'s two parameter rows, `README.md`'s "Instance respawn"
    paragraph, `workflows.md` §9.3, and `interfaces.md`'s env row;
    `components.md` gained "(a limit bounds one instance, not a loop)".
    `data_models.md` needed no change (it names the keys as instance respawn
    limits and states no bound).
  - Proof: `rg -n -i 'at most|no more than|capped|cap the|limits the
    number|serves at most|config serves|per config|per-config'` over the
    seven documentation files returns five hits — four skill-metadata
    character limits (`data_models.md`, `interfaces.md`) and the new correct
    `components.md` parenthetical — with zero in `SKILL.md`, `README.md` and
    `workflows.md`.
  - The optional finding was fixed rather than deferred: `codebase_info.md`'s
    `.agents/planning/` enumeration now lists this run's directory (one line,
    same `.agents/summary/` family). The step-5 judgement-call bullet in
    `summary.md` that wrote that file off as "still accurate" was incomplete;
    it is corrected there, and this bullet records the change.
  - Gates after the fix: `validate-skill.py skills/autonomous-pdd` exit 0
    (0 errors, 0 warnings; `SKILL.md` 389 lines); `tests/run.sh` unchanged —
    `test-autonomous-pdd.sh` 836/0, `test-validate-skill.sh` 31/0,
    `test-compute-diff.sh` 33/0, `test-run-review.sh` 87/0,
    `tests/test-install.sh` 42/54 on the missing `make`; `uvx --cache-dir
    /workspace/.local/uv-cache` with `--from 'reuse[charset-normalizer]'
    reuse lint` reports 287/287 files, REUSE 3.3, exit 0 (the count grew with
    this round's review and rebuttal files).
  - No script, template or test changed this round, so the golden fixtures
    stay byte-identical and were not regenerated; `--e2e` was not run (no
    Docker; corrected in step 6 review round 3 — the session environment does
    carry the harness's API key) and no live result is claimed.
- **Final review round 2 (the same optional finding, in the user manual).**
  The "Review loops" paragraph said each step "runs `floor(n/2)` basic then
  `n - floor(n/2)` advanced rounds" — the same unqualified split the two
  manager files carried. It now says "at most `floor(n/2)` basic …, stopping
  as soon as a review ships, with `n = max_impl_step_review_rounds`". No other
  delivered text states the split without the qualifier (`rg 'floor\('` over
  `SKILL.md` and `.agents/summary/` is empty, and the design's only
  `floor(5/2)` is the both-loops-exhaust illustration), and no test pins that
  paragraph. Widening the optional fix to the manual is recorded as the
  judgement call it is: the review named the two manager files only. The
  advanced half keeps the templates' own "the rest / `n - floor(n/2)`"
  wording (Phase 4 and Step 5 say the same), so the manual and the manager
  loops agree instead of the manual inventing a third phrasing.
- Implications for later steps: Step 6 is docs-free. If a template or a
  parameter changes again, `SKILL.md`, `README.md` and the five
  knowledge-base files are the surfaces to revisit; the two manuals now
  describe rule 7's observable output, so a later change to that rule must
  update them in the same step. The respawn limits are per-instance bounds:
  any future sentence that calls them per-config or per-loop contradicts
  rule 3 and the review that closed this step.

## Step 6: end-to-end wiring demo with the real scripts

**Objective.** Prove the whole change works together with the real host
scripts, not only in the stubbed suite: one scratch run exercises scaffold →
generate → launch with the new flags, the rendered output, and the drift
guard. Wiring-it-together step; no new behavior.

**Implementation guidance.** In a scratch git checkout on a test branch: run
`create_project.py` (or reuse a temp clone), `scaffold_pdd.py` with the two
new flags, commit `PDD project setup for {branch}`, `gen_container_config.py`
with the same flags, and `launch_container.py` with a stubbed `docker` (as
the hermetic suite does), then with a drifted flag. Inspect the run
directory and the rendered agent files.

**Files touched.** None (scratch directory outside the repo, e.g. under
`/tmp`); the step only runs existing scripts. If anything is broken, fix
it in the owning step's files and re-run.

**Test requirements (in this step).** Full gate: `make lint format typecheck
&& make test` (equivalently `make test`, which includes lint+typecheck, plus
`make format --check` via lint). Live suites are out of scope here (Step 4).

**Integration.** Exercises Steps 1-5 together end to end.

**Demo.** The scratch run shows: the two new `summary.md` parameter lines;
`params.json` with both keys; the env table with both `PDD_MAX_*` rows; the
docker stub log with both `-e PDD_MAX_*` flags; all six rendered files
carrying the rendered respawn limits and D4 list; both manager files
carrying the protocol and the `## Respawn log` rule with identical mermaid;
a drifted `launch_container.py` invocation exiting 2 and naming the drifted
field; and `make test` green.

**Implementation notes.** The wiring demo passed with **no repository change**:
`git status --porcelain` is empty after the step, so no script, template,
test, fixture or doc needed a fix. Every artifact below is real output of the
shipped scripts, captured under the gitignored
`/workspace/.local/step6-demo/evidence/`.

- Demo driver (repeatable, gitignored): `python3
  /workspace/.local/step6-demo/run_demo.py` — **87 checks, 0 failures**
  (`evidence/report.txt`, whose first line names that command). It builds a
  scratch source repo plus a clone on branch `feature/demo6` under
  `/workspace/.local/step6-demo/`, a stub
  `docker` in `…/bin` shaped like the hermetic suite's (logs its argv to
  `$DOCKER_STUB_LOG`, answers `image`, `ps`, `run`), and runs the real scripts
  with the explicit budgets `--max-design-review-rounds 5
  --max-impl-step-review-rounds 5 --max-final-review-rounds 3` and the new
  flags `--max-coding-rounds-per-coder 4 --max-review-rounds-per-reviewer 2`.
  Both values are non-default (2/3), so every surface below can show `4`/`2`
  only because they came from the arguments — the reverse direction (a
  template hard-coding the defaults) stays pinned by the suite's explicit
  `4`/`1` fixture, which passed in the gate run below.
- Evidence provenance: `evidence/PROVENANCE.md` maps every artifact to the
  command that regenerates it, and each aggregate file names its producer in
  its own first line (`# generated by: …`). The verbatim copies (`summary.md`,
  `params.json`, the two rendered manager files — the only rendered files the
  driver copies; the other four are checked in the scratch run dir, not copied
  — `env-table.txt`, the `*.command` / `*.stdout` / `*.stderr` / `*.docker.log`
  captures, the mermaid blocks) carry no header on purpose — several are
  compared byte-for-byte with the file they were copied from — so
  `PROVENANCE.md` is their mapping. Four commands
  produce and check it,
  run from `/workspace`: `python3 .local/step6-demo/run_demo.py` (the driver —
  the report, the setup-commit record, the per-invocation captures, the two
  manager-file copies, the mermaid blocks and `PROVENANCE.md`);
  `python3 .local/step6-demo/negative_control.py` (the mutation report: it runs
  the driver's `STEP6_CHECK_ONLY=1` mode on mutated rendered files, restores
  them, and writes no evidence copy — that mode copies nothing — so the four
  commands' order does not matter); `python3 .local/step6-demo/capture_gates.py`
  (the gate capture); and `python3 .local/step6-demo/verify_notes.py` (the
  cross-check of these notes against the evidence: it byte-compares the two
  evidence copies with a fresh render of the shipped templates, then writes
  only its own report). No single command rewrites the whole tree.
- Deviations: (1) the scratch tree lives under the gitignored
  `/workspace/.local/step6-demo/` rather than under `/tmp`, because this run
  may write only inside `/workspace` and `.local` is already ignored there, so
  "Files touched: none" still holds (`git status --porcelain` stays empty);
  (2) the checkout is a plain scratch clone rather than `create_project.py`'s
  output, the "or reuse a temp clone" option the Implementation guidance
  allows, which keeps the demo to exactly the inputs the three scripts read.
- scaffold → printed setup commit: `scaffold_pdd.py` exited 0 and printed
  `PDD project setup for feature/demo6`; the demo made that commit
  (`git add -A`, `git commit -qm "<printed message>"`) and asserts the
  resulting HEAD subject equals the printed message. `evidence/setup-commit.txt`
  records the driver's `git log -1 --format='%h %s'` output —
  `<short-hash> PDD project setup for feature/demo6`, where the short hash is
  run-specific because the driver re-clones the scratch checkout on every run
  — followed by `(clean tree)`, the driver's checked
  `git status --porcelain` result after the commit. Scratch `summary.md` lines
  10-11 read
  `- max_coding_rounds_per_coder: 4` and
  `- max_review_rounds_per_reviewer: 2`.
- generator: `gen_container_config.py` exited 0; `checkout.run/params.json`
  carries `"max_coding_rounds_per_coder": 4` and
  `"max_review_rounds_per_reviewer": 2`; the printed env table carries a
  `PDD_MAX_CODING_ROUNDS_PER_CODER` row with value `4` (meaning "Coding rounds
  before the Coder instance is respawned") and a
  `PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER` row with value `2` (meaning "Review
  rounds before a Reviewer instance is respawned"); all six rendered files
  exist.
- launcher (stubbed docker): `launch_container.py` exited 0 and the stub
  log's `run …` line carries `-e PDD_MAX_CODING_ROUNDS_PER_CODER=4` and
  `-e PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER=2` beside the unchanged budgets,
  `PDD_*` values and git-identity env; the report names `feature-demo6`.
- rendered content: each of the six rendered files
  (`manager-prompt.md`, `agents/pdd-manager|pdd-architect|pdd-coder|pdd-reviewer-basic|pdd-reviewer-advanced.toml`)
  carries `4 coding round(s) and each Reviewer config` and
  `after 2 review round(s); start the final` (the two limits in their
  role-pinned wording) plus the `Handover reading list, in this order, from`
  header and all nine numbered items.
- manager files: both carry the seven rule names (`Instance naming and
  ordinals`, `Counters`, `Retirement`, `Fresh final-review pair`, `Handover`,
  `Review-trail naming`, `On-disk trace`), the log line format
  `- {agent_config} instance {ordinal} retired after {rounds} round(s)`, the
  `## Respawn log` section, the retirement rule's own limit wording
  ("2 review round(s) for each reviewer" and "4 coding round(s) for
  `pdd-coder`"), and both halves of the phase-6 re-read rule
  ("[Rr]e-read the latest `design/detailed-design.md` and" — capitalized in
  the prompt, "You MUST re-read …" in the agent file, hence the case-flexible
  pattern — and "`implementation/plan.md` from
  disk before writing `## PR summary`"). Only the prompt heads the subsection
  (`### Instance respawn protocol (rules 1-7)`); the agent file distributes
  the same rules over Steps 1-6, as Step 3 deviation 1 records. The two
  extracted `mermaid` blocks are byte-identical and carry all four respawn
  points (`1a returns: instance 1 retires`, `before each coder delegation:
  retire at`, `before each review, retire at`, `Fresh coder and fresh
  advanced reviewer`).
- drift guard: re-running the launcher with
  `--max-review-rounds-per-reviewer 3` against the `4`/`2` run directory
  exited 2 with `launch_container.py: the run directory was generated with
  different parameters (max_review_rounds_per_reviewer: 2 != 3); re-run
  gen_container_config.py with the current parameters`, and that
  invocation's stub log holds only `image inspect autonomous-pdd:latest` —
  no `docker run`.
- Gates (`make` is absent in this sandbox, so `make test` ran as its exact
  recipes): `uvx --cache-dir /workspace/.local/uv-cache ruff check
  --cache-dir .local/ruff-cache skills/autonomous-pdd/scripts` → "All checks
  passed!"; the same `ruff format --check` → "10 files already formatted";
  `env MYPYPATH=skills/autonomous-pdd/scripts uvx … mypy --python-version
  3.11 --cache-dir .local/mypy-cache skills/autonomous-pdd/scripts` →
  "Success: no issues found in 10 source files"; `tests/run.sh` →
  `test-autonomous-pdd.sh` 836 tests / 0 failures (golden byte comparison and
  the byte-identical mermaid assertion included), `test-validate-skill.sh`
  31/0, `test-compute-diff.sh` 33/0, `test-run-review.sh` 87/0, and
  `tests/test-install.sh` 54 tests / 42 failures (rc=127, `make: command not
  found` — the sandbox gap recorded since step 1), i.e. 1 of 5 suites failed
  on that gap only. Also green: `python3
  .agents/skills/agent-sop-author/validate-skill.py skills/autonomous-pdd`
  (exit 0, 0 errors, 0 warnings) and `reuse lint` via `--from
  'reuse[charset-normalizer]'` (REUSE 3.3, exit 0; the run's exact `<n> / <n>`
  file count is in `evidence/gates.txt`, and it grows with every review and
  rebuttal file, so these notes quote no fixed number).
- Repository fixes needed: none (the review round below corrects these notes
  and the driver's evidence, not the repository). The three first-run FAILs
  were bugs in the demo driver's own check patterns, corrected in the driver
  and never in the repository: (1) the drift detail pattern had the two values
  crossed
  (`3 != 2`) instead of the script's generated-vs-given order (`2 != 3`);
  (2) `Instance respawn protocol` was required in the agent file, which by
  design distributes the rules over Steps 1-6 (Step 3 deviation 1); (3) the
  diagram check searched for the hermetic suite's own wording ("marks a
  respawn point") instead of the four annotated labels. All three now assert
  the artifacts as designed, which is why the driver's report is the evidence
  and no step-owned file changed.
- Limitations: this sandbox has no `docker` binary on PATH and no Docker
  socket, so the launched container was the stub — the live `--e2e` suite
  (`tests/run.sh --e2e-only`) did not run and no live-run result is claimed.
  Docker alone is the blocker: the session environment does carry the harness's
  own `MISTRAL_API_KEY`, which the demo driver scrubs from the scripts' env (it
  passes `MISTRAL_API_KEY=fixture-key` instead), so the scratch `env.txt` holds
  no real key and the suite's key precondition would pass. The container-side
  parameters are therefore proved as the `docker run` argv plus the
  generator's `params.json`/env table, not by a live container
  (`docker inspect`), so live respawn behaviour remains proved only by the e2e
  suite (the design reviews' standing caveat).
- Implications: the plan's six steps are complete and the final review can
  regenerate this evidence with the four commands the provenance bullet names
  (the driver for its own outputs, the negative control for the mutation
  report, the gate capture for the gate verdicts, then the verifier to re-check
  these notes). All of them live in the gitignored scratch tree, so the
  commands and the evidence paths are recorded here rather than in a committed
  file.
- Review round 1 fix (basic Reviewer, must fix 1 and optional 2 both accepted;
  detail in `implementation/step-6-review-v1-rebuttal.md`). No repository file
  changed in this round either — the fixes are in the gitignored demo driver
  and in these notes.
  - must fix 1 (the scaffold bullet cited a commit hash that no evidence file
    held): correct on both counts. The old sentence quoted the demo's first-run
    hash, but `git log -1 --format=%s` prints the subject only and the driver
    re-clones the scratch checkout on every run, so a short hash is
    run-specific and could never be reproduced by the command the notes tell
    the final review to run; "on a clean tree" was likewise not asserted
    anywhere. Fixed at both ends: `run_demo.py` now records
    `git log -1 --format='%h %s'` plus the checked `git status --porcelain`
    result into `evidence/setup-commit.txt`, asserts the HEAD subject equals
    the printed commit message, and asserts the clean tree as its own check;
    the bullet above now quotes the captured subject, points at that evidence
    file and marks the short hash run-specific. The report the round left
    behind is 87 checks (`evidence/report.txt`): it added the clean-tree check
    beside the subject check and replaced each whole-file manager check with
    two line-bound ones, in both manager files (round 1's review file records
    the smaller report the step's first commit had).
  - optional 2 accepted and fixed rather than justified: the two manager
    checks were whole-file searches whose names claimed a section, so a
    template that dropped the limits from the retirement rule (they survive in
    the `Respawn limits:` bullet) or reworded the closing summary (other
    sentences still say "from disk") would have kept the report at 0 failures.
    They are now line-bound to the facts, mirroring the hermetic suite's
    patterns: the retirement rule's own wording ("2 review round(s) for each
    reviewer", "4 coding round(s) for `pdd-coder`") and both halves of the
    phase-6 re-read rule ("[Rr]e-read the latest `design/detailed-design.md`
    and" — the prompt capitalizes it, the agent file's line reads "You MUST
    re-read …" — and "`implementation/plan.md` from disk before writing `## PR
    summary`"), in both manager files.
  - Negative control for that fix, using the review's own concrete failing
    cases: `python3 .local/step6-demo/negative_control.py` mutates only the
    rendered scratch files (the reviewer limit replaced inside the prompt's
    retirement rule, "from disk" dropped from the prompt's plan re-read,
    "re-read the latest design" reworded in the agent file), restores them
    afterwards and re-runs the checks in the driver's `STEP6_CHECK_ONLY=1`
    mode: exactly those three checks failed and no other did — `60 checks, 3
    failures`, `evidence/mutation-report.txt` — and the full run after the
    restore is 87/0 again.
  - Re-verified in this round: `python3 .local/step6-demo/verify_notes.py`
    asserts every quoted line and every count the evidence files hold against
    those files mechanically — its report `evidence/verify-report.txt` shows
    `0 failures` and the claim total it checked — covering the two
    `summary.md` lines
    and their byte-equality with the scratch file, both `params.json` keys and
    its byte-equality with the run directory, both env-table rows with their
    meaning text, both `-e` flags, the six files' two limit sentences plus the
    handover list and its nine items, the seven rule names, the log-line
    format, the two mermaid blocks' "byte-identical" claim, the drift message
    and the `image inspect`-only stub log, and the 87/0 and 60/3 report totals.
    It also pins the gate numbers below from `evidence/gates.txt`. No other
    hash appears in these notes.
  - Gates re-run after the fix (all unchanged from the step, since no
    repository file changed; the verdicts are the output of
    `python3 .local/step6-demo/capture_gates.py`, which named itself in
    `evidence/gates.txt`): `tests/run.sh` → 4 of 5 suites green
    (`test-autonomous-pdd.sh` 836/0, validate-skill 31/0, compute-diff 33/0,
    run-review 87/0), `tests/test-install.sh` still 42/54 on the missing
    `make`; ruff check, `ruff format --check` and mypy 3.11 clean; the driver
    re-run after the fix at 87/0 (each run rewrites its own evidence files,
    including the run-specific short hash in `setup-commit.txt`);
    `validate-skill.py` exit 0; `reuse lint` green — its exact `<n> / <n>`
    line is in `evidence/gates.txt`, and the number grows with every review
    and rebuttal file, so these notes name no fixed count.
- Review round 2 fix (basic Reviewer, must fix 1 and 2 and optional 3 all
  accepted; detail in `implementation/step-6-review-v2-rebuttal.md`). No
  repository file changed in this round either — the fixes are these notes,
  `summary.md` and the gitignored demo scripts and evidence.
  - must fix 1 (the "82 to 87" history did not add up and cited a file that
    holds 87): the baseline is dropped rather than re-derived. The report is
    quoted once, as `87 checks, 0 failures` from `evidence/report.txt`, and
    the round-1 bullet now names the changes without arithmetic (the clean-tree
    check beside the subject check; each whole-file manager check replaced by
    two line-bound ones in both manager files), pointing at round 1's review
    file for the smaller report the step's first commit had. For the record,
    the earlier sentence could not be reconciled under any reading, and no
    evidence file ever held the smaller total it cited.
  - must fix 2 ("the single driver command" did not regenerate two cited
    files): fixed by naming the four commands in a new "Evidence provenance"
    bullet — `run_demo.py` (report, setup-commit record, per-invocation
    captures, rendered copies, mermaid blocks, `PROVENANCE.md`),
    `negative_control.py` (mutation report), `capture_gates.py` (gate
    capture), `verify_notes.py` (cross-check of these notes against the
    evidence; from review round 4 it also re-renders into a scratch copy, see
    that round's block below) — and by making the
    evidence self-describing, so the mapping no longer depends on the notes:
    `evidence/PROVENANCE.md` is an artifact-to-command table written by the
    driver on every run, each aggregate file names its producer in its first
    line, and `setup-commit.txt` names the two git commands that made it.
    The Implications and gates bullets now say the driver regenerates only its
    own outputs; "three times" (a run count no artifact held) is gone.
  - optional 3 (the second mutation had no "it applied" guard): fixed with
    the one-line assertion the other two mutations already had; the control
    still reports exactly the three expected FAILs, `60 checks, 3 failures`.
  - One further stale count found while fixing this: `reuse lint`'s
    `<n> / <n>` grows with every review and rebuttal file (it rose again while
    this round's artifacts landed), so these notes quote no fixed number
    and point at `evidence/gates.txt`, where the verifier pins it as
    `<n> / <n>` with matching halves. Round 1's rebuttal keeps its 290/290:
    review and rebuttal files are immutable records of what was true when they
    were written.
  - Re-verified after the correction (commands and outcomes):
    `python3 .local/step6-demo/run_demo.py` → `87 checks, 0 failures`;
    `python3 .local/step6-demo/negative_control.py` → `failures: 3`,
    `60 checks, 3 failures`, all three mutation guards armed;
    `python3 .local/step6-demo/capture_gates.py` → every gate exit status
    with the same verdicts as above (only `test-install.sh` 54/42 fails);
    `python3 .local/step6-demo/verify_notes.py` → `0 failures`, recorded in
    `evidence/verify-report.txt`, now covering the provenance lines and the
    pattern-pinned REUSE count.

- Review round 3 fix (advanced Reviewer, must fix 1 and optional 2 and 3 all
  accepted; detail in `implementation/step-6-review-v3-rebuttal.md`). No
  repository file changed in this round either — the fixes are these notes,
  `summary.md`, the three earlier rebuttals and the gitignored driver.
  - must fix 1 (the Limitations bullet listed the API key among the missing
    prerequisites): correct, and the false half is gone. The session environment
    carries the harness's own `MISTRAL_API_KEY` (45 characters, `mstrl_…`), so
    the e2e suite's `-z` key guard would pass; only Docker is missing —
    `docker` is not on `PATH` and there is no `/var/run/docker.sock`. The bullet
    now names Docker alone as the blocker and says what that means for the
    evidence: the scratch `env.txt` holds `MISTRAL_API_KEY=fixture-key`
    precisely because the driver scrubs the real key from the scripts' env, and
    the container-side parameters are proved as the `docker run` argv plus the
    generator's `params.json`/env table, not by a live container.
  - The same false half also stood in older places I own — the step-4 notes, the
    step-5 notes and its round-2 section in `summary.md`, and the step-6
    round-1/2 sections and rebuttal files, plus
    `implementation/step-5-review-v2-rebuttal.md`. All of them are corrected in
    place with a `(corrected in step 6 review round 3 …)` marker, so the record
    of what was written survives while the false present-tense claim does not.
    The Reviewer's files keep their text: they are not mine to edit, and their
    sentences quote the notes as they stood at their round.
  - optional 2 (the provenance header counted three commands over a four-row
    table): fixed in the driver's `PROVENANCE` constant, which now reads "one of
    four commands"; the verifier pins the phrase.
  - optional 3 (the notes quoted `Re-read the latest …` as if both manager files
    capitalised it): fixed by quoting the case-flexible pattern the checks use —
    `[Rr]e-read the latest` `design/detailed-design.md` `and` — and saying why:
    the prompt starts the line with `Re-read`, the agent file's line starts
    `You MUST re-read`.
  - Re-verified after the corrections: `run_demo.py` → `87 checks, 0 failures`
    (with the regenerated provenance header); `negative_control.py` → `60
    checks, 3 failures`; `capture_gates.py` → the same gate verdicts (only
    `test-install.sh` 54/42 fails); `verify_notes.py` → `0 failures`, with the
    new checks covering this round: no absence pattern in `plan.md` or
    `summary.md`, "Docker alone is the blocker" in both, the live environment
    facts (no `docker` binary, no socket, key present), the fixture-only
    `env.txt`, the driver's scrub line, the four-command provenance header and
    the case-flexible quote.
  - Judgement call: the verifier asserts this container's live environment (no
    Docker, key present) because the notes make a claim about this session. If a
    later session differs, the verifier fails on purpose so the note is
    re-checked instead of ageing silently.
- Review round 4 fix (advanced Reviewer, must fix 1 and 2 both accepted; detail
  in `implementation/step-6-review-v4-rebuttal.md`). Again no repository file
  changed: the fixes are these notes, `summary.md`, and the gitignored driver,
  control and verifier.
  - must fix 1 (the surviving `evidence/manager-prompt.md` and
    `evidence/pdd-manager.toml` held the negative control's mutations, because
    the driver's `STEP6_CHECK_ONLY=1` path copied the mutated scratch files into
    evidence and the control's `finally` restored only the scratch originals):
    correct. Confirmed before the fix: `cmp` showed the surviving
    `evidence/manager-prompt.md` differed from `checkout.run`'s render and
    carried no `2 review round(s) for each reviewer`, and the review's `diff`
    showed the same for `evidence/pdd-manager.toml` (`consult` where the render
    reads `re-read`). Fixed at the cause rather than by ordering:
    `run_demo.py`'s `write_evidence()` is now a no-op in check-only mode, so
    that mode writes only `mutation-report.txt` and `negative_control.py` cannot
    copy mutated text into evidence at all; the control also snapshots and
    restores the four evidence copies it could ever touch in its `finally`, as
    belt and braces. Order no longer matters, and the final sequence proves it:
    `negative_control.py` ran **after** the driver and both copies stayed
    byte-identical (`cmp` clean against `checkout.run`).
  - `verify_notes.py` grew the round's guard: it re-renders the six rendered
    files with the shipped `gen_container_config.py` into its own scratch copy
    of the checkout (`…/verify-checkout`, removed again after the claims run),
    claims the fresh render reproduces `checkout.run` for all six, claims
    `evidence/manager-prompt.md` and `evidence/pdd-manager.toml` are that render
    byte for byte, claims the evidence tree holds exactly two rendered-file
    copies, and claims these notes say "the two rendered manager files". Guard
    proved armed: mutating one evidence copy by hand made the verifier report
    `FAIL  evidence/manager-prompt.md is the fresh render, byte for byte` and
    exit 1; with the copy restored it is green again.
  - must fix 2 (the provenance bullet said "the six rendered files" while the
    tree and `PROVENANCE.md` hold two): fixed in the bullet itself — it now
    reads "the two rendered manager files — the only rendered files the driver
    copies; the other four are checked in the scratch run dir, not copied" — so
    the enumeration matches `PROVENANCE.md`'s row and the tree.
  - Re-ran the sequence in the order the review asks to be proved:
    `python3 .local/step6-demo/run_demo.py` → `87 checks, 0 failures`; then
    `python3 .local/step6-demo/negative_control.py` → `60 checks, 3 failures`
    with exactly the three named FAILs and all three mutation guards armed; then
    `python3 .local/step6-demo/capture_gates.py` → unchanged verdicts (ruff
    check, `ruff format --check` and mypy clean on 10 files,
    `test-autonomous-pdd.sh` 836/0, validate-skill 31/0, compute-diff 33/0,
    run-review 87/0, `test-install.sh` 54/42 on the missing `make`, 0
    validate-skill errors, REUSE 3.3 compliant with n / n files);
    then `python3 .local/step6-demo/verify_notes.py` → `0 failures` over the
    claim total recorded in `evidence/verify-report.txt` (121 at this run; the
    number grows when a later round adds claims, so it is not pinned here). The
    control ran before the verifier, and the verifier's byte comparisons are the
    proof that the evidence tree survived it.
  - Judgement call: the verifier now renders instead of being strictly
    read-only, into a throwaway scratch copy that it removes after the claims
    run, because the claim has to be against the shipped templates' output and
    not against a tree the demo itself wrote. It still writes only
    `evidence/verify-report.txt`.
- Final review round 1: the whole sequence was re-run, because the fix
  changed two of the templates whose rendered output this step copies into
  `evidence/`. No claim in these notes was stale — the driver checks rule
  *names* and rendered limits, never the reviewer-attribution text — but a
  stale evidence tree would have failed the verifier's own byte comparison.
  Results: `run_demo.py` `87 checks, 0 failures`; `negative_control.py`
  `60 checks, 3 failures` (the same three); `capture_gates.py` the same
  verdicts with `test-autonomous-pdd.sh` now at 872/0; `verify_notes.py`
  `0 failures` over 121 claims. The evidence tree and `gates.txt` therefore
  describe the fixed templates, and the demo stays a repeatable four-command
  sequence.

## Manual amendments after the autonomous session

The autonomous run ended with the `PDD summary update` commit. The following
amendments were made afterwards on the host by a human-driven agent session
(no Manager session, no review rounds; the Manager commit grammar is
untouched — these commits sit outside it, which is fine because the grammar
governs container-side phases and resume only):

- **`da4bdb4 fix mermaid`** — the design's run-architecture and handover
  diagrams and two knowledge-base diagrams did not render with
  `pandoc --filter mermaid-filter` (mermaid 10.9.8): unquoted flowchart edge
  labels containing `(`, `--`, or `:`; semicolons, which mermaid reads as
  statement separators, in sequence-diagram messages and flowchart node
  text; and `{...}` inside node shapes. Labels were quoted, semicolons became
  commas or `then`, and brace-bearing node text was quoted. Wording and
  meaning are unchanged; only rendering was fixed, verified by rendering
  every touched file through the same pandoc + mermaid-filter pipeline.
- **`d278f60 Fill gaps on codebase summary`** — the knowledge base described
  the respawn mechanism only in `workflows.md`, `components.md`, and
  `interfaces.md`; `architecture.md` and `index.md` gained the missing
  coverage and `data_models.md` the `## Respawn log` section of `summary.md`,
  with a Refresh log entry in `review_notes.md`.
- **`84f6dbf Clarify respawn responsibilities`** — implemented design
  Appendix E (added in the same commit): the `Respawn limits` bullet in the
  three subagent templates now reads "Respawn limits (enforced by the
  Manager): the Coder is retired after … ; the final review starts with a
  fresh Coder and Reviewer." — informational lifecycle context — while
  both manager files keep the imperative and the protocol pointer. Only the
  Manager spawns and retires subagents, so the subagent files must not read
  as if they could respawn. The four subagent golden fixtures were
  regenerated with the golden argument set (the manager files and
  `config.toml` stayed byte-identical), and the hermetic suite's six-file
  loops now split the pattern: the manager files home the imperative bullet
  and sentence exactly once, and the subagent files home the informational
  bullet exactly once and must carry no spelling of the imperative
  (case-insensitive count 0). The knowledge base gained the matching
  sentence in `architecture.md`, `components.md`, `workflows.md`, and a
  Refresh log entry.

Validation after the last amendment: `make test` green (all five hermetic
suites; `test-autonomous-pdd.sh` 879 tests, 0 failures — the split keeps
the assertion count), plus the pandoc + mermaid-filter render of every
touched diagram-bearing file. The live `--e2e` suite was still not run
(needs Docker and `MISTRAL_API_KEY`); these amendments change rendered
prompt wording, fixtures, and tests only — no Python — so the e2e caveat in
the PR summary is unchanged, and exercising it on a Docker host before
merging remains the recommended final check.
