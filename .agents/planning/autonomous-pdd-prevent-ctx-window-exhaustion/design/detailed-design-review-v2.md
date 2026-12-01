# Design review round 2 — `design/detailed-design.md` (as revised after round 1)

**Reviewed change:** the revised
`{project_dir}/design/detailed-design.md`; the previous revision is archived
verbatim as `{project_dir}/design/detailed-design-r1.md`, so this round
reviews the delta (current) − (r1), re-reading the whole document for
consistency. The design describes the change to `skills/autonomous-pdd/`
that prevents subagent context-window exhaustion: two
`max_*_rounds_per_*` parameters, a two-instance Architect split, scheduled
coder/reviewer respawns with an on-disk trace, and artifact-based handover.
Files it proposes to touch: `scripts/{scaffold_pdd,gen_container_config,
launch_container,run_config}.py`, `harness/vibe/manager-prompt.md.tpl`,
`harness/vibe/agents/*.tpl`, `SKILL.md`, `README.md`,
`.agents/summary/{interfaces,data_models}.md`; deliberately unchanged:
`config.toml.tpl`, `create_project.py`, `run_manager.py`, `verdict.py`, the
commit grammar. Every template, script, and test claim below was verified
against the checked-out code, not only against the document.

**Round-1 rebuttal verification** (`design/detailed-design-review-v1-rebuttal.md`,
read in full). All four must-fix fixes and all four nice-to-have fixes are
really in the document and are consistent with the code:

- **Finding 1 (placeholder/read-list distribution) — fixed and verified.**
  C3 and the Testing Strategy now name the same six rendered files
  (`manager-prompt.md` + five agent files), each carrying both new
  placeholders and the D4 list. The parenthetical claim about today's state
  is accurate: a search of the templates shows only `manager-prompt.md.tpl`,
  `pdd-manager.toml.tpl`, and `pdd-reviewer.toml.tpl` render `{{max_*}}`
  budgets today; `pdd-architect.toml.tpl` and `pdd-coder.toml.tpl` have none.
  `manager-prompt.md.tpl` really has a "## Basic context" with a
  "Review budgets:" line to extend, so the C3 manager bullets are
  implementable. One leftover of this class remains (finding 4 below).
- **Finding 2 (coder counter stems) — fixed and verified.** C now names its
  stems (`implementation/step-{m}-review-v{n}.md`, `summary-review-v{n}.md`)
  and excludes `design/detailed-design-review-v*.md` outright, so the
  round-1 concrete case (design fix + step commit + step fix → C = 2)
  reconstructs as claimed. The defects that remain are different aspects of
  the same counter — which fix-round *events* count (finding 1 below) and
  how the count maps to the reset counter (finding 2 below) — not repeats of
  the stems question the rebuttal answered.
- **Finding 3 (no on-disk trace) — fixed for coder and reviewer respawns,
  verified against the commit grammar.** Rule 7 rides existing grammar
  commits only (no new commit type), the hermetic group pins the rule in the
  rendered manager prompt and agent, and the e2e assertion targets the
  mandatory final-review fresh pair, which is sound: with both limits at 1
  the pair is unconditional. The part that still fails is the architect
  split — finding 3 below.
