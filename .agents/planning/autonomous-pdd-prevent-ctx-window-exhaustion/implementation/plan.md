# Implementation plan: prevent context-window exhaustion in autonomous-pdd

Implements the approved design (`design/detailed-design.md`, shipped on
design review round 4). Each step names the design sections it implements —
the design owns the rationale; this plan owns the order, the files, and the
proofs. All repository paths are relative to the epinoia checkout.

## Checklist

- [ ] Step 1: parameter plumbing end to end (host scripts)
- [ ] Step 2: every-file rendered instructions (reading list + respawn limits)
- [ ] Step 3: Manager respawn protocol in the two manager files
- [ ] Step 4: respawn log trace + e2e assertions
- [ ] Step 5: docs (SKILL.md, README.md, knowledge base) + skill validation
- [ ] Step 6: end-to-end wiring demo with the real scripts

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

## Step 3: Manager respawn protocol in the two manager files

**Objective.** The deterministic respawn protocol (design C5 rules 1-6)
plus the Phase 1 1a/1b architect split and the Phase 6 re-read rule land in
both manager files, with the workflow mermaid annotated identically in both.
Implements C3's manager bullets and C5 rules 1-6 (R1-R5, R10).

**Implementation guidance.** In `manager-prompt.md.tpl`: extend the Basic
context budgets line, add the "Instance respawn protocol" subsection under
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
