# Code review — implementation step 2, round 2

What this change does: every rendered Vibe file — `manager-prompt.md` plus the
five agent files — now carries the D4 handover reading list, the design's
fresh-instance sentence, and a labelled "Respawn limits" bullet rendering both
new placeholders. The reviewer, architect and coder templates gained their
per-agent handover bullets, the golden fixtures were regenerated, and the
hermetic suite gained a 49-assertion "respawn protocol" group. Reviewed as
commit `b4785c6` ("PDD implementation step 2" = HEAD~1): the four agent
templates, `manager-prompt.md.tpl`, `agents/pdd-manager.toml.tpl`, the six
regenerated fixtures, `test-autonomous-pdd.sh`, and the plan's Step 2
Implementation notes.

Load assumed: none at runtime. These are instruction templates rendered once
per run by `gen_container_config.py`; the suite that checks them greps small
files. No concurrency, data volume or timing concerns apply to this step.

## What I checked (this round went beyond round 1's static review)

- **The list gives a fresh instance everything it needs from disk.** The nine
  rendered items match design D4 one for one, in order and near-verbatim:
  summary.md (1), git log/status (2), rough-idea (3), idea-honing (4), the
  **latest canonical** `design/detailed-design.md` with `-r{J}` only for
  diffs (5), the plan **including its Implementation notes** (6), all previous
  rounds for the artifact in scope plus every `*-rebuttal.md`, latest rebuttal
  mandatory (7), research on demand (8), the codebase summaries via
  summary.md's `## Codebase summaries` section (9). Nothing a respawning
  agent needs is missing. Every early-phase hole is phrased conditionally
  ("once it exists", "only to diff revisions", "for the artifact in scope"),
  so a literal reader on a fresh run is never sent to a file that must exist;
  the two items that live outside `{project_dir}` (git, summaries) name their
  own locations inline, so the "from `{{project_dir}}`" header cannot
  misroute them.
- **The respawn line states the rule, not just the numbers.** "Respawn limits:
  respawn the Coder after N coding round(s) and each Reviewer config after N
  review round(s); start the final review with a fresh Coder and Reviewer" —
  subject, cadence and action, identical in all six files, exactly once per
  file (I counted). A number without its cadence would be unusable; this is
  not that.
- **The two manager files stay consistent.** The 23-line block (reading list +
  fresh-instance sentence) is byte-identical across all six rendered files
  (compared programmatically), each anchor occurs exactly once per file, and
  the workflow mermaid blocks are untouched and still byte-identical (the
  existing suite assertion passed). Step 3's protocol has free named homes
  (Phase details subsection; agent Steps 1-8) that do not collide with this
  step's anchors — except the stale plan sentence in finding 2.
- **The fixtures pin the exact bytes.** I regenerated the run directory with
  the golden argument set (branch `feature/gen`, budgets 4/3/2,
  `--read-only-mount-paths /deps/alpha,/deps/beta`, new flags defaulted) into
  a scratch checkout: all seven golden files match byte-for-byte (`cmp`
  clean), and no `{{` remains under the fixtures. I also regenerated the
  explicit `4`/`1` fixture: "4 coding round(s)" and "after 1 review round(s)"
  render in all six files, so a hard-coded 2/3 cannot pass the explicit
  assertions. Any later template edit that changes the reading list therefore
  breaks the golden comparison unless the fixtures are regenerated in the
  same step — the cross-step semantic pin is the 49 assertions, and they pin
  the header, the nine-item count, the fresh-instance sentence, both
  number-to-role pairs on two different fixtures, and the per-agent rules.
- **The suite is green; I ran it.** `tests/run.sh`:
  `test-autonomous-pdd.sh` 736 tests / 0 failures (687 + exactly the 49 new:
  6×5 + 6×2 + 2×2 + 2 + 1), validate-skill 31/0, compute-diff 33/0,
  run-review 87/0. `test-install.sh` still fails 42/54 on the recorded
  missing `make` (rc=127) — the known sandbox gap, not a regression.

## Findings

### Should fix

