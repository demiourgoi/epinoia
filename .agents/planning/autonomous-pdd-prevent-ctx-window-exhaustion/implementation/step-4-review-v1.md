# Step 4 review — respawn log trace + e2e assertions (round 1)

## What this change does

Design C5 rule 7 (the on-disk `## Respawn log` trace) is added to the respawn
protocol of both manager files, as rule 7 `**On-disk trace.**` in
`manager-prompt.md.tpl` (subsection retitled "rules 1-7") and as the same block
in `pdd-manager.toml.tpl` Step 3 plus one Step 3 constraint; Phase 1 / Step 2
also name the `pdd-architect` line the design commit carries. The hermetic
suite gains 13 assertions per manager file pinning rule 7, the e2e suite gains
the two `PDD_MAX_*` env assertions and a four-line `e2e: respawn trace` group,
and the two manager golden fixtures are regenerated.

## What I checked (evidence, not just the diff)

- **Design fidelity.** The rendered line format is exactly
  `- {agent_config} instance {ordinal} retired after {rounds} round(s)`; the
  ordinal is rule 1's (Step 1's in the agent file); the `{rounds}` value is the
  rounds that instance served; the section is below `## Project parameters`,
  committed with `git add -f {project_dir}`; the 1a→1b line is the design's
  literal `- pdd-architect instance 1 retired after 1 round(s)`; coder/reviewer
  lines ride the round's grammar commit; the final pair's two lines ride the
  first `PDD final review round {n}` commit; the resume cross-check is
  run total − logged retired rounds. Rules 1-2 are untouched, so the rule set
  still reads as one protocol.
- **Resume / crash ordering.** The line is appended *before* the fresh
  instance is spawned (enforced by a MUST in the agent file's Step 3), so the
  next ordinal counts it; rule 2's subtraction makes the replayed counter 0, so
  a resumed Manager cannot append the same retirement twice; a line appended
  and not yet committed is on disk as a dirty change, which rule 1 counts and
  Phase 0's dirty-tree rule keeps, so a crash between append and commit loses
  nothing. The rule-4 forced pair is closed the same way (a line is written even
  at count 0), so `run_total − logged` stays exact.
- **Fixtures.** I re-rendered `gen_container_config.py` with the "golden files"
  argument set into a scratch checkout: all seven files are byte-identical to
  `tests/skills/autonomous-pdd/fixtures/golden-run/`, with no extra or missing
  file. The two workflow mermaid blocks are byte-identical (1598 bytes of
  content, 1612 with the fences, as the notes say).
- **Hermetic assertions.** I extracted every `assert_file_grep` in the
  `manager respawn protocol` group and ran it against the fresh render: each of
  the 13 new per-file patterns matches exactly once in **both** manager files
  (the heading pattern only in the prompt, the rule-name loop adds
  `On-disk trace` in both), and all 13 match the pre-change render zero times.
  No two patterns overlap, so each can fail on its own edit.
- **Suite.** Ran the hermetic suite: `test-autonomous-pdd.sh: 836 tests,
  0 failures` (the notes' 810 → 836 and 49 → 75 numbers are consistent with
  12 explicit + 1 loop assertion per file).
- **e2e shell.** Both changed shell files pass `bash -n`; the new patterns are
  ERE-correct (the single-backslash `\{`/`\(` forms are fine) and the escapes
  in `LOG_FORMAT` really match the rendered text.
- **e2e can fail on pre-change text.** The scaffold's `summary.md` contains
  only `## Project parameters` and bullets, so `^## Respawn log$` and the three
  line patterns fail on the pre-change file (which exists, so this is not a
  missing-file failure); the env dump pre-change has no `PDD_MAX_*_PER_*` line.
  Both new env vars are asserted, and all three script invocations pass
  `--max-coding-rounds-per-coder 1 --max-review-rounds-per-reviewer 1`, so the
  launcher's drift guard cannot refuse the launch.
- **Implementation notes vs. the commit.** The heading move, the rule-name
  loop, the 13 assertions, the two regenerated fixtures, the three e2e
  invocations, the trace group placement, the header-comment change, the
  `bash -n` substitute and the recorded live-suite limitation (no Docker
  daemon, no `MISTRAL_API_KEY`, no live claim) all match the commit. Deviation
  5 is the exception (finding 2).

## Optional findings

1. **(optional) The live trace group cannot tell rule 4's fresh pair apart from
   earlier retirements** (`tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh:261-270`)
   - **What this is:** The new group asserts a `pdd-coder` line and a
     `pdd-reviewer-advanced` line by shape, on the stated ground that the final
     review's fresh pair makes them mandatory.
   - **Problem:** The suite launches with both respawn limits at 1, so rule 3
     already retires both configs long before the final loop: the coder after
     the first `PDD implementation step {m}` commit, the advanced reviewer
     after `design/detailed-design-review-v1.md` (with a step-review budget of
     1, `floor(1/2) = 0` basic rounds, so round 1 is advanced). Both patterns
     therefore match even if the Manager never writes rule 4's loop-start pair.
     Only the architect assertion pins a line that rule 3 cannot produce.
   - **Failing case:** a Manager that appends log lines only in the retirement
     path and never at the final-review loop start passes the whole live suite;
     the run's log ends with the step-loop retirements and nothing notices.
   - **Fix:** add one assertion that the pair's lines really ride the first
     final-review commit, which rule 7 already promises:
     `git -C "$E2E_CHECKOUT" show --unified=0 ':/^PDD final review round 1$' -- ".agents/planning/$E2E_BRANCH/summary.md" | grep -qE '^\+- pdd-(coder|reviewer-advanced) instance [0-9]+ retired after [0-9]+ round\(s\)$'`.
     Keep the four presence checks as they are.
   - **If we skip it:** the design's claim that the live run proves the
     final-review pair is written stays unproven; the gap is only visible by
     reading the prompt against the log.

2. **(optional) Step 4's deviation 5 records a live result the e2e cannot
   produce** (`implementation/plan.md:786-789`)
   - **What this is:** The note says "Both limits at 1 also retire the basic
     reviewer … so live runs will log `pdd-reviewer-basic` lines as well".
   - **Problem:** The e2e launches with `--max-impl-step-review-rounds 1`, and
     both manager files run "at most floor(1/2) basic rounds", i.e. none. No
     basic reviewer is ever delegated, so none can be retired or logged; a live
     `## Respawn log` from this suite will never hold a `pdd-reviewer-basic`
     line.
   - **Failing case:** the first person debugging a live run looks for a
     `pdd-reviewer-basic` line in the run's `summary.md` because the plan says
     it will be there, finds none, and spends a round deciding whether the
     trace or the basic reviewer is broken.
   - **Fix:** reword the deviation: the basic reviewer is retired at limit 1
     only when the step-review budget leaves it rounds
     (`floor(max_impl_step_review_rounds/2) >= 1`); with the e2e's budget of 1
     it has none, which is a second, independent reason the suite does not
     assert a basic line.
   - **If we skip it:** a false debugging lead on the first live run; no code
     or test effect.

Not checked: the live suite itself (this container has no Docker daemon and no
`MISTRAL_API_KEY`), so "the protocol fires in a real session" remains the e2e's
job; and I did not re-run the seven mutations recorded in the notes — I
verified assertion independence by matching each pattern against the fresh and
the pre-change render instead.

Verdict: Ship.
