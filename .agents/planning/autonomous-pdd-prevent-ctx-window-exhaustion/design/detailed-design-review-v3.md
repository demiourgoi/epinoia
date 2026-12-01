# Design review round 3 — `design/detailed-design.md` (as revised after round 2)

**Reviewed change:** the revised
`{project_dir}/design/detailed-design.md`; the previous revision is archived
verbatim as `{project_dir}/design/detailed-design-r2.md`, so this round
reviews the delta (current) − (r2), re-reading the whole document for
consistency. The design describes the change to `skills/autonomous-pdd/`
that prevents subagent context-window exhaustion: two
`max_*_rounds_per_*` parameters, a two-instance Architect split, scheduled
coder/reviewer respawns with an on-disk `## Respawn log`, and artifact-based
handover. Files it proposes to touch: `scripts/{scaffold_pdd,
gen_container_config,launch_container,run_config}.py`,
`harness/vibe/manager-prompt.md.tpl`, `harness/vibe/agents/*.tpl`,
`SKILL.md`, `README.md`, `.agents/summary/{interfaces,data_models}.md`;
deliberately unchanged: `config.toml.tpl`, `create_project.py`,
`run_manager.py`, `verdict.py`, the commit grammar, `AGENTS.md` rules 14-19.
Every template, script, and test claim below was verified against the
checked-out code, not only against the document.

**Round-2 rebuttal verification** (`design/detailed-design-review-v2-rebuttal.md`,
read in full). All five must-fix fixes and both optional wording fixes are
really in the document and consistent with the code; each was stress-tested
rather than re-checked textually:

