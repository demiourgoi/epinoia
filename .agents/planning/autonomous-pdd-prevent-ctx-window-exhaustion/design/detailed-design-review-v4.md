# Design review round 4 — `design/detailed-design.md` (as revised after round 3)

**Reviewed change:** the revised
`{project_dir}/design/detailed-design.md`; the previous revision is archived
verbatim as `{project_dir}/design/detailed-design-r3.md`, so this round
reviews the delta (current) − (r3), re-reading the whole document for
consistency. The delta is exactly three hunks: the C5 rule-1 instance ordinal
(now derived from the `## Respawn log` line count), the C3 sentence naming the
protocol's homes in `pdd-manager.toml.tpl`, and the Error Handling
budget-exhaustion row (step/final vs design loop). The design describes the
change to `skills/autonomous-pdd/` that prevents subagent context-window
exhaustion: two `max_*_rounds_per_*` parameters, a two-instance Architect
split, scheduled coder/reviewer respawns with an on-disk `## Respawn log`,
and artifact-based handover. Files it proposes to touch:
`scripts/{scaffold_pdd,gen_container_config,launch_container,run_config}.py`,
`harness/vibe/manager-prompt.md.tpl`, `harness/vibe/agents/*.tpl`, `SKILL.md`,
`README.md`, `.agents/summary/{interfaces,data_models}.md`; deliberately
unchanged: `config.toml.tpl`, `create_project.py`, `run_manager.py`,
`verdict.py`, the commit grammar, `AGENTS.md` rules 14-19. Every template,
script, and test claim below was verified against the checked-out code, not
only against the document; the counter and ordinal rules were additionally
stress-tested with run shapes no earlier round walked.

**Round-3 rebuttal verification**
(`design/detailed-design-review-v3-rebuttal.md`, read in full). All three
fixes are really in the document and correct; each was re-walked, not just
re-read:

- **Finding 1 (ordinal collision at the final-review reset) — fixed with the
  proposed formula and it holds under every shape I could construct.** Rule 1
  now sets `ordinal = 1 + (number of `## Respawn log` lines already recorded
  for that agent config)` with the retirement line appended before the spawn.
  Walked: instance 1 spawns at 0 lines (ordinal 1); each retirement appends
  exactly one line per config and the next spawn consumes count+1, so per
  config the ordinals are 1, 2, 3, … at rule-3 retirements and at rule 4's
  forced reset alike. The round-3 concrete case (defaults, three
  ship-on-round-1 steps: run_total 3 at the final review) now gives the
  fresh coder ordinal 3 (two prior lines), not a repeated 2. Resume walks:
  a run interrupted at the final-review start reconstructs the retiring
  instances' ordinals as 1 + lines (3 for the coder, 1 for the advanced
  reviewer) and the fresh pair's as 4 and 2 — identical to the uninterrupted
  session. Crash windows: a crash between the retirement decision and the
  append re-derives the same ordinal (the count is unchanged) and the same
  retirement decision (idempotent); a crash after the append but before the
  spawn leaves since-last = 0 and the current ordinal = 1 + lines — the
  never-spawned fresh instance — so the resumed session spawns it with the
  same ordinal. The architect reproduces 1 and 2 (one line at the 1a→1b
  boundary). Config-name isolation holds: the line format
  `- {agent_config} instance {ordinal} retired after {rounds} round(s)`
  names the full config, and no config name is a prefix of another
  (`pdd-reviewer-basic` vs `pdd-reviewer-advanced` differ in the variant
  word), so counting lines per config is unambiguous. The cleanup claim also
  checks: `1 + floor(run_total / limit)` now appears only in the archived
  r3, and `run_total` survives only in rule 2's subtraction (verified by
  search).
- **Optional 2 (agent-file homes) — fixed; every named anchor exists.**
  `pdd-manager.toml.tpl` really has `## Steps` 1-8 with no Phase details;
  Step 1 is "Reconstruct the current state" (counting/reconstruction fits),
  Steps 3-5 exist (design review loop, implementation plan, per-step loops),
  and Step 6 is "Run the final review loop" containing the existing
  "You MUST append `## PR summary` to summary.md" constraint — the re-read
  rule's named home. One residual placement gap remains and is reported
  below as an optional item.
