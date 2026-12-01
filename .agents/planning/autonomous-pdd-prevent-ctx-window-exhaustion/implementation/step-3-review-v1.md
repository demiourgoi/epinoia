# Step 3 review, round 1: Manager respawn protocol

Scope: `git show HEAD` ("PDD implementation step 3") — `manager-prompt.md.tpl`,
`agents/pdd-manager.toml.tpl`, the two regenerated manager golden fixtures, the
new `manager respawn protocol` group in `test-autonomous-pdd.sh`, and the plan
and summary bookkeeping. Read against design C3, C5 rules 1-6, D4, the plan's
Working agreements and Steps 1-3 notes, and the connected code (generator,
`run_config.py`, the other five rendered agent files, the existing hermetic
groups).

## What this change does

It writes the deterministic instance-respawn protocol (rules 1-6: naming and
ordinals, counters with the run-total-minus-log subtraction, retirement, the
fresh final-review pair, handover, review-trail naming) into the Manager prompt
as one subsection and into the Manager agent file in the named step homes. It
splits the design phase into delegations 1a/1b with one `PDD design for
{branch}` commit after 1b, adds the Phase 6 "re-read design and plan from disk
before `## PR summary`" rule to both files, annotates the workflow diagram with
the respawn points (byte-identical in both files), regenerates the two manager
golden fixtures, and adds a 45-assertion hermetic group that pins the rendered
text.

## Checks I ran

- Mermaid diagrams: extracted the fenced block from both templates and both
  fixtures; the two template blocks are byte-identical, and so are the two
  fixture blocks.
- Fixture fidelity: re-rendered all seven rendered files in memory with the
  "golden files" argument set (branch `feature/gen`, budgets 4/3/2,
  `/deps/alpha,/deps/beta`, defaults 2/3) through
  `gen_container_config.render_template`; all seven match the fixtures byte for
  byte, and no fixture contains a leftover `{{...}}`. The commit changes only
  `manager-prompt.md` and `agents/pdd-manager.toml` under the fixtures; the
  other five are unchanged from `HEAD~1`.
- New assertions: the group contains 45 assertion executions (1 heading,
  12 rule names, 4 ordinal/subtraction, 4 default limits, 6 split, 2 fresh
  coder, 4 re-read, 8 mermaid, 4 explicit `4`/`1` limits), matching the notes'
  "45 assertions, suite 761 → 806". Each new ERE matches exactly one line in
  each rendered manager file, so each can fail for its own reason; the explicit
  `4`/`1` assertions match the retirement rule and not the Basic-context
  `- Respawn limits:` bullet (checked on an explicit 4/1 render).
- No Step 2 regression: in all six rendered files the nine handover items, the
  `respawn the coder after` sentence and the `- Respawn limits:` bullet still
  count 1 (the new diagram labels and numbered rules do not trip those counts).
- Cross-file consistency: rules 1-6 are the same text in both files apart from
  pointer renames (`rule 2/3/4` vs `Step 1/3/6`, `Phase 1` vs `Step 2`,
  `Phase 0` vs `Step 1's reconstruction`), and rule names are shared verbatim.
- Implementation notes vs commit: the stated homes (prompt subsection, agent
  Steps 1-6), the diagram changes, the fixture argument set, the 45-assertion
  arithmetic and the mutation arithmetic (9+2+1+1 = 13; 6+1+1 = 8) all match
  what is in the files.
- Executability of the rules themselves: each counter names its commit or file
  (`PDD implementation step {m}` commits plus step/final rebuttal files; review
  files split by the `floor(n/2)` rule), rule 1 names the ordinal source (the
  `## Respawn log` lines per config), rule 3 names the trigger (before each
  delegation), rule 1/5 name the handover reading list, and rule 6 names the
  review stems and the three commit messages. The Phase 6 re-read rule names the
  two files, says "from disk", and says "before writing `## PR summary`". Rule 7
  is deliberately still absent (plan order: Step 4); rules 1-2 already reference
  the log it will define, which is disclosed in the notes and must stay as is.

## Findings

### Must fix