- **Finding 1 (counter closed on the rebuttal artifact) — fixed and
  verified against the prompt and the coder template.** C now counts step
  commits plus existing
  `implementation/step-{m}-review-v{n}-rebuttal.md` /
  `summary-review-v{n}-rebuttal.md` (committed or dirty), excludes
  `design/detailed-design-review-v{n}-rebuttal.md` by stem, and drops
  `verdict.py` from the reconstruction. The 1:1 claim holds in the code:
  manager-prompt phase 4 ("On fix, the coder writes
  `implementation/step-{m}-review-v{n}-rebuttal.md` and fixes the code") and
  phase 5 ("fixes plus `summary-review-v{n}-rebuttal.md`") require the
  rebuttal on every coder fix delegation, and the coder template's step 2
  requires it also for rejected findings; the mermaid's "Ship or budget
  done?" boxes route an exhausted budget away from the coder fix nodes, so
  the exhausted final round writes none. Walked cases: a step shipping on
  round 1 (C = 1, one answer); a budget-5 all-fix step with limit 2
  (1 step commit + 4 rebuttals = 5 = the 5 coder delegations actually
  served); a `verdict.py` exit-1 round the judgment fallback decides as fix
  (rebuttal written, counted — the fallback hole is closed); a failed
  delegation (no artifact, no increment, the retry cannot spuriously
  respawn).
- **Finding 2 (run-total minus logged retired rounds) — fixed and the
  arithmetic composes.** Rule 2 now states the subtraction and makes the log
  counter state; the Error Handling resume row repeats it. Worked example
  (limit 2, steps 1-2 each with one fix round, crash after step 3's
  implement): run_total 5, logged retired rounds 2+2+1 = 5, since-last 0 —
  the same retirement decision as the uninterrupted session. The lazy
  retirement (rule 3) also makes the crash windows self-healing: a crash
  between the retirement decision and the log append leaves no line, and
  the resumed session re-derives the identical decision from the log plus
  counters; a crash after the append leaves a dirty line that phase 0
  commits with the interrupted round. No window produces a double line or a
  lost one.
- **Finding 3 (architect split unauditable) — fixed.** Rule 7 now logs
  `- pdd-architect instance 1 retired after 1 round(s)` at the 1a→1b
  boundary, riding the `PDD design for {branch}` commit (which exists
  verbatim in the rendered prompt's grammar), and the e2e respawn-trace
  assertion requires the line in every live run.
- **Finding 4 (hermetic assertion vs architect component) — fixed.** C3's
  architect bullet now puts the `PDD design for {branch}` commit key (and the
  log-line alternative) into the template note, so the assertion matches
  the component.
- **Finding 5 (mid-1a misrouting) — fixed and safe at every interruption
  point.** The split keys on the design commit plus the log line (committed
  or dirty): mid-1a crash (no line, no commit, dirty partial honing/research)
  → instance 1, and re-delegating 1a is safe because honing appends Q/A
  pairs and research appends files; crash between 1a returning and the
  append → same route, same safety; crash after the append, mid-1b (line
  dirty, no commit) → instance 2; design commit present → both done. All
  four states give one defined answer.
- **Optional 6 and 7 — both fixed:** C3 now names the real per-file anchors
  for the D4 list ("Read `{project_dir}`/summary.md first" line in the four
  agent templates — verified present, including the manager agent's
  "before your first decision" variant; "Project parameters:" line in
  `manager-prompt.md.tpl` — verified present), with a single home per file;
  rule 7 now names the first `PDD final review round {n}` commit as the
  final-pair lines' vehicle.

One carried-over claim fails under the stress test and becomes finding 1
below: the round-1 rebuttal's ordinal fix (nice-to-have 7) and round 2's
"checked and found sound" note both assert that the run-total formula makes
ordinals never repeat, including at the final-review reset. It does not,
for the default parameters; rule 4 is the case the formula was never
checked against.

**Compliance check (rough idea + clarification record):** unchanged from
rounds 1-2 and re-verified. All ten question/answer pairs are consolidated
as R1-R12 with none dropped; the parameter names, defaults (2 and 3),
`positive_int` validation, and the threading table match `rough-idea.md`,
`idea-honing.md`, and the code as checked out (flags on the same three
scripts, `create_project.py` excluded; `render_summary` inserting after
`max_final_review_rounds`; `params.json` written with
`json.dumps(..., indent=2, sort_keys=True)`; the drift guard's
`generated.get(field) != value` exiting 2 naming the field on a missing
key; `run_env` order; the `values` dict; the env-var table). The rough
idea's four bullets (two architects, coder respawn, reviewer respawn, fresh
final pair) and the three "Evaluate" answers are all present. The standalone
rule holds: the only absolute paths are the generic in-container patterns
(`/workspace`, `/workspace/.agents/planning/{branch}`, `/opt/skills`), no
link to this run's planning files exists, and all research content the
document relies on is inlined in Appendix B with durable external URLs. The
three mermaid diagrams (architecture graph, respawn sequence, component
flowchart) are present, unchanged by the round-2 delta, and consistent with
C5 (the sequence diagram's read order matches D4; the architecture graph's
"retire after" edges match rules 3-4).

**What this change does:** the round-2 revision closes the coder counter on
the rebuttal artifact (1:1 with coder fix delegations, so budget exhaustion,
the judgment fallback, and failed delegations all give one answer), makes
the respawn log part of the counter state on resume (run total minus logged
retired rounds), makes the architect 1a→1b split observable and
interruption-safe by keying on the design commit plus the log line, and
aligns the remaining hermetic assertions with the components. The plumbing
and the log now hold end to end; the one defect left is in the instance
ordinal the log and the spawn messages use.

## Should fix

1. **The instance ordinal repeats at the final-review reset, so rule 1's
   own "ordinals never repeat" claim is false for the default parameters**
   (`design/detailed-design.md`, C5 rules 1 and 4)
   - **What this is:** Rule 1 names every spawned instance
     `ordinal = 1 + floor(run_total / limit)`, where `run_total` never
     resets, and states "ordinals never repeat — the fresh final-review pair
     continues the sequence". Rule 4 forces a fresh coder and advanced
     reviewer at the final review start even when the counter is below the
     limit.
   - **Problem:** The formula advances the ordinal only when `run_total`
     crosses a multiple of the limit. Rule 3's retirements always land on a
     multiple (the counter has just reached the limit), so ordinals are
     unique there. Rule 4's forced reset happens at an arbitrary
     `run_total`, so whenever `run_total mod limit != 0` the fresh instance
     gets the same ordinal as the instance it replaces. Concrete case:
     defaults (`max_coding_rounds_per_coder = 2`), a three-step run where
     every review ships on round 1. Instance 1 serves steps 1-2 (run_total
     2, at the limit) and is retired before step 3 (log: `pdd-coder
     instance 1 retired after 2 round(s)`); instance 2 (ordinal
     `1 + floor(2/2)` = 2) serves step 3's implement (run_total 3). At the
     final review, rule 4 retires instance 2 (pair line: `pdd-coder
     instance 2 retired after 1 round(s)`) and spawns the fresh coder with
     ordinal `1 + floor(3/2)` = 2 — the same commit's log line and spawn
     message name two different contexts "instance 2". If the final loop
     then serves more than two fix rounds (final budget >= 4), the fresh
     instance is retired inside the loop and appends a second `instance 2`
     line, so the log holds two `pdd-coder instance 2` lines for different
     instances. A human reconstructing the run from git cannot tell which
     instance 2 served step 3 and which served the final-review fixes —
     the audit trail this design exists to keep. The same collision hits
     the advanced reviewer (limit 3, any final review starting with
     `run_total mod 3` in {1, 2}). The e2e suite runs with both limits at
     1, where every respawn lands on a multiple, so no planned test can
     catch this; it ships green.
   - **Fix:** One sentence in rule 1: derive the ordinal from the log,
     which rule 2 already made part of the counter state —
     `ordinal = 1 + (number of `## Respawn log` lines already recorded for
     that config)`, appending the retirement line before spawning. That is
     unique at every reset, including rule 4's, and reconstructs on resume
     exactly like the counters. (Equivalent minimal alternative: at the
     rule-4 reset the fresh pair takes the retired instance's ordinal + 1;
     the architect stays hardcoded at 1 and 2, which the log-count formula
     also reproduces.)
   - **If we skip it:** the rendered prompt carries an invariant its own
     formula breaks, and the log reuses one ordinal for two contexts in the
     most common default-parameter run shape — the e2e cannot detect it and
     the audit claim degrades silently.

## Nice to have (optional — not in the fix list)

2. **The manager agent file has no named home for the respawn protocol and
   the phase-6 rule** (C3, manager bullets, vs the hermetic "respawn
   protocol" group). C3's joint manager bullet puts the new "Instance
   respawn protocol" subsection "in Phase details", the split under
   "Phase 1", and the re-read rule under "Phase 6 (closing summary)" —
   anchors that exist only in `manager-prompt.md.tpl`. The hermetic group
   asserts both the manager prompt AND the manager agent contain the
   protocol, the `## Respawn log` rule, and the phase-6 re-read rule, and
   `pdd-manager.toml.tpl` has "## Steps" 1-8 with no Phase details (its
   design phase is Step 2, its `## PR summary` constraint is Step 6). The
   content requirement is unambiguous — the joint header names both files —
   so only the agent-file placement is open. Same class as round-2's
   optional item 6, which was fixed for the D4 list but not for the
   protocol and phase-6 content. One clause naming the agent-file homes
   closes it. Skipped: one by-hand placement decision during the
   implementation step; the content greps pass either way and the golden
   fixtures pin the choice.