- **Optional 3 (exhaustion row overbroad for the design loop) — fixed and
  accurate against the actual mermaid.** In both manager files the workflow
  diagram routes the step and final loops' exhausted budgets away from the
  coder fix nodes (`BAV`/`AAV` gates read "no, budget left" and `FRD` reads
  "no, rounds left" before the `Coder: fixes + rebuttal` nodes), while the
  design loop routes every fix verdict through
  `AR[Architect: rebuttal + revise design]` before the budget check — so
  "may still write `design/detailed-design-review-v{n}-rebuttal.md` on its
  exhausted final round" is the correct hedge. The C-unaffected conclusion
  rests on the stem exclusion, which I verified is reading-agnostic: the
  repo's own prompt text for the step/final loops lacks the budget gate the
  mermaid has, but because C counts existing rebuttal files rather than
  verdicts, a session that followed either reading still gets
  C = the coder delegations it actually served; the counter cannot diverge
  from the artifacts.

**Compliance check (rough idea + clarification record):** unchanged from
rounds 1-3 and re-verified. All ten question/answer pairs are consolidated
as R1-R12 with none dropped; the rough idea's four lifecycle bullets (two
architects, coder respawn, reviewer respawn, fresh final pair), the reading
list, the codebase-summaries location rule, and the read-all-previous-rounds
rule are all present, and the three "Evaluate" answers stand. The parameter
names, defaults (2 and 3), `positive_int` validation, and the threading
table match `rough-idea.md`, `idea-honing.md`, and the code as checked out.
The standalone rule holds: the only absolute paths are the generic
in-container patterns (`/workspace`, `/workspace/.agents/planning/{branch}`,
`/opt/skills`), no link to this run's planning files exists, and all research
content is inlined in Appendix B with durable external URLs. The three
mermaid diagrams are present; the sequence diagram's read order matches D4
item for item; the architecture graph's "retire after" edges match rules
3-4.

**What this change does:** the round-3 revision replaces the instance
ordinal's formula with a count of the config's own `## Respawn log` lines
(making ordinals strictly increasing at every reset and reconstructable on
resume exactly like the counters), names the respawn protocol's homes in the
manager agent file's `## Steps`, and narrows the budget-exhaustion row to the
loops where the existing mermaid actually suppresses the fix delegation,
justifying the design loop by the counter's stem exclusion. With this delta
the protocol's arithmetic (counters, subtraction, ordinals, log) is closed
under every run shape I could construct, including the three new ones
below.

## Nice to have (optional — not in the fix list)

1. **The agent-file homes sentence covers neither the 1a/1b architect split
   nor the final-review fresh pair, and its "loop steps 3-5" range excludes
   the step where one of them lives** (`design/detailed-design.md`, C3,
   joint manager bullet, the `pdd-manager.toml.tpl` sentence)
   - **What this is:** the round-3-added sentence gives the protocol's
     content named homes in the manager agent file: counting/reconstruction
     in Step 1, "the retirement/spawn rules in the loop steps 3-5", and the
     phase-6 re-read rule in Step 6.
   - **Problem:** two pieces of "the same content" fall outside the named
     homes. The 1a/1b architect split is a spawn rule whose agent-file home
     is Step 2 ("Run the design phase", the step the prompt calls Phase 1) —
     not named. Rule 4's final-review fresh pair (and rule 3's in-loop
     application inside the final loop, plus rule 7's pair-lines sentence)
     belong to Step 6 ("Run the final review loop"), but the sentence
     assigns Step 6 only the phase-6 re-read rule while its category for
     spawn rules is "steps 3-5" — a range that also includes Step 4
     (implementation plan), which is not a loop. An implementer
     distributing the protocol per the letter must decide, for these two
     rules, between the sentence's category (3-5) and their subject-matter
     home (Steps 2 and 6).
   - **Fix:** one clause, e.g. "…the retirement/spawn rules in the loop
     steps (the design review loop Step 3, the per-step loops Step 5, and
     the final review loop Step 6, whose fresh-pair rule rides with it),
     the 1a/1b split in Step 2…".
   - **If we skip it:** one by-hand placement decision during the
     implementation step; the Manager reads all eight steps, so the rule
     renders and governs wherever it sits, the hermetic "respawn protocol"
     greps are content-based and pass either way, and the golden fixtures
     pin the choice. No planned assertion can fail under either placement —
     this is why it is optional and excluded from the fix list.

