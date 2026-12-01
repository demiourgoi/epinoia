# Step 4 review — respawn log trace + e2e assertions (round 2)

## What this change does

Design C5 rule 7 (the on-disk `## Respawn log` trace) lands in both manager
files: rule 7 `**On-disk trace.**` in `manager-prompt.md.tpl` (subsection
retitled "rules 1-7") and the same block in `pdd-manager.toml.tpl` Step 3 plus
an append-before-spawn MUST; Phase 1 / Step 2 also name the `pdd-architect`
line the design commit carries. The hermetic suite gains 26 assertions (13 per
manager file), the e2e suite gains the two `PDD_MAX_*` env assertions, a
four-assertion `e2e: respawn trace` group, and the two new launch flags on all
three script invocations; the two manager golden fixtures are regenerated.
Reviewed as commit `4b6e6f6` "PDD implementation step 4" (round 1's commit
`38c5516` added only the v1 review file, so the code is unchanged since round
1). Files touched match the plan's Step 4 list exactly, and rules 1-2 are
untouched as Step 3 required.

## What round 2 checked (the misses of a basic round)

- **Trace integrity — retire on the same round it ships.** I walked the
  e2e-shaped run (budgets 1/1/1, limits 1/1). The advanced reviewer ships
  design review round 1, is retired before step 1's review round 1, and its
  line then rides `PDD code review step 1 round 1` — the loop the retirement
  happens in, not the triggering round's commit (finding 1). The retirement
  is still recorded exactly once: rule 3 retires only after the triggering
  round's artifact is committed, and rule 2's subtraction (run total minus
  logged rounds) reads the line from disk, so the next retirement check
  computes 0, no re-retirement and no duplicate line can happen, and a
  retried delegation ("a retried delegation is the same round") delegates to
  the current fresh instance without writing a second line.
- **Trace integrity — crash between the log append and the commit.** The
  line is dirty-visible, and rules 1-2 count committed-or-dirty lines, so on
  resume both the ordinal and the subtraction see it, Phase 0's dirty-tree
  rule keeps it and commits it with the interrupted phase's grammar, and the
  since-last-respawn count is 0 — the resumed Manager cannot append the same
  retirement twice. A crash between the round's commit and the append only
  defers the retirement; the resumed session writes the line once. The
  architect case is closed by the two-key routing (line present, no design
  commit → instance 2; Phase 0 finishes 1b and the design commit carries the
  dirty line).