3. **The exhaustion row's "no fix+rebuttal delegation runs for the
   exhausted final round" is overbroad for the design loop** (Error
   Handling, first row). For the step and final loops the claim matches the
   existing mermaid (the "Ship or budget done?" boxes route an exhausted
   budget away from the coder fix nodes). For the DESIGN loop the existing
   mermaid routes every fix verdict through "Architect: rebuttal + revise
   design" before the budget check, and the manager agent's Step 3 says "on
   a fix delegate the rebuttal and revision to `pdd-architect`", while the
   prompt's phase text says "On fix and budget left" — the repo is
   ambiguous and the row asserts one reading as settled behavior for all
   three loops. The row's conclusion survives either way, because
   `design/detailed-design-review-v{n}-rebuttal.md` never counts toward C
   (C5 rule 2) and the architect has no counter — but the stated reason is
   wrong for the design loop, and a live run can contain a design rebuttal
   at exhaustion that the row says cannot exist. Narrow the sentence to the
   step and final loops and justify the design loop by the stem exclusion.
   Skipped: no counter, log, or planned test changes; a future auditor or
   e2e extension could read the row as a guarantee the artifacts
   contradict.

## Checked and found sound (no action)

- **Every counter walk gives a single defined answer that matches the
  resume-equality claim.** Step ships on round 1: C = 1 (step commit, no
  rebuttal), R(basic) = 1. All-fix step (budget 5, limit 2): C = 5 = the
  five coder delegations served; retirements at run_total 2 and 4 give
  ordinals 2 and 3, logged rounds 2+2, since-last 5−4 = 1. Budget
  exhaustion: the review file is committed (R counts it), no rebuttal
  (C unaffected), no fix delegation. Unparseable verdict: exit 1 → the
  judgment fallback decides; fix → one rebuttal (counted), ship → loop ends
  (no rebuttal). Failed delegation: no artifact, no increment, retry safe.
  Crash mid-round then resume: phase 0 finishes and commits the dirty
  round; counters reconstruct from step commits + rebuttals (committed or
  dirty) and authored review files; the subtraction via the log reproduces
  the since-last value in every worked case, including a crash between the
  retirement decision and the append (re-derived identically) and after the
  append (dirty line committed with the interrupted round). Final review
  shipping on round 1: the fresh pair's two lines ride the
  `PDD final review round 1` commit (round 1 always runs, so the vehicle
  always exists), R(adv) += 1, C unchanged, the fresh instance simply never
  retires (retirement is lazy and there is no next delegation).
