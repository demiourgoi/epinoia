# Code review — implementation step 2, round 3

What this change does: every rendered Vibe file — `manager-prompt.md` plus the
five agent files — carries the D4 handover reading list, the design's
fresh-instance sentence, and a labelled "Respawn limits" bullet rendering both
new placeholders; the reviewer, architect and coder templates carry their
per-agent handover bullets; the golden fixtures were regenerated and the
hermetic suite pins the rendered content. This round reviews the step plus its
round-2 fixes (commits `b4785c6` "PDD implementation step 2", `776ad07` round 1,
`0777469` round 2 = HEAD): the four agent templates,
`manager-prompt.md.tpl`, `agents/pdd-manager.toml.tpl`, the six golden
fixtures, `test-autonomous-pdd.sh`, and the plan/summary trail. The round-2
fixes (the architect routing clause keyed on C5 rule 2, the four
occurrence-count assertions, the de-staled Step 3 guidance) were verified, not
trusted.

Load assumed: none at runtime. These are instruction templates rendered once
per run by `gen_container_config.py`; the suite that checks them greps small
files. No concurrency, data volume or timing concerns apply.

## What I checked (the Manager's five questions, verified against the code)

- **The architect routing now agrees with design C5 rule 2 at every reachable
  state.** The template's Step 1 clause (`pdd-architect.toml.tpl:113-116`)
  states the two keys in the design's order: both instances done once the
  `PDD design for {{branch}}` commit exists; without that commit, instance 1
  while the `pdd-architect` line of the `## Respawn log` does not exist,
  instance 2 once it does; a missing preparation artifact never re-routes (it
  is created when the pdd skill defines it, otherwise the blocker is recorded
  — the Error Handling row, and the pre-existing stop-and-record constraint
  in the same file's Parameters section still carries the "stop"). Walking
  the states: fresh run (no commit, no line) → instance 1, same as the design;
  1a failed mid-way (no commit, no line, dirty partial artifacts) → instance
  1, and re-delegating 1a is safe because honing/research append — the design's
  own reasoning; 1a done (line present, committed or dirty) → instance 2
  (the line only ever becomes committed by riding the design commit, so
  "committed line without the design commit" is not a design-reachable state,
  and even a deviating Manager that committed the line early leaves the rule
  unchanged: line present, no commit → instance 2); design commit present,
  clean or dirty tree → both instances done, so a fresh architect spawned for
  a design-review rebuttal does not redo preparation. The Overview note
  (`:68-76`) states the same two keys and no third rule; Overview and Step 1
  agree with each other and with the design in every state. The
  artifact-presence keying round 2 removed is gone (verified in the round-2
  diff and the current file).
- **The occurrence counts catch the duplication they target — for one of its
  two natural spellings.** I demonstrated both on scratch copies of the
  rendered `manager-prompt.md`: appending the design's respawn sentence
  unlabelled and lowercase (continuation style, the round-2 mutation's form)
  moves the clause count to 2 and fails
  "homes the respawn sentence once"; appending the same sentence capitalized
  as a new sentence leaves all four counts at 1. That hole is finding 1
  below. The counted strings themselves are unique today: I counted one match
  per rendered file for each of the four anchors (list header, fresh-instance
  sentence, labelled bullet, sentence clause), and the design's own Step 3/4
  content (C5 rules 1-6, the rule-7 log format
  `- {agent_config} instance {ordinal} retired after {rounds} round(s)`)
  contains none of them, so a faithful Step 3/4 does not trip these counts.
- **No cross-file contradiction within this step's scope.** Every reading-list
  item names an artifact some phase produces (summary.md — scaffold; the
  three review stems — phases 2/4/5; plan.md — phase 3; research/ and the
  codebase summaries — phase 1, refreshed in phase 6). The architect defers
  to the Manager's message for task scope in both files that mention the
  split, so the Manager remains the decider. The manager prompt's Phase 1 is
  still a single delegation and mentions no `## Respawn log` — that is the
  plan's recorded sequencing (protocol content is Step 3, the log rule is
  Step 4), accepted by rounds 1-2, not a disagreement this fix introduced.
- **The fixtures still pin the exact bytes.** I re-rendered the golden
  argument set (branch `feature/gen`, budgets 4/3/2,
  `--read-only-mount-paths /deps/alpha,/deps/beta`, new flags defaulted to
  2/3) into a scratch checkout and compared with Python's `filecmp`: all
  seven fixture files are byte-identical, with no extra or missing entries
  and no unrendered `{{` anywhere under the run tree. The round-2 regenerated
  `pdd-architect.toml` fixture is a faithful render, not a hand edit.
- **Every template edit is design-sanctioned.** I read the full step diff
  (`3dcc8cb..HEAD`) hunk by hunk: the six files gained exactly the C3/D4
  content (list, sentence, limits bullet, single home per file, the named
  anchors) and the per-agent bullets the design names (reviewer Steps 1/4,
  architect Overview/Step 1/Step 6, coder Step 1); no hunk adds text outside
  the design, `config.toml.tpl` and both manager mermaid diagrams are
  untouched, and the reviewer Step 4 rewrite is exactly the design's
  "same round → every previous round's rebuttal" extension.
- **The trail is accurate and Step 3-ready.** The round-2 fix notes match the
  code: the group's arithmetic is 9 per file × 6 + 2 × 6 (explicit 4/1) +
  2 × 2 (reviewer variants) + 3 (architect) + 1 (coder) = 74, suite 736 → 761;
  the commit-key assertion pins the Overview's `, which` continuation and the
  new routing assertion pins Step 1's clause, so each fails for its own
  reason; Step 3's guidance and Step 2's deviation 1 now say the same thing
  (the sentence landed as the labelled bullet; extend at most with a pointer,
  never the sentence again); the manager agent's named homes for Step 3 exist
  (Step 1 state reconstruction, Step 2 design phase, Steps 3-5 loops, Step 6
  final review beside the `## PR summary` constraint).
- **The suite is green; I ran it.** `tests/run.sh`:
  `test-autonomous-pdd.sh` 761 tests / 0 failures (including the byte-for-byte
  golden comparison and the byte-identical manager mermaid assertion),
  validate-skill 31/0, compute-diff 33/0, run-review 87/0; `test-install.sh`
  still fails 42/54 on the recorded missing `make` (rc=127) — the known
  sandbox gap, not a regression.

## Findings

### Should fix

1. **The respawn-sentence count is case-sensitive, so the capitalized form of
   a duplicated sentence passes every guard**
   (`tests/skills/autonomous-pdd/test-autonomous-pdd.sh:1087-1088`)
   - **What this is:** The round-2 fix added a fourth occurrence count per
     rendered file, `grep -cE 'respawn the Coder after'`, to catch a second
     home of the respawn sentence that carries no `- Respawn limits:` label —
     the concrete case where a later step appends the design's sentence to
     the `- Review budgets:` bullet.
   - **Problem:** The pattern is case-sensitive, and the natural prose form of
     that mistake is capitalized. The budgets bullet ends "final
     {{max_final_review_rounds}} rounds.", so a sentence appended after the
     period starts with a capital R. I reproduced both forms on scratch
     copies of the rendered `manager-prompt.md`: the lowercase continuation
     form moves the count to 2 and fails the assertion, but
     "Respawn the Coder after 2 coding round(s) and each Reviewer config
     after 3 review round(s); …" as a new sentence leaves all four counts at
     1 — the labelled-bullet count stays 1 (no label), the at-least-one limit
     greps still pass, and the golden comparison passes because that step
     regenerates its fixtures. The suite stays green while the rendered
     Manager reads the rule twice, which is exactly the silent single-home
     violation the count was added to prevent (round 2, finding 2).
   - **Fix:** Make the fourth pattern case-tolerant:
     `grep -cE '[Rr]espawn the Coder after'` — one character class on line
     1087, nothing else changes. I verified the new pattern yields exactly 1
     on every clean rendered file today (the labelled bullet's clause is
     lowercase, so the suite stays green with no fixture regeneration), and 2
     on the capitalized duplicate. If Step 3 later wants those exact words in
     a mermaid node label, it rephrases the label — the diagrams' label style
     is terse ("Coder: fixes + rebuttal"), and that is a Step 3 decision to
     make then, not a reason to leave the guard half-closed now.
   - **If we skip it:** the next template step can duplicate the respawn
     sentence in its most natural prose form with every count, the golden
     comparison, and the whole suite green, and the duplication is found only
     by a human reading the rendered prompt — the outcome round 2's finding 2
     said the guard must make impossible.

### Optional (excluded from the fix list)

Round 1's three optional findings remain open; I re-verified their status and
found no new evidence that any hides a real defect, so they stay excluded,
consistent with rounds 1 and 2:

- The nine-item count (`assert_eq 9 "$(grep -cE '^  [1-9]\\. ' …)"`) still
  greps the whole file, not the list block. Step 3 is the plausible tripper if
  its protocol rules are written as a two-space-indented numbered list; the
  current guidance names a headed subsection (whose lists sit at indent 0,
  like Phase 0's), which lowers the risk. Round 1's one-line fix (bound the
  count to the block) remains the cure if it trips.
- The fresh-instance assertion (and now the fresh-instance occurrence count)
  still pins only the first half of the design's sentence; the
  "never from conversation" tail is pinned only by the golden fixtures, which
  are regenerated in the same step as any edit.
- The plan's earlier mutation bullets (items 1, 3, 5) still say "and nothing
  else" while the golden comparison for the mutated file must also fail; the
  round-2 fix's own mutation evidence states this correctly ("plus the
  golden comparison"), so only the older wording is loose.

Not checked: the rebuttal's three template mutations were not re-run — they
require editing reviewed templates, which this reviewer does not do; their
claims were instead verified against the assertion mechanics in the test
file, the passing suite, and the scratch-copy demonstrations above.
`ruff`/`mypy` were not re-run: no Python file changed in the step or the
round-2 fix, so step 1's clean result carries over. The live `--e2e` suite and
real Vibe `agents_spawn` fresh-context semantics stay out of scope (the
standing caveat from the design reviews; Step 4's scope).

Verdict: fix 1.
