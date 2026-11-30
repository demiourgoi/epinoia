# Code review — implementation step 2, round 4

What this change does: every rendered Vibe file — `manager-prompt.md` plus the
five agent files (`pdd-manager`, `pdd-architect`, `pdd-coder`,
`pdd-reviewer-basic`, `pdd-reviewer-advanced`) — carries the D4 handover
reading list, the design's fresh-instance sentence, and a labelled
"Respawn limits" bullet rendering both new placeholders; the reviewer,
architect and coder templates carry their per-agent handover bullets; the
golden fixtures were regenerated and the hermetic suite pins the rendered
content, per-anchor occurrence counts (the respawn-sentence count
case-insensitive), and the architect instance routing. Reviewed as the whole
step with all its fixes: commits `b4785c6` "PDD implementation step 2",
`776ad07` round 1, `0777469` round 2, `cd3fe6e` round 3 (= HEAD). Files
touched: `skills/autonomous-pdd/harness/vibe/manager-prompt.md.tpl`,
`agents/{pdd-manager,pdd-architect,pdd-coder,pdd-reviewer}.toml.tpl`,
`tests/skills/autonomous-pdd/test-autonomous-pdd.sh`, the six regenerated
fixtures under `tests/skills/autonomous-pdd/fixtures/golden-run/`, and the
plan/summary trail. No Python file changed.

Load assumed: none at runtime. These are instruction templates rendered once
per run by `gen_container_config.py`; the suite that checks them greps small
files. No concurrency, data volume or timing concerns apply.

This is the last advanced round, so it was spent on whether the step is
actually done, not on polish. Every previous must-fix was re-verified against
the code, not trusted from the rebuttals, and the suite was run in this
session.

## What I checked (the Manager's five questions)

- **Every requirement Step 2 owns lands in the rendered text, at the right
  place, with no later rewrite needed.** All six rendered files carry the
  three C3 anchors, each exactly once (the four per-anchor occurrence counts
  pass; `rg` counts one match per anchor per fixture). The list sits after
  the "Project parameters:" line in `manager-prompt.md.tpl`, after the
  "Read … summary.md first" bullet in the architect/coder/reviewer
  templates, and after the manager agent file's "…before your first
  decision" bullet (deviation 3, accepted round 1). The per-agent bullets
  sit in the design's named homes: reviewer Step 1 body plus constraint and
  Step 4 rewrite (`pdd-reviewer.toml.tpl:101-113`, `:154-164`); architect
  Overview two-instance note (`:68-76`), Step 1 routing constraint
  (`:114-119`) and Step 6 whole-trail reading (`:178-190`); coder Step 1
  body and constraint (`pdd-coder.toml.tpl:95-109`). The reading-list block
  (header + nine items + fresh-instance sentence) is byte-identical across
  all six fixtures (every line counted 6 by `sort | uniq -c` over the six
  extractions). Step 3 adds the protocol in its own named homes and the
  plan's Step 3 guidance explicitly orders it to leave these anchors alone,
  so no later step rewrites Step 2's text; the occurrence counts make a
  second home fail the suite.
- **The rendered reading list is correct and complete for a fresh instance
  in every phase.** The nine items match design D4 one for one, in order and
  near-verbatim: summary.md (1), git log/status with the counter-derivation
  note (2), rough-idea (3), idea-honing (4), the latest canonical design
  with `-r{J}` only for diffs (5), the plan "once it exists" (6), all
  previous rounds for the artifact in scope plus every `*-rebuttal.md` with
  the latest mandatory (7), research on demand (8), the codebase summaries
  via summary.md's `## Codebase summaries` section (9). Phase coverage
  holds: the design-phase agent hits "once it exists" for the plan and
  "artifact in scope" for step/final stems; the coder's fix-round reading
  (`step-{m}-review-v*.md`, `summary-review-v*.md` plus their rebuttals,
  `pdd-coder.toml.tpl:96-99`) and the reviewer's three stems
  (`pdd-reviewer.toml.tpl:101-106`) cover implementation-step and
  final-review phases; items that live outside `{project_dir}` (git,
  summaries) name their own locations inline, so the header cannot misroute
  them.
- **Nothing in the templates overstates what the code does.** The
  fresh-instance sentence, the limits bullet and the counter-derivation
  clause promise only file reads and git — the harness provides both. The
  architect's `## Respawn log` reference and the manager files' limits
  bullet forward-reference the Step 3 protocol and the Step 4 log rule; in
  the interim state (limits bullet present, protocol not yet) a literal
  Manager reads a rule it has no protocol for, and a fresh architect with
  no log line routes to instance 1, which is safe (re-delegating 1a appends;
  design C5 rule 2). Both are the design's own C3 wording, the plan's
  recorded sequencing, and were accepted by rounds 1-3; the released
  templates ship only after Steps 3-4. The Manager agent file's
  fresh-instance sentence stays true on launcher resume (R5 is about
  mid-run refresh, and a resumed Manager reconstructs exactly this way).