1. **The architect's instance-1 clause keys on file presence, contradicting
   the design's split rule**
   (`skills/autonomous-pdd/harness/vibe/agents/pdd-architect.toml.tpl:114-117`)
   - **What this is:** Step 1's reconstruction constraint tells a fresh
     architect which instance it is: "instance 2 may assume preparation is
     complete once the `pdd-architect` line of the `## Respawn log` exists,
     and a missing preparation artifact means you are instance 1."
   - **Problem:** The second clause reintroduces exactly the file-presence
     keying the design removed on design review round 2 (finding 5). C5
     rule 2 routes on two keys only: no log line and no design commit →
     instance 1; log line present and no commit → instance 2. Concrete
     failing case: 1a returns having left a preparation artifact missing
     (a twice-failed delegation recorded in summary.md, or honing written
     and research not), the Manager retires it — the split is unconditional,
     so the log line is appended — and spawns instance 2 to write the
     design. Instance 2 now reads two clauses that point opposite ways in
     one sentence: the log line says "you may assume preparation is
     complete", the missing artifact says "you are instance 1". A literal
     reader redoes preparation instead of the delegated design, while the
     design's Error Handling row says a fresh architect creates the missing
     pdd-defined artifact or stops — it does not re-route itself. No
     assertion pins this clause, so nothing in the suite notices.
   - **Fix:** Key instance 1 on the design's two keys instead of artifact
     presence, e.g. "...once the `pdd-architect` line of the `## Respawn log`
     exists, and you are instance 1 while neither that line nor the
     `PDD design for {{branch}}` commit exists." Regenerate the architect
     fixture in the same change; no test edit is needed (the existing
     architect assertions do not pin this clause).
   - **If we skip it:** in the very state this whole change exists for — a
     respawn mid-phase with partial artifacts — the architect template gives
     contradictory identity rules, and the design phase can stall or redo
     finished work while the suite stays green.

2. **The plan's Step 3 guidance still asks for the sentence Step 2 already
   landed, and no assertion can catch the duplication**
   (`implementation/plan.md:378-380`, `tests/skills/autonomous-pdd/test-autonomous-pdd.sh:1064-1081`)
   - **What this is:** Step 3's guidance opens "In `manager-prompt.md.tpl`:
     extend the Basic context budgets line, add the 'Instance respawn
     protocol' subsection ...". The only content the design ever names for
     that line (C3's manager bullet) is the respawn sentence, which Step 2
     landed as the labelled `- Respawn limits:` sibling bullet (deviation 1,
     `implementation/plan.md:296-307`).
   - **Problem:** The clause is now stale, and the step-2 notes warn about it
     in two places that do not agree with each other — `plan.md:305-307`
     ("leaves Step 3 free to extend the budgets line with protocol detail")
     versus `plan.md:361-363` ("Step 3 must leave the D4 list and the Respawn
     limits bullet alone and add the protocol elsewhere"). Concrete failing
     case: the Step 3 coder follows its section literally, appends the
     design's respawn sentence to the `- Review budgets:` bullet in both
     manager files, and regenerates the fixtures in the same step. Every one
     of the 49 assertions still passes — `assert_file_grep`
     (`tests/lib.sh:88-95`) is an at-least-one grep, and the nine-item count
     only sees numbered item lines — and the golden comparison passes
     because the fixtures follow the templates. The rendered Manager then
     reads the same rule twice in its Basic context, silently violating the
     design's single-home-per-file rule.
   - **Fix:** The mechanical guard belongs in this step's own test file: add
     one occurrence-count assertion per anchor in the existing six-file loop
     (`assert_eq 1` on the count of the reading-list header, the
     fresh-instance sentence, and the "Respawn limits:" bullet), so a second
     home fails the suite. Pair it with one clarifying clause for the Step 3
     guidance (a Manager decision line in summary.md, like the Step 5 REUSE
     precedent): the budgets-line respawn sentence landed in Step 2; extend
     the budgets bullet only with protocol pointers, never with the respawn
     sentence again.
   - **If we skip it:** the next template step can duplicate the respawn
     sentence into the budgets line with every test green, and the
     duplication is then found only by a human reading the rendered prompt.

### Optional (excluded from the fix list)

- Round 1's three optional findings — the nine-item count grepping the whole
  file rather than the block, the fresh-instance assertion pinning only the
  first half of the sentence, and the mutation notes' "and nothing else"
  claims — remain open. I found no new evidence that any of them hides a
  real defect beyond what round 1 described, so they stay excluded from this
  round's fix list. The golden byte comparison (re-verified this round by
  regeneration) keeps both directions honest inside a single step; finding 2
  above adds the missing exactly-once guard so the single-home rule is
  enforced across steps too.

Not checked: the live `--e2e` suite and real Vibe `agents_spawn`
fresh-context semantics (the standing caveat from the design reviews; Step
4's scope). `ruff`/`mypy` were not re-run: commit `b4785c6` changes no Python
file, so the step-1 clean result carries over. I did not re-verify the plan's
mutation-testing claims (round 1, optional 3).

Verdict: fix 1 and 2.