1. **A dirty tree from an interrupted 1a is still told to be committed as the
   design commit** (`skills/autonomous-pdd/harness/vibe/manager-prompt.md.tpl:178-181`
   vs `:193-205`; `skills/autonomous-pdd/harness/vibe/agents/pdd-manager.toml.tpl:203-205`
   vs `:220-230`, `:242-243`)
   - **What this is:** the resume path for a session that was killed while a
     subagent was working. Phase 0 step 3 / Step 1 tell the Manager to finish
     the interrupted round and commit it "with that phase's message". Phase 1 /
     Step 2 (the new text) say the design phase commits exactly once, after
     delegation 1b, and route on that commit.
   - **Problem:** for an interruption during delegation 1a the interrupted round
     *is* 1a, and the design phase's message is `PDD design for {branch}` — the
     one commit that Phase 1 forbids before 1b and that its own routing reads as
     "both instances are done". The general rule sits in Phase 0 / Step 1, which
     is declared "always first", so it is executed before the specific rule is
     reached. In the agent file this is not just ordering: Step 1 has a MUST to
     "finish and commit an interrupted round or step" and Step 2 has a MUST NOT
     to commit between 1a and 1b, and both cannot hold for a mid-1a tree. The
     step's Implementation notes (deviation 2) say this collision is resolved;
     only the Phase 1/Step 2 half of it is. This is the failure design review
     round 2 finding 5 was about, re-opened as a contradiction rather than a
     missing sentence.
   - **Fix:** put the exception where the general rule lives, one clause per
     file. Prompt Phase 0 step 3: "…then commit with that phase's message —
     except the design phase's delegations 1a/1b, whose partial work is
     committed once, with the design commit after 1b returns (Phase 1)". Agent
     Step 1 constraint: "You MUST finish an interrupted round or step and commit
     it with the phase's message; for the design phase, delegations 1a and 1b
     share the single design commit after 1b (Step 2)". Keep the phrase "once,
     after 1b returns" intact so the existing assertion and the golden fixtures
     stay meaningful, then regenerate both manager fixtures and re-run the
     suite.
   - **If we skip it:** the resume path can skip the detailed design entirely
     and record the phase as done, and the agent file keeps two contradictory
     MUSTs that a literal executor cannot satisfy.
   - **Concrete failing case:** a session dies after 1a has written
     `idea-honing.md` and `research/*.md` (no `## Respawn log` line, no design
     commit). On resume Phase 0 step 3 sees a dirty tree, "finishes" 1a and
     commits `PDD design for feature/x` with the honing and research files.
     Phase 1's first routing key now says both architect instances are done, so
     1b (the detailed design) never runs, Phase 2 delegates a design review of a
     `design/detailed-design.md` that does not exist, and `summary.md` records a
     completed design phase.

### Nice to have (optional)

2. **The diagram ties the retirement check to one edge, rule 3 applies it before
   every delegation** (`manager-prompt.md.tpl:69,74`;
   `agents/pdd-manager.toml.tpl:119,124`; rule 3 at `manager-prompt.md.tpl:130-141`
   and agent Step 3 "Retirement")
   - **What this is:** the two respawn annotations in the workflow diagram. The
     coder check is drawn only on the `ST1 -> C1` (step start) edge, and "retire
     the basic instance at N" is drawn on the `BAV -> AR2` (basic budget done)
     edge.
   - **Problem:** rule 3 retires "before each delegation" in every loop, which
     includes coder fix rounds (`CF`, `CF2`, `CFX`) and every basic-round
     delegation inside a step. A Manager that follows the picture instead of the
     rule text retires one or more rounds late, so the fresh instance starts
     later than the limit promises. `AR2`/`AAV` carry no annotation at all.
   - **Fix:** phrase the labels so they do not name a single edge, e.g. "before
     each coder delegation: retire at N" and "before each review: retire at N",
     keep the two diagrams byte-identical, and update the four
     `marks a respawn point` patterns in the same commit if the phrasing moves.
   - **If we skip it:** nothing breaks structurally (the log and counters still
     reconstruct), but the picture and the rule disagree on where a limit is
     enforced.
   - **Concrete failing case:** with `--max-impl-step-review-rounds 4` (two
     basic rounds per step) and the default reviewer limit 3, step 2's second
     basic round must be served by a fresh instance (count is already 3). A
     diagram-following Manager serves it on instance 1 (its fourth round) and
     retires only when the basic loop ends.

3. **The design-review-4 open nice-to-have is recorded as closed in the step
   notes but still open in `summary.md`** (`.agents/planning/autonomous-pdd-prevent-ctx-window-exhaustion/summary.md:293`
   vs `## Judgement calls (implementation step 3)`)
   - **What this is:** the bookkeeping status of `design/detailed-design-review-v4.md`
     nice-to-have 1 (C3 naming only some of the agent file's homes).
   - **Problem:** the step notes say it is closed by placement (split in Step 2,
     fresh pair in Step 6, both pinned by the new assertions), but the canonical
     `## Open findings` entry still ends "To be resolved during implementation
     step 3", so the list a final reviewer reads still shows it pending.
   - **Fix:** replace that tail with one line recording the resolution
     (resolved in step 3 by placement; pinned by the manager respawn protocol
     assertions). Planning file only.
   - **If we skip it:** the final review re-opens an item that is already closed
     and asks for design text that the design itself called illustrative.
   - **Concrete failing case:** a final reviewer working from `## Open findings`
     files a must-fix against design C3 for a sentence the step already resolved
     by placement, costing a fix round on a closed item.

## Not checked

- Live Vibe `agents_spawn` fresh-context behaviour and the e2e suite (the
  standing caveat in `summary.md`); this round is hermetic text only.
- I did not execute `tests/run.sh`: fixture fidelity and every new pattern were
  verified by re-rendering the seven files in memory and matching the patterns
  against the rendered text, not by running the suite or replaying the notes'
  mutation runs.

Verdict: fix 1