- **The respawn log survives a resume and is reconstructable from git.**
  Every line rides a grammar commit (design commit for the architect line,
  the triggering round's commit for coder/reviewer respawns, the first
  final-review commit for the pair), so `git log -p` shows each line's
  introduction; a dirty line belongs to the interrupted round, which phase
  0 commits rather than discards. The e2e trace assertion is well formed:
  the architect line is unconditional (the split is mandatory), and with
  both limits at 1 the final-review pair is mandatory (rule 4), while the
  basic reviewer is never spawned at per-step budget 1 (`floor(1/2) = 0`)
  and is correctly not required.
- **The architect split is safe at every interruption point** (verified
  case by case under the round-2 rebuttal verification above): mid-1a →
  instance 1 with append-only re-delegation; crash before the log append →
  same; between append and 1b, and mid-1b → instance 2; design commit
  present → both done, with instance 2 owning the rebuttals and the plan
  per R1.
- **No hermetic or e2e assertion names a file, anchor, or commit that no
  component produces.** Verified against the code: `render_summary`'s
  value list really has `max_final_review_rounds` before `checkout_root`
  (the two new lines land between them); the generator's `values` dict,
  `params` dict, and env-var table rows exist as described
  (`PDD_MAX_FINAL_REVIEW_ROUNDS` at test lines 975-977, the `-e` asserts at
  1249-1253); `render_template` dies with exit 3 only in the
  template-uses-unknown-placeholder direction (the two-direction statement
  is now accurate); the drift guard names the first missing field
  (`max_coding_rounds_per_coder`, since the earlier `given` fields exist in
  an old-format `params.json`); the byte-identical mermaid assertion is
  real (test lines 938-954) and keeps passing because C3 updates both
  files' mermaid identically; the golden-fixture recipe names the exact
  argument set of the real "golden files" group (branch `feature/gen`,
  budgets 4/3/2, `--read-only-mount-paths /deps/alpha,/deps/beta`, verified
  at test lines 751-759); the architect and coder templates really have no
  `{{max_*}}` placeholders today (verified by search), so C3's "gain the
  line" claim is accurate; the reviewer template really renders
  `{{max_*}}` budgets; `run_manager.py` really reads only `PDD_CHECKOUT`
  and `PDD_RO_PATHS`; every commit message the design quotes exists
  verbatim in the rendered prompt's grammar; the C6 doc anchors exist
  (SKILL.md `## Parameters` / `## Pitfalls` / the three command lists,
  README `## Parameters` / "Parameters govern" / "Review loops",
  `interfaces.md` env-var table and script rows, `data_models.md`
  params.json fields).
- **Coverage claims hold.** Every requirement R1-R12 has an implementing
  component (R1: C3 split + C5 rules 2/7 + e2e trace; R2-R4: C5 rules 2-4 +
  rule 7; R5: C3 phase-6 bullet + hermetic assertion; R6: C3 every-file D4
  list; R7: C4; R8: C3 reviewer bullet + assertion; R9: C1/C2/C4/D1/D3;
  R10: C5 rules 2 and 7 + the resume row; R11: the drift-guard row and
  launcher cases; R12: Appendix C plus the seam note in Appendix D), and
  Appendix D's specific claims — R5's second clause implemented and
  asserted, the `render_template` two-direction statement — are accurate.
- The reviewer counter R stays closed under all four asked cases (authored
  files map 1:1 to reviewer delegations, the `floor(n/2)` split matches the
  rendered loop text, dirty review files are finished and committed by
  phase 0 before any retirement check), the design keeps the repo's
  deliberate pins (Appendix C: no compaction tuning, no second Architect
  config, no Manager respawn; `config.toml.tpl` and the 1M/800k preset
  unchanged per AGENTS.md rule 10), and the e2e claims match the suite as
  written (budgets of 1 today; env dump greps `^PDD_`; the commit-grammar
  asserts include `PDD final review round 1`, the pair lines' vehicle).

Not checked: the live Vibe `agents_spawn` fresh-context semantics —
unchanged from rounds 1-2: Appendix A treats it as the harness contract,
only the `--e2e` suite exercises the real harness, and this review
environment cannot run it.

Verdict: fix 1.