- **The tests are proportionate and will not block Step 3 or 4 for the wrong
  reason.** I ran the hermetic suite in this session:
  `test-autonomous-pdd.sh` **761 tests, 0 failures** (validate-skill 31/0,
  compute-diff 33/0, run-review 87/0; `test-install.sh` still 42/54 on the
  recorded missing `make`, rc=127 — the sandbox gap, not a regression). The
  group arithmetic in the notes is exact: 9 assertions per rendered file ×
  6 + 2 × 6 on the explicit `4`/`1` fixture + 2 reviewer variants × 2 +
  3 architect + 1 coder = 74. The number-to-role pairs are pinned on two
  fixtures (defaults 2/3 and explicit 4/1), so a crossed or hard-coded
  value fails; every grep target sits on a single line in the rendered
  files (re-checked, including the reviewer's line-wrapped Step 1 prose,
  whose assertion targets the single-line constraint bullet at
  `pdd-reviewer.toml.tpl:111` instead). Step 3's named content cannot trip
  the guards: the protocol subsection and C5 rules 1-6 are indent-0
  numbered lists in a `###` heading (like Phase 0's), so the two-space
  nine-item pattern does not match, and rule 7's log format
  `- {agent_config} instance {ordinal} retired after {rounds} round(s)`
  contains none of the four counted patterns; the one phrase the
  case-insensitive count forbids — a second "respawn the Coder after" — is
  exactly the duplication the design's single-home rule forbids, and the
  plan's implications note already warns Step 3 about it in every
  capitalization. The byte-for-byte golden comparison passed against a
  fresh render inside that same run, so the fixtures are a faithful
  render, not hand edits; no `{{` remains under `fixtures/golden-run/`.
- **The Implementation notes trail is accurate.** The suite counts (687 →
  736 → 761), the group arithmetic (49 → 74 with the routing assertion and
  the four counts), the `:1091` line citation for the case-insensitive
  count, the explicit-fixture values (`4`/`1` at
  `test-autonomous-pdd.sh:1040-1049`), the golden argument set (branch
  `feature/gen`, budgets 4/3/2, `/deps/alpha,/deps/beta`, new flags
  defaulted to 2/3 — verified at the `GC_RUN` invocation at `:786-793`), and
  the round-2/3 mutation evidence (which correctly states the untouched
  fixtures make the mutated file's golden comparison fail too) all match
  the code. The manager files' diffs contain exactly the three anchors and
  nothing else — both mermaid diagrams and `config.toml.tpl` are
  untouched, and the byte-identical mermaid assertion passed. The only
  slip I found is the comment citation `:1075-1084` in the round-3 notes:
  the comment actually starts at line 1076 (rg line numbers; the `:1091`
  citation in the same note is exact). A reader lands one line above the
  comment; no decision follows from it, so it is not a finding.
- **Round 2/3 fixes re-verified.** The architect routing states C5 rule 2's
  two keys in order with the missing-artifact clause as an Error-Handling
  rule, not a routing key (`pdd-architect.toml.tpl:114-119`), and the
  Overview (`:68-76`) agrees with Step 1 in every design-reachable state
  (fresh run → 1; interrupted 1a → 1; line present no commit → 2; commit
  present → both done). The occurrence counts are in place with the fourth
  case-insensitive at `test-autonomous-pdd.sh:1091`; `rg -c -i` on the six
  fixtures gives exactly 1 for the sentence clause. The plan's Step 3
  guidance and deviation 1 now say the same thing (the sentence landed as
  the labelled bullet; extend at most with a pointer, never the sentence
  again).

## Findings

No must-fix findings. No should-fix findings.

### Optional (excluded from the fix list)

Round 1's three optional findings remain open and stay excluded, consistent
with rounds 1-3; I re-examined each for this final round and found no new
evidence that any hides a real defect:

1. **Optional — the nine-item count greps the whole file, not the list
   block** (`test-autonomous-pdd.sh:1072-1073`)
   - **What this is:** the only check that the list has all nine items
     counts every `^  [1-9]\. ` line in the rendered file.
   - **Problem:** a later step writing a two-space-indented numbered list
     anywhere else in a rendered file trips the count while the list is
     intact. Step 3 is the only template-touching step left, and its
     protocol content goes in a headed subsection whose lists sit at
     indent 0 (Phase 0's style and the design's own C5 rules), so the
     pattern does not match it.
   - **Fix:** round 1's one-liner — bound the count to the block or add one
     assertion for `  9. The codebase summaries` — remains the cure if a
     later step trips it.
   - **If we skip it:** a future step could spend a fix round on a false
     red; Step 3's current guidance makes that unlikely.
2. **Optional — the fresh-instance assertions pin only the first half of
   the sentence** (`test-autonomous-pdd.sh:1074`, `:1087-1088`)
   - **What this is:** the design's sentence ends "…reconstruct your state
     from these files and `git log`, never from conversation"; the
     at-least-one grep and the occurrence count stop at "mid-run".
   - **Problem:** the "never from conversation" tail is asserted only by
     the golden fixtures, which a later edit regenerates in the same step.
     The full sentence is in all six rendered files today (verified), so
     the requirement itself landed; only the guard is partial.
   - **Fix:** extend the six patterns and the count to
     `respawned mid-run; reconstruct your state from`.
   - **If we skip it:** a later pass could weaken the tail and no hermetic
     test notices; the golden comparison notices only within the step.
3. **Optional — the older mutation bullets say "and nothing else"** (the
   plan's Step 2 notes, items 1, 3 and 5)
   - **What this is:** the step's first mutation report says the mutations
     failed "exactly" the listed assertions "and nothing else".
   - **Problem:** with the fixtures left untouched, the mutated file's
     golden comparison fails too, so the "nothing else" claim is loose.
     The round-2 and round-3 evidence states this correctly.
   - **Fix:** add "plus the golden comparison for the mutated file" to
     those three bullets, or leave them as superseded by the later notes.
   - **If we skip it:** a future reviewer re-running a mutation sees an
     expected failure and re-diagnoses it once.

Not checked: the live `--e2e` suite and real Vibe `agents_spawn`
fresh-context semantics — the standing caveat from every round and the
design reviews; Step 4's scope. The round-2/3 rebuttals' template mutations
were not re-executed (this reviewer does not edit reviewed artifacts); their
claims were verified against the assertion mechanics, the fixtures, and a
full suite run in this session. `ruff`/`mypy` were not re-run: no Python file
changed in the step or any fix round (diff-verified), so step 1's clean
result carries over.

Verdict: Ship.
