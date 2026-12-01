# Step 2 review — round 2 rebuttal

Rebuttal to `step-2-review-v2.md` (`Verdict: fix 1 and 2`). Both must-fix
findings are accepted and fixed; nothing is rejected. Round 1's three
optional findings stay open, as that review excluded them from the fix list.

## Must-fix 1 — the architect's instance-1 clause keyed on file presence

**Accepted.** The artifact-presence test is gone;
`skills/autonomous-pdd/harness/vibe/agents/pdd-architect.toml.tpl:114-119`
(Step 1's reconstruction constraint) now states design C5 rule 2's two keys
in their rule order and nothing else:

- both instances are done once the `PDD design for {{branch}}` commit
  exists;
- without that commit, the instance is 1 while the `pdd-architect` line of
  the `## Respawn log` does not exist, and 2 once it does;
- a missing preparation artifact never re-routes the instance: it is created
  when the pdd skill defines it, otherwise the blocker is recorded — the
  design's Error Handling row, not a fourth routing key.

So the failed-1a state the review describes (log line appended, a
preparation artifact missing, instance 2 spawned) now reads one way only:
the line routes to instance 2 and the missing artifact is instance 2's
blocker to create or record, never a re-routing signal. The Overview note
(`:68-76`) keeps the same two keys, so the file carries no second rule.

Consequences handled in the same change:

- `tests/skills/autonomous-pdd/fixtures/golden-run/agents/pdd-architect.toml`
  regenerated from the template (fresh `gen_container_config.py` run with the
  golden argument set, `vibe/` subtree copied; the regenerated tree compares
  byte-identical to a second fresh render).
- The design commit key now legitimately appears twice in that file (Overview
  note and Step 1's routing rule), so
  `tests/skills/autonomous-pdd/test-autonomous-pdd.sh:1115` pins the
  Overview's own continuation (`… commit exists, which`) instead of a bare
  phrase both lines satisfy, and `:1118` adds an assertion on the routing
  clause (`without that commit you are instance 1 while`). Both fail for
  their own reason; the evidence is below.

## Must-fix 2 — stale Step 3 guidance and no duplication guard

**Accepted**, in both halves.

Plan text (`implementation/plan.md`):

- `:417-427` (Step 3, Implementation guidance) no longer says "extend the
  Basic context budgets line" as if the respawn sentence were still to come.
  It now says the sentence already landed as Step 2's labelled
  `- Respawn limits:` bullet, that the occurrence-count assertions keep it
  single-homed, and that Step 3 may extend that bullet only with a pointer to
  the protocol subsection — never with the sentence again.
- `:300-308` (Step 2, deviation 1) no longer promises Step 3 that extension;
  it points at Step 3's guidance and at the counting assertions, so the two
  passages that disagreed now say the same thing.
- `:362-398` (Step 2 notes) records this round's fix, including the exact
  mutation evidence and the 49 → 74 assertion growth.

I did not add a `## Manager decisions` line: that section is the Manager's.
The plan text is what the Step 3 coder reads and it now matches the
templates; the Manager can mirror the ruling there if it prefers (recorded in
`summary.md`).

Test guard — four `assert_eq 1` occurrence counts per rendered file inside
the existing six-file loop
(`tests/skills/autonomous-pdd/test-autonomous-pdd.sh:1074-1088`):

1. `^- Handover reading list, in this order, from` — the list header;
2. `You may be a fresh instance respawned mid-run` — the fresh-instance
   sentence;
3. `^- Respawn limits: respawn the Coder after` — the labelled bullet;
4. `respawn the Coder after` — the sentence clause itself.

The fourth count exists because of the review's concrete failing case: a
duplicate appended to the `- Review budgets:` bullet carries no
`- Respawn limits:` label, so counts 1-3 stay at 1 and only the clause count
sees it. Group 49 → 74 assertions, suite 736 → 761.

## Mutation evidence

Each mutation was applied to a template, `tests/run.sh` was run, and the
template restored; the fixtures were left untouched, so the mutated file's
golden comparison fails as well in every case.

1. **The review's failing case**, reproduced exactly: the design's respawn
   sentence appended (unlabelled, lowercase) to the `- Review budgets:` bullet
   in `manager-prompt.md.tpl`. Result: `761 tests, 2 failures` — the golden
   comparison plus
   `manager-prompt.md homes the respawn sentence once (got '2', want '1')`.
   Every other anchor assertion still passed, including
   `manager-prompt.md homes the Respawn limits bullet once` and both
   `renders the … respawn limit` greps: that is precisely the gap the review
   identified, and the new count is the assertion that closes it.
2. **Must-fix 1 direction**: the architect Step 1 constraint reverted to the
   reviewed artifact-presence wording (and the Overview key sentence removed
   with it). Result: the golden comparison, `the architect routes instance 1
   on the design commit and the log line`, and `the architect keys the
   two-instance split on the design commit` failed; no other assertion did.
3. **The `, which` refinement**: only the Overview's `PDD design for
   {{branch}}` sentence deleted, Step 1's routing rule left intact. Result:
   the golden comparison plus `the architect keys the two-instance split on
   the design commit` failed while `the architect routes instance 1 on the
   design commit and the log line` passed — Step 1's leftover key alone does
   not satisfy the commit-key assertion, which is what the continuation is
   for.

## Gates after the fix

- `tests/run.sh` (the `make test` recipe; `make` is absent in this sandbox):
  `test-autonomous-pdd.sh` **761 tests, 0 failures**; `test-validate-skill.sh`
  31/0, `test-compute-diff.sh` 33/0, `test-run-review.sh` 87/0; the only
  failing suite remains `test-install.sh` (42/54, `make: command not found`,
  the recorded sandbox gap).
- `uvx ruff check`, `uvx ruff format --check`, `uvx mypy --python-version
  3.11` over `skills/autonomous-pdd/scripts`: clean (no Python changed).
- Fresh `gen_container_config.py` render with the golden argument set:
  byte-identical to `tests/skills/autonomous-pdd/fixtures/golden-run/`
  (`filecmp`: no differing, extra or missing entries).

No review file was edited; the change touches only the architect template,
the test suite, the architect fixture, and the plan/summary artifacts.