- **Finding 4 (R5's PR-summary clause) — fixed and verified.** The C3
  phase-6 bullet matches the real template (the rendered prompt has
  "### 6. Closing summary" and appends `## PR summary` to summary.md), so
  the rule is implementable from the design alone, and Appendix D's
  coverage claim for R5's second clause is now accurate.
- **Nice-to-haves 5-8 — all fixed and verified:** the golden-fixture recipe
  now names the exact argument set of the real "golden files" test group
  (branch `feature/gen`, budgets 4/3/2,
  `--read-only-mount-paths /deps/alpha,/deps/beta` — verified in
  `test-autonomous-pdd.sh`); the architect split keys on the
  `PDD design for {branch}` commit (verbatim in the rendered grammar);
  ordinals derive from a never-reset run total; and the two-direction
  `render_template` statement now matches the code (exit 3 only when a
  template uses a placeholder missing from `values`; the opposite direction
  renders silently and is caught by the rendered-content assertions and the
  byte-for-byte golden comparison).

**Compliance check (rough idea + clarification record):** unchanged from
round 1 and re-verified. All ten question/answer pairs are consolidated as
R1-R12 with none dropped; the parameter names, defaults, validation, and
threading table match `rough-idea.md`, `idea-honing.md`, and the code. The
standalone rule still holds: the only absolute path in the document is the
generic in-container project-dir pattern on line 8 (unchanged from r1), and
no link to this run's planning files exists. The three mermaid diagrams are
present, the byte-identical manager-mermaid assertion is real
(`test-autonomous-pdd.sh:938-954`), every commit message the design quotes
exists verbatim in the rendered prompt's grammar, and the e2e suite really
launches with budgets of 1 and dumps `^PDD_` env.

**What this change does:** the revision makes the respawn protocol
observable (a `## Respawn log` in summary.md committed with the round's
grammar commit, plus a live assertion on the mandatory final-review pair),
distributes the D4 handover list and both new placeholders to every rendered
file, closes the coder counter's file stems, and keys the architect split
and instance ordinals on state reconstructable from git. The remaining
defects are in the counter *event* definitions and the split's observability,
not in the plumbing, which now matches the code end to end.

## Must fix

1. **The coder counter's fix-round event is not closed: a budget-exhausted
   final round and a judgment-fallback round each break one reading of the
   same sentence** (`design/detailed-design.md`, C5 rule 2, coder bullet,
   lines 312-320; Error Handling row, line 468)
   - **What this is:** C is "+1 for each `PDD implementation step {m}`
     commit (one coder delegation), plus +1 for each round whose review file
     is `implementation/step-{m}-review-v{n}.md` **or** `summary-review-v{n}.md`
     and whose `verdict.py` result is `fix` (the fix+rebuttal coder
     delegation)."
   - **Problem:** the main clause counts fix *verdicts*; the parenthetical
     equates each with a coder *delegation*. The existing Manager prompt
     (unchanged by this design) issues no fix+rebuttal delegation for the
     last round of a loop that exhausts its budget on a fix verdict — the
     workflow routes "budget done" straight to the next step, and the phase
     text says exhausted budgets record open findings and move on. So at
     exhaustion a fix verdict exists with no delegation: counting it
     inflates C by one per exhausted loop (the Error Handling row's "the
     respawn counter is unaffected" is true only under the delegation
     reading), and skipping it is what the parenthetical promises but the
     main clause denies. The judgment fallback breaks the main clause in the
     opposite direction: `verdict.py` exit 1 yields no result, the fallback
     decides fix, and the fix+rebuttal delegation runs — a round served that
     the literal rule never counts, so C can exceed the limit.
   - **Concrete failing case:** per-step budget 5, limit 2, all five rounds
     of step 3 return fix and the budget exhausts. Coder delegations actually
     served: implement + 4 fixes = 5 (instance 1 two rounds, instance 2 two,
     instance 3 one). Rule 2's disk count = 1 step commit + 5 fix verdicts =
     6, so a resumed Manager retires the coder one delegation early and the
     log then records "retired after 2 round(s)" for an instance that served
     one; the summed log rounds (6) no longer match the five coder
     delegations a human counts in the git history. For the fallback: round
     2 of a step has no parseable verdict, the fallback sends the coder a
     fix round, and the literal rule never increments C for it, so with
     limit 2 one coder instance can serve three or more rounds.
   - **Fix:** define the fix-round event by the delegation's artifact, which
     is 1:1 with delegations and reconstructable: C is +1 per
     `PDD implementation step {m}` commit plus +1 per existing
     `implementation/step-{m}-review-v{n}-rebuttal.md` /
     `summary-review-v{n}-rebuttal.md` (committed or in the working tree).
     Every fix+rebuttal delegation writes exactly one such rebuttal —
     manager-prompt phases 4-5 and the coder template step 2 require it
     also for rejected findings — an exhausted final round writes none, a
     fallback-fix writes one, and a failed delegation writes none, matching
     the "failed/empty delegation does not increment" guardrail.
   - **If we skip it:** two implementers read the same sentence two ways,
     the rendered prompt bakes in one, and a resumed session re-derives the
     other, so respawn points move between sessions — the exact drift the
     artifact-backed counters exist to prevent; in the fallback case the
     context bound this change promises is exceeded.

2. **Rule 2 reconstructs run totals, but rules 3-4 reset a since-last-respawn
   counter; the design never says how resume derives the reset value**
   (`design/detailed-design.md`, C5 rules 1-3 and 7, lines 300-339 and
   360-369; Error Handling row, line 470)
   - **What this is:** rule 1 distinguishes `run_total` (never resets; feeds
     the ordinal) from "the since-last-respawn counter (rule 3)" (reset at
     every retirement; compared against the limit). Rule 2's reconstruction
     counts events over the whole run — all step commits and fix verdicts,
     all authored review files — which yields the run total.
   - **Problem:** the counter rule 3 resets and compares to the limit is not
     the number rule 2 reconstructs. Rule 2 is titled "Counters" and defines
     C's and R's increments, so an implementer renders "count the events,
     compare to the limit" — correct only before the first respawn. After
     any retirement the raw count exceeds the since-last value by the
     retired instances' rounds, and the design never states the subtraction.
     Rule 7's "cross-checks the log against the counters reconstructed per
     rule 2" compares per-instance since-last log lines against a run total,
     which only composes once the subtraction is written down.
   - **Concrete failing case:** limit 2; step 1 = implement (instance 1,
     round 1) → review 1 fix → fix delegation (instance 1, round 2) →
     review 2 ships; the retirement happens at the step-2 boundary (logged
     "pdd-coder instance 1 retired after 2 round(s)"), instance 2 implements
     step 2 and the step commit lands. Interruption; resume before step 2's
     review. Rule 2's count = 2 step commits + 1 fix verdict = 3, but the
     true since-last value is 1 (instance 2 served step 2's implement). The
     resumed Manager comparing 3 ≥ 2 retires instance 2 one round early and
     spawns ordinal 1 + floor(3/2) = 2 — the ordinal of the instance it just
     retired. The uninterrupted session continues instance 2. The Error
     Handling row's claim "the respawn decision after resume is the same as
     before the interruption" is false as written.
   - **Fix:** one sentence in rule 2: "Rule 2's counts are per-run totals;
     the since-last-respawn value the retirement check uses = run_total −
     the rounds recorded for retired instances of that config in the
     `## Respawn log` (rule 7), so the log is part of the counter state on
     resume."
   - **If we skip it:** every resume after any respawn makes a different
     retirement decision than the uninterrupted run, produces colliding
     ordinals, and records spurious log mismatches as judgement calls —
     R10's reconstruction property fails in every multi-instance run.

3. **The architect 1a→1b split leaves no on-disk trace, and rule 7 neither
   includes it (its line format has no defined `{rounds}` for the architect)
   nor excludes it — R1 is unauditable and a live run that skips the split
   passes every test** (`design/detailed-design.md`, C5 rules 2 and 7,
   lines 327-334 and 360-369; C3 line 240-243; Testing Strategy e2e
   respawn-trace assertion, lines 563-570)
   - **What this is:** R1's split is mandatory in every run: two
     fresh-context `pdd-architect` instances (preparation, then
     design/rebuttals/plan). The design keeps phase 1's single
     `PDD design for {branch}` commit for both delegations' artifacts, and
     rule 7's log line is `- {agent_config} instance {ordinal} retired
     after {rounds} round(s)` — a format needing a rounds count, which is
     undefined for the architect ("no counter").
   - **Problem:** both instances' work lands in one commit, so the git
     history cannot show two delegations. Rule 7 says "at every
     retirement/respawn" (and C5's intro says "rule 7 makes every respawn
     observable"), which on its face includes the 1a→1b transition — but
     the format cannot express it, so the implementer must either invent a
     rounds value or silently exclude the architect; the e2e assertion pins
     only the final-review pair. Either way, a run that collapses 1a+1b into
     one architect delegation — the longest single context in the run,
     exactly what R1 exists to prevent — is indistinguishable on disk from
     a compliant one.
   - **Concrete failing case:** the live e2e run: the Manager's session
     ignores the 1a/1b split and drives one `pdd-architect` context through
     codebase summary, idea honing, research, design, and the plan. The
     artifacts, the commit grammar, the verdicts, `export.json`, and a
     respawn log naming the final pair are all identical to a compliant
     run; every hermetic assertion (rendered text) and every e2e assertion
     passes. A human auditing the run afterwards cannot tell whether R1
     happened.
   - **Fix:** one rule-7 sentence plus one e2e name: the architect's
     1a→1b transition is logged like any other respawn, one round = one
     delegation (e.g. `- pdd-architect instance 1 retired after 1 round(s)`),
     appended at the 1a→1b boundary and committed with the
     `PDD design for {branch}` commit; add `pdd-architect` to the names the
     e2e respawn-trace assertion requires (the split is unconditional, so
     the line is deterministic in every live run).
   - **If we skip it:** one of the rough idea's four bullets stays enforced
     only by rendered text with no behavioral trace — the same gap round-1
     finding 3 closed for coder/reviewer respawns — and a prompt regression
     that drops the split ships green.

## Should fix

4. **The hermetic assertion expects the architect file's two-instance note
   to be "keyed on the `PDD design for {branch}` commit", but C3's architect
   bullet never puts the commit key in the architect template**
   (`design/detailed-design.md`, C3 architect bullet, lines 249-256, vs
   Testing Strategy hermetic generator group, lines 511-513)
   - **What this is:** C3's architect bullet says the Overview/Step-1 note
     covers "the Manager spawns two instances (preparation, then
     design/rebuttals/plan)" and "each instance must first reconstruct the
     phase from `summary.md` + `git log`". The commit key lives in C5 rule 2
     (Manager-side logic). The hermetic assertion says "the architect file
     contains the two-instance note keyed on the `PDD design for {branch}`
     commit."
   - **Problem:** the assertion is stronger than the component description
     — the same class as round-1 finding 1. An implementer who writes the
     architect template per C3 (no commit key in the file) and the test per
     the Testing Strategy gets a red grep, then must guess whether the
     design wanted the key in the architect file or the assertion
     overstated it.
   - **Concrete failing case:** the rendered `pdd-architect.toml` says
     "the Manager spawns two instances; reconstruct the phase from
     summary.md + git log" and never renders the string `PDD design for`;
     the new assertion greps the agent file for the commit-keyed note and
     fails against a C3-faithful template.
   - **Fix:** one clause, either side: C3's architect bullet adds "—
     instance 2's preparation is complete once the `PDD design for {branch}`
     commit exists" (also genuinely useful to a fresh architect instance
     deciding where it is), or the assertion reads "the two-instance note"
     without the key.
   - **If we skip it:** one confusing red test during the implementation
     step, or a vacuous assertion that passes without pinning what its text
     claims.

5. **The architect split rule misroutes the interrupted-mid-1a resume
   state: partial-but-present preparation artifacts read as "complete" and
   route instance 2 onto unfinished requirements** (`design/detailed-design.md`,
   C5 rule 2 architect bullet, lines 327-334; Error Handling
   "Interrupted round on resume", line 470)
   - **What this is:** the split keys on the design commit plus a
     file-presence test: "if it does not [exist] and the preparation
     artifacts are incomplete (`idea-honing.md` empty or `research/`
     without files), spawn instance 1; otherwise spawn instance 2."
   - **Problem:** presence is not completion. There is no commit between
     1a and 1b (the design keeps the single design commit after 1b
     returns), so the normal between-delegations state and the
     interrupted-mid-1a state are both "non-empty `idea-honing.md`,
     `research/` with files, no design commit" — and the rule sends both to
     instance 2. For the interrupted-mid-1a state that is wrong: the
     preparation is half done (idea-honing grows question by question;
     research files are written per topic), and instance 2's task is the
     design, so the missing questions are never asked. The rebuttal's "the
     interrupt case now falls inside the rule" covers only the
     interrupted-*design* case, where phase 0 creates the commit; the
     interrupted-*preparation* case still falls outside, and phase 0 cannot
     rescue it cleanly either (finishing 1a would have to commit
     `PDD design for {branch}` with no design).
   - **Concrete failing case:** the run dies while architect instance 1 is
     mid-honing: `idea-honing.md` holds Q1-Q3 of a longer list and
     `research/` holds one file, all uncommitted, no design commit. On
     resume, the split rule says "otherwise spawn instance 2", and the
     design is written against a third of the requirements; the unasked
     questions (edge cases, success criteria — exactly what the honing
     exists to elicit) are silently dropped, and the design review cannot
     catch it because it audits against the same partial record (only
     requirements that survive verbatim in `rough-idea.md` have a safety
     net).
   - **Fix:** one clause making "complete" derivable: the Manager appends a
     one-line "phase 1a complete" note to summary.md when 1a returns (it is
     in the tree, so `git status` sees it on resume), and the rule spawns
     instance 1 whenever there is no design commit and (the file-presence
     test fails **or** the 1a-complete note is missing); re-delegating 1a
     is safe because the architect continues by appending. Alternatively
     accept the waste: route any uncommitted preparation with no design
     commit to instance 1.
   - **If we skip it:** one crash window (mid-1a) silently degrades the
     run's core artifact, and every later review passes because they audit
     the same partial record.

## Nice to have (optional — not in the fix list)

6. **C3's insertion anchor does not exist in `manager-prompt.md.tpl`, and
   the prompt file's D4 list has two stated homes** (C3, lines 211-227). C3
   says every rendered file gains the list "in its Basic context, after the
   existing 'Read `{project_dir}`/summary.md first' line" — that line exists
   in all four agent templates (verified) but not in the prompt file, whose
   Basic context has "Project parameters: {{project_dir}}/summary.md"
   instead; and for the prompt file the list's home is stated twice (Basic
   context per "every rendered file", Phase details per the next sentence).
   Name the real anchor for the prompt file ("after the Project parameters
   line") and pick one home for its D4 list; the hermetic assertions pass
   either way, so the cost is only the by-hand resolution.

7. **Rule 7's "committed with the same grammar commit as the round that
   triggered it" has no round for the rule-4 fresh pair** (C5 rules 4 and 7).
   The final-review fresh pair is spawned at the start of the loop, before
   any final-review round exists, so no triggering round names its commit
   vehicle; the e2e bullet names it ("rides the existing `PDD final review
   round {n}` / `PDD summary update` commits") but that sentence lives in
   the Testing Strategy, not in the protocol text the Manager reads. Add
   one clause to rule 7 ("the final-review fresh pair's two lines ride the
   first `PDD final review round {n}` commit"); the Manager's generic
   "commit after every round" saves the behavior anyway, so this is wording
   only.

## Checked and found sound (no action)

- The reviewer counter R is closed under all four asked cases: authored
  review files map 1:1 to reviewer delegations, early ship leaves fewer
  files, budget exhaustion leaves exactly the budget's files, and the
  `floor(n/2)` basic/advanced split matches the rendered prompt's loop text
  (with budget 1 the basic reviewer authors nothing). Resume works because
  a dirty review file is finished and committed by phase 0 before it counts.
- The C1/C2/D1/D3 threading table matches the code exactly: `positive_int`
  flags on the same three scripts (`create_project.py` correctly excluded),
  `render_summary` insertion after `max_final_review_rounds`, `params.json`
  written with `json.dumps(..., indent=2, sort_keys=True)`, the drift guard's
  `generated.get(field) != value` exiting 2 naming the field on a missing
  key, the `run_env` order, the `values` dict, and the env-var table.
- The respawn log rides existing grammar commits only — no new commit type —
  so the e2e's "commit-grammar assertions unchanged" claim holds, and the
  log lives in summary.md, which the Manager already appends to and commits.
- The hermetic assertion set otherwise matches the component list
  one-to-one: both placeholders plus the D4 list in all six rendered files;
  the protocol, respawn-log rule, and phase-6 rule in the manager prompt
  and manager agent; read-all-previous-rounds in the reviewer files; the
  byte-identical manager mermaid (the assertion is real and keeps applying
  after both files gain the same protocol text).
- The e2e respawn-trace assertion is well formed: with both limits at 1
  every coder and advanced-reviewer delegation respawns and the final pair
  is mandatory, so the required names must appear in every live run; the
  basic reviewer is never spawned at budget 1 (`floor(1/2) = 0`), so it is
  correctly not required.
- The run-total ordinal (round-1 nice-to-have 7) never repeats at the
  final-review reset, and rule 6's review-trail naming matches the actual
  commit grammar for all three stems.
- Appendix D's coverage claim now holds for R5's second clause, and no
  requirement R1-R12 is left without an implementing component.

Not checked: the live Vibe `agents_spawn` fresh-context semantics —
unchanged from round 1: Appendix A treats it as the harness contract, only
the `--e2e` suite exercises the real harness, and this review environment
cannot run it.

Verdict: fix 1, 2, 3, 4, and 5.