## Checked and found sound (no action)

- **A step whose first round hit the `verdict.py` judgment fallback.** Exit 1
  on round 1, fallback decides fix: the coder writes
  `implementation/step-{m}-review-v1-rebuttal.md` (the coder template's
  Step 2 requires it also for rejected findings), so C counts the round and
  R(basic) counts the authored review file — closed. Fallback decides ship:
  no rebuttal, C = 1 (the step commit), R(basic) = 1, the basic loop stops
  per the existing early-stop rule and the advanced loop runs — also
  closed. The same holds for a fallback round in the design loop (an
  Architect rebuttal, stem-excluded from C) and in the final loop
  (`summary-review-v{n}-rebuttal.md` is one of C's stems).
- **A resumed run that had already retired a coder (twice).** Limit 2,
  three steps each with one fix round, crash after step 3: reconstruction
  gives C = 3 step commits + 3 rebuttals = 6, minus 2+2 logged retired
  rounds = since-last 2 — the value instance 3 actually served; the
  retirement before step 4 appends "instance 3" (1 + 2 lines) and spawns
  ordinal 4, matching the uninterrupted session. A resume at the
  final-review start reproduces the pair lines' ordinals (see the rebuttal
  verification above). Every crash window (before the append, after the
  append, mid-round) re-derives the same decisions, as round 3 claimed and
  the new ordinal formula preserves.
- **A design loop that exhausts its budget on round 5.** All five rounds
  fix: the advanced reviewer retires mid-loop at R = 3 (limit 3) with a
  logged line and ordinal 2; the exhausted round 5 may carry an Architect
  rebuttal (the mermaid routes `DA -- no --> AR` before the budget check),
  which never counts toward C; open findings + `PDD summary update` end the
  phase per existing behavior; the reviewer counter counts exactly the five
  authored files. The row's "C unaffected in all three loops" is true under
  the stem exclusion.
- **The e2e shape at limits 1 and budgets 1.** floor(1/2) = 0 basic rounds,
  so the basic reviewer is never spawned (correctly not required by the
  trace assertion); the advanced reviewer retires before step 1's round
  ("after 1 round(s)"); the mandatory final pair retires the current coder
  and advanced reviewer and their two lines ride the first
  `PDD final review round 1` commit — which the e2e suite asserts exists
  today (test line 255). The required log names (`pdd-architect`,
  `pdd-coder`, `pdd-reviewer-advanced`) all appear; the trace assertion is
  well formed for the actual run shape.
- **A final loop whose fix rounds exceed the coder limit.** Final budget 3,
  coder limit 2: the fresh pair's coder serves rounds 1-2, retires inside
  the loop with a logged line, and the round-3 fix delegation goes to the
  next ordinal — the reset at rule 4 does not exempt the loop from rule 3,
  exactly as R4 states.
- **`verdict.py` exit 2 (caller bug).** The loop stops cleanly, the
  authored review file still counts for R, no rebuttal exists, no counter
  or log inconsistency arises.