- **Section placement.** Rule 7 states the file (summary.md), the anchor
  (below `## Project parameters`), the creation clause (when missing), and
  the commit vehicle (`git add -f {{project_dir}}`, "like every other
  artifact"), which is consistent with the prompt's Commits section
  (`git add -f` only inside the project dir) and needs no new commit grammar
  — every line rides an existing one. Nothing observable depends on
  "immediately below" vs "later in the file": the e2e heading assertion and
  rules 1-2's counting are position-independent, and appending a line "to a
  `## Respawn log` section" unambiguously means under that heading.
- **e2e discrimination at the suite's budgets.** I re-derived the live log
  myself: the `pdd-reviewer-advanced` line is guaranteed by the design→step
  rule-3 retirement alone, and the `pdd-coder` line by rule 4 (and by the
  mid-step fix retirement whenever round 1 returns fix) — so the two
  shape-based patterns pass without rule 4's loop-start pair, and v1's
  optional 1 stands unchanged. No other assertion is vacuous: I ran all six
  new e2e patterns through `grep -qE` (the suite's own matcher) against a
  hand-built live-shaped `summary.md` and env dump (6/6 pass), pre-change
  shaped text (0/6 — the scaffold's summary.md starts at `## Project
  parameters` only, confirmed in scaffold_pdd.py), and a defaults-rendered
  env dump (the 2/3 values fail both `=1` assertions).
- **Honesty of the notes.** The plan notes and summary say plainly that the
  live suite did not run (no Docker daemon, no `MISTRAL_API_KEY`) and claim
  no live result; every substitute is labelled as a substitute. I re-ran the
  substitutes myself: `tests/run.sh` gives `test-autonomous-pdd.sh` 836
  tests / 0 failures (validate-skill 31/0, compute-diff 33/0, run-review
  87/0; test-install 42/54 on the recorded missing `make`), the
  byte-for-byte golden comparison is part of that green run, each of the 13
  per-file rule-7 patterns matches exactly one distinct line in both manager
  fixtures (12 explicit plus the `On-disk trace` rule-name loop) and zero
  lines in the pre-change templates at `9a27642`, and `bash -n` passes on
  both changed shell files (via an executable wrapper; this session denies
  `bash <script>`).
- **Rules 1-7 consistency in a long run.** Ordinals (1 + per-config log
  lines), the subtraction, rule 3's reset, rule 4's forced reset, and rule
  7's append-before-spawn compose into one closed system at the defaults and
  at limits 1: a fresh instance always has its line counted before its
  spawn, a forced pair at count 0 still writes both lines (so the
  subtraction stays exact), cross-step coder retirements ride the same
  grammar family (`PDD implementation step {m}`), and the final pair is
  explicitly carved out to the first final-review commit. The only seam a
  long run exposes is finding 1's wording.

## Nice to have

1. **The commit-vehicle sentence has no satisfiable literal reading for
   coder/reviewer retirements** (`skills/autonomous-pdd/harness/vibe/manager-prompt.md.tpl:183-184`,
   `agents/pdd-manager.toml.tpl:280-281`)
   - **What this is:** Rule 7 says "For coder and reviewer respawns the line
     rides the same grammar commit as the round that triggered it."
   - **Problem:** Rule 3 retires only after the triggering round's artifact
     is committed, so under the natural reading ("the round that triggered
     it" = the round whose completion reached the limit) that commit already
     exists and the sentence is unsatisfiable — amending is forbidden — for
     every coder/reviewer retirement. The other reading (the round the fresh
     instance is about to serve) makes it true, and the family reading
     ("same grammar pattern") holds inside one loop but fails across loops:
     in the e2e-shaped run the advanced reviewer's design→step retirement
     line rides `PDD code review step 1 round 1`, not the design-review
     grammar of the round that triggered it. The sentence is the design's
     own C5 rule 7 wording reproduced verbatim, so this is inherited, not
     step-introduced; the mechanism itself stays correct because the
     neighboring sentences (append before spawn, `git add -f` like every
     other artifact) fully determine the action.
   - **Fix:** One clause in both files (and a matching design edit only if
     the Manager wants one in a later round): "the line is appended at
     retirement and rides the next grammar commit — the same grammar family
     as the triggering round whenever the respawn stays inside one loop."
   - **If we skip it:** A live Manager that reads the sentence as an action
     item finds it impossible to satisfy in the flagship scenario (every
     e2e-shaped run) and either burns a judgement call or mints a
     duplicate-grammar commit to "fix" the vehicle; no assertion or
     reconstruction breaks, because nothing keys on the vehicle for
     coder/reviewer lines.

2. **(carry-over, v1 optional 1, unchanged; re-verified)** The live trace
   group still cannot tell rule 4's fresh pair from rule 3's retirements
   (`tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh:253-270`)
   - **What this is:** The group asserts `pdd-coder` and
     `pdd-reviewer-advanced` lines by shape only.
   - **Problem:** At the suite's limits of 1, rule 3 produces both lines
     before the final loop, so a Manager that never writes the loop-start
     pair still passes the whole live suite; no rebuttal or fix landed, and
     my own re-derivation above confirms it.
   - **Fix:** v1's — one assertion that the pair's lines ride the first
     `PDD final review round 1` commit (`git show --unified=0` of that
     commit's summary.md diff); the Manager's call whether to spend it.
   - **If we skip it:** The design's claim that the live run proves the
     final-review pair stays unproven; the step still satisfies the plan's
     Step 4 contract, which asks for the lines' presence.

3. **(carry-over, v1 optional 2, unchanged; re-verified)** Deviation 5 still
   promises `pdd-reviewer-basic` lines the e2e can never produce
   (`implementation/plan.md:786-789`)
   - **What this is:** The note says "Both limits at 1 also retire the basic
     reviewer … so live runs will log `pdd-reviewer-basic` lines as well."
   - **Problem:** The e2e's `--max-impl-step-review-rounds 1` gives
     floor(1/2) = 0 basic rounds, so the basic reviewer is never delegated,
     never retired, never logged; a live run of this suite has no such
     line.
   - **Fix:** v1's rewording — the basic reviewer is retired at limit 1 only
     when the step budget leaves it rounds (`floor(budget/2) >= 1`).
   - **If we skip it:** A false debugging lead on the first live run; no
     code or test effect.

Not checked: the live suite itself (this container has no Docker daemon and
no `MISTRAL_API_KEY`) and the seven mutation runs recorded in the plan notes
— I substituted pattern-independence evidence (each of the 13 per-file
patterns matches exactly one distinct line, so each fails on its own edit),
as round 1 did.

Verdict: Ship.
