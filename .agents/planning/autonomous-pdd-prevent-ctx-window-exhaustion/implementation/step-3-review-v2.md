# Step 3 review, round 2: Manager respawn protocol

Scope: `52d0462` ("PDD code review step 3 round 1") on top of `f88cbcc` —
the round-1 fix in `manager-prompt.md.tpl` and `agents/pdd-manager.toml.tpl`,
the two regenerated manager fixtures, the four new assertions, and the plan /
summary bookkeeping. Read against design C3, C5 rules 1-6 (plus rule 7's
design text), D4, the two Error Handling rows (interrupted round, budget
exhaustion), the plan's Working agreements and Step 3 notes, and the
connected code: the generator, `tests/skills/autonomous-pdd/lib.sh`, the
fixture/golden machinery, and the architect template that routes the two
instances.

## What this change does

Round 1 found that the resume rule ("finish the interrupted round, commit it
with that phase's message") still allowed a partial delegation 1a to be
committed as `PDD design for {branch}`, which is the key that means "both
architect instances are done". The fix moves the design-phase exception into
the general rule itself — prompt Phase 0 step 3 and the agent file's Step 1
MUST — deletes the restatement from Phase 1 / Step 2, makes the two diagram
limit labels edge-agnostic, adds two assertions per manager file, and
regenerates both manager fixtures.

## Round-1 must-fix: verified, not trusted

**Can a partial 1a still reach the design commit?** I walked all four
interruption points through both rendered files. No reading commits a
partial 1a, because the exception carries an unconditional timing clause —
"share the single `PDD design for {branch}` commit, **made only after 1b
returns**" — that is not limited to the interrupted-1a case:

- **Before 1a** (clean tree, no log line, no design commit): Phase 0 step 3
  does nothing; step 4 continues with the design phase; Phase 1 / Step 2 key
  on the missing commit *and* the missing `## Respawn log` line → instance 1
  → 1b → one design commit. Nothing is committed early.
- **Mid-1a** (dirty tree, no log line, no design commit): step 3's exception
  says the tree "stays uncommitted — re-delegate 1a", and the timing clause
  forbids the design message; Phase 1 routes to instance 1. Both files now
  agree, and the general rule no longer contradicts the specific one. This is
  the exact case round-1 finding 1 failed on; it is closed.
- **Between 1a and 1b** (dirty tree with 1a's artifacts plus the architect
  log line, no design commit): this is the case a bare "carve out only the
  interrupted 1a" fix would have missed, because the general rule still says
  "inspect, finish, then commit with that phase's message" and the tree
  *looks* consistent. The timing clause blocks the commit ("made only after
  1b returns"), Phase 1 names instance 2 and says Phase 0/Step 1
  "finishes 1b's work and commits it as the design commit", and "never
  commit between 1a and 1b" is untouched. Blocked in both files.
- **After 1b returns, commit not yet made** (dirty tree with the design, log
  line present): the general rule applies and the commit is now legal,
  because 1b returned. Correct.

**Does the exception contradict the protocol's own "every round is
committed" rule anywhere else?** No. I checked every commit statement in both
files: the prompt's opening "commit after every phase, review round, and
implementation step" (phases and *review* rounds), rule 5 (Handover), rule 6
(review-trail naming: design/step/final review rounds only), Phase 2 and
Phase 4/5, and the agent file's Step 3, Step 5, Step 8 constraints. Each one
scopes itself to a phase, an implementation step, or a review round; the
1a/1b delegations are neither, and the design phase's single commit is still
made (after 1b), so "every phase is committed" holds. Rule 3's
"commit its artifact first" fires only for configs that have a limit, and
rule 2 gives the architect no limit; rule 5 does not say *when* the phase
grammar commit happens, and Phase 1's "never commit between 1a and 1b" plus
the new timing clause fix the timing in the only place it is stated.

**Did deleting Phase 1's restatement lose information?** No — I diffed the
deleted sentence against what remains. It carried three facts, all still
present: "re-delegating 1a appends to it" (Phase 1's own "re-delegating it is
safe because honing appends Q/A pairs and research appends one file per
topic", plus the exception's "re-delegate 1a, which appends"); "the phase
still commits once, after 1b" (Phase 1's "Commit … once, after 1b returns"
and the exception's "made only after 1b returns"); "that instance's partial
work" (the exception's "stays uncommitted … never treat a partial 1a as a
finished design"). The pointer from rule 2 that the deletion could have
orphaned also still resolves: "Architect: no numeric counter … Phase 1
states the routing" / "Step 2 states the routing" both point at text that is
still there, so there is no dangling reference to where the design phase's
counter routing lives (the architect has no counter to rebase; rule 4 resets
only C and the advanced R).

**Are the two files still consistent?** Yes: rules 1-6 are the same content
apart from the designed pointer renames (`rule 2/3/4` ↔ `Step 1/3/6`,
`Phase 1` ↔ `Step 2`, `Phase 5` ↔ `Step 6`), the two exception paragraphs
match sentence for sentence apart from `(Phase 1)` / `(Step 2)` and
`Phase 0` / `Step 1's reconstruction`, and the cross-file references
(`Phase 1` in the prompt, `Step 2` in the agent file) point at the right
sections.

**Are the diagrams byte-identical?** Yes: I extracted the fenced blocks from
both templates and both fixtures — the two templates' blocks are identical,
the two fixtures' blocks are identical, and the rendered block equals the
template block with placeholders substituted. The new labels are present once
each in both files.

**Can the new assertions fail for their own reason?** Yes: each of the two
new patterns, and each of the four `marks a respawn point` patterns, matches
exactly one line in each rendered manager file (`grep -c` = 1 in both
fixtures), so none is satisfied by another line's text.

## Checks I ran

- Fixture fidelity: re-rendered both manager templates in memory with the
  documented "golden files" argument set (branch `feature/gen`, budgets
  4/3/2, `/deps/alpha,/deps/beta`, defaults 2/3) through
  `gen_container_config.render_template`; both match the checked-in fixtures
  byte for byte (18511 and 24230 bytes). No `{{...}}` left in any fixture, and
  the regenerated TOML parses.
- Assertion arithmetic: 22 assertions per manager file + 1 heading + 4
  explicit `4`/`1` limit assertions = 49 in the group, matching the notes'
  "45 → 49, suite 806 → 810".
- `tests/run.sh`: `test-autonomous-pdd.sh` **810 tests, 0 failures**;
  `test-validate-skill.sh` 31/0, `test-compute-diff.sh` 33/0,
  `test-run-review.sh` 87/0; `tests/test-install.sh` 42/54 (rc=127, the
  recorded missing-`make` sandbox gap, unchanged). `git status --porcelain`
  is clean before and after.
- Bookkeeping: the plan's Step 3 notes, summary.md's step-3 judgement calls
  and the `## Open findings` closure for `design/detailed-design-review-v4.md`
  all match the files; nothing claims work that is not there. The design's
  Error Handling row still carries only the general "commit with that phase's
  grammar" wording, which the summary records as a deliberate no-edit — and
  C5 rule 2 already makes that commit the "both instances done" key, so the
  protocol stays internally consistent without a design edit.

## Findings

### Nice to have (optional)

1. **The new assertions pin the exception's wording, not its home**
   (`tests/skills/autonomous-pdd/test-autonomous-pdd.sh:1176-1185`)
   - **What this is:** the two assertions the round-1 fix added; each greps a
     rendered manager file for a phrase of the new exception sentence.
   - **Problem:** they pass wherever that sentence sits. Round 1's finding was
     a placement bug — the exception existed only in the design-phase text
     while the general resume rule stayed unconditional. An edit that moves
     the same sentence back under the design phase and restores Phase 0 step 3
     / the Step 1 MUST to its unconditional form keeps both patterns matching
     one line each, keeps the regenerated fixtures identical, leaves the
     mermaid untouched, and leaves the suite green. No other assertion pins
     Phase 0 step 3 or the Step 1 MUST text (I grepped the whole suite for
     "discard", "that phase" and "exception").
   - **Fix:** two lines, using the `assert_line_after` helper that
     `tests/skills/autonomous-pdd/lib.sh` already provides: in the per-file
     loop, assert that `'is the exception: delegations 1a and 1b share the
     single'` comes before the design-phase heading — `'^### 1\. Design
     phase$'` for the prompt, `'^### 2\. Run the design phase$'` for the agent
     file. The rendered text does not change, so no fixture regeneration is
     needed.
   - **If we skip it:** the suite protects the sentence, not the ordering fix
     it was added for, so the exact round-1 regression can come back green.
   - **Concrete failing case:** a later template edit (for example a Step 4
     regeneration pass) lifts "The design phase is the exception: …" out of
     Phase 0 step 3 back under `### 1. Design phase` and reduces step 3 to
     "…then commit with that phase's message. Never discard them." The suite
     stays green, yet a mid-1a resume commits `PDD design for feature/x` with
     only honing and research, Phase 1's first routing key then reads "both
     instances are done", and 1b — the detailed design — never runs.

## Not checked

- Live Vibe `agents_spawn` fresh-context behaviour and the `--e2e` suite (the
  standing caveat in `summary.md`); this round is hermetic text only.
- Mutation runs were not re-executed: I verified each pattern's uniqueness and
  placement by matching it against the rendered files rather than by mutating
  a template and running the suite.

Verdict: Ship.