- **Every anchor the delta and the standing text name exists in this
  checkout.** Verified: `render_summary`'s value list really has
  `max_final_review_rounds` immediately before `checkout_root`
  (the two new lines land between them) and renders `- {name}: {value or
  '(empty)'}`; `positive_int` exists in all three scripts;
  `run_env` returns exactly the D3 order with
  `PDD_MAX_FINAL_REVIEW_ROUNDS` last, and `launch_container.py`'s single
  `run_env` call site is the one mypy polices; the generator's `values`,
  `params` (`json.dumps(..., indent=2, sort_keys=True) + "\n"`), and
  env-table rows are as described; `render_template` dies with exit 3 only
  in the template-uses-unknown-placeholder direction; the drift guard
  reports the first missing field (`max_coding_rounds_per_coder` after the
  change, since the earlier `given` fields pre-exist); the "Read
  `{project_dir}`/summary.md first" line exists in all four agent templates
  and the "Project parameters:" line in the prompt; the prompt has
  `## Phase details` phases 0-6 and the agent file `## Steps` 1-8; the
  reviewer Steps 1/4, architect Overview/Step 1/Step 6, and coder Steps 1/2
  anchors all exist; every commit message the design quotes
  (`PDD design for {{branch}}` … `PDD summary update`) appears verbatim in
  the prompt's grammar; the architect and coder templates really render no
  `{{max_*}}` placeholders today while the prompt, manager agent, and
  reviewer template do; the coder template's Step 2 really requires a
  rebuttal for rejected findings, which is the 1:1 basis of C; the hermetic
  suite's scaffold/params/golden/mermaid/env-table/`-e`/drift-guard
  assertions exist at the quoted places (golden group args: branch
  `feature/gen`, budgets 4/3/2,
  `--read-only-mount-paths /deps/alpha,/deps/beta`; byte-identical mermaid
  comparison at test lines 950-954; e2e budgets-1 launches, `^PDD_` env
  dump, and commit-grammar asserts); `verdict.py` exits 0/1/2 as the
  guardrails row states; `run_manager.py` reads only `PDD_CHECKOUT` and
  `PDD_RO_PATHS`; `config.toml.tpl` pins `max_subagents = 4`,
  `max_concurrent_subagents = 1`, and the 1M/800k preset;
  `create_project.py` takes no budgets; the Makefile (`test: lint typecheck`
  + `tests/run.sh`, `test-e2e` adds `--e2e`), CI (`make test` only),
  `tests/run.sh` discovery, and the SKILL.md/README/`interfaces.md`/
  `data_models.md` doc anchors all match; `references/references.md`
  documents no parameters, so it correctly needs no change.
- **The "Respawn limits" line and the extended "Review budgets" line are
  one edit per file, not two.** The every-file rule's "Respawn limits" line
  renders "next to the review budgets" — for the two manager files that is
  the extension of their existing "Review budgets" line described in the
  joint bullet, and for the reviewer template the adjacent line; only the
  architect and coder templates (which have no budgets line today) gain a
  standalone line, which is what the parenthetical says. The hermetic
  assertion (both rendered numbers plus the D4 list in all six rendered
  files) is satisfiable under this reading, and rounds 2-3 verified the
  same text against it.
- **Coverage and pins.** Every requirement R1-R12 still has an implementing
  component and a verification (Appendix D's claims re-checked); the
  deliberate pins stand (Appendix C; `config.toml.tpl` and the 1M/800k
  preset unchanged per AGENTS.md rule 10); the golden-fixture recipe names
  the exact argument set of the real "golden files" group plus the two new
  fixture flags, whose values the implementer fixes once and uses in both
  the test case and the regen command.

Not checked: the live Vibe `agents_spawn` fresh-context semantics —
unchanged from rounds 1-3: Appendix A treats it as the harness contract,
only the `--e2e` suite exercises the real harness, and this review
environment cannot run it.

Verdict: Ship.
