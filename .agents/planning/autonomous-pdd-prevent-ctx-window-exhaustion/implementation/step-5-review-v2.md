# Step 5 review (round 2): documentation + compliance

**Reviewed change:** implementation step 5 — commits `6630c88` ("PDD implementation
step 5") and `34636ad` ("PDD code review step 5 round 1", the round-1 review file).
Files touched: `skills/autonomous-pdd/SKILL.md`, `skills/autonomous-pdd/README.md`,
`.agents/summary/interfaces.md`, `.agents/summary/data_models.md`,
`.agents/summary/workflows.md`, `.agents/summary/components.md`, `REUSE.toml`
(plus the step's own `plan.md`/`summary.md` bookkeeping). No script, template, or
test changed. No rebuttal file exists for round 1, so its one optional finding is
re-decided here rather than repeated or dropped.

**What this change does:** It documents the two new run parameters
(`max_coding_rounds_per_coder`, default 2, and `max_review_rounds_per_reviewer`,
default 3) in the two manuals, updates four knowledge-base files to match the code,
and adds this run's planning directory to the original-content REUSE annotation so
the compliance gate is a real gate for this branch.

## What I checked, and what matched

- **Names, defaults, flags, and where the values land.** The SKILL.md parameters,
  command lists, and examples, the README table rows, and the knowledge-base
  synopsis/env rows match the code: flags on all three scripts
  (`scaffold_pdd.py:73-76`, `gen_container_config.py:126-129`,
  `launch_container.py:89-92`), defaults 2/3, `render_summary` entries
  (`scaffold_pdd.py:107-108`), `params.json` keys
  (`gen_container_config.py:415-416`), env-var order (`run_config.py:75-76`),
  and the drift guard (`launch_container.py:290-291`). `create_project.py` is
  correctly absent from every new list.
- **The "records every parameter" claim.** `render_summary` writes all 16 SOP
  parameters (`scaffold_pdd.py:96-112`), so the new
  `interfaces.md`/`data_models.md` wording ("every parameter, including … the two
  instance respawn limits") is accurate, and the drift guard's "missing field"
  clause matches `launch_container.py` (absent key reads as `None`, exit 2 naming
  the field).
- **Skill format.** I re-ran
  `.agents/skills/agent-sop-author/validate-skill.py skills/autonomous-pdd` in
  this session (round 1 could not): 0 errors, 0 warnings, including the Agent
  Skills specification pass. `SKILL.md` is 385 lines, under the 500-line
  assertion the hermetic suite runs on it. Frontmatter and parameter naming are
  unchanged and exact.
- **Examples executable as written.** Example 1 and Example 2 pass
  `--max-coding-rounds-per-coder 2 --max-review-rounds-per-reviewer 3` to exactly
  the three scripts that take them, with values that pass `positive_int`; the
  gen command correctly omits `--project-git-repo` and the flags
  `create_project.py` does not take. Passing the documented defaults is recorded
  as deviation 1 and is harmless: the Parameters section states the defaults,
  so no reader can mistake the example for different semantics.
- **Mental model everywhere else.** The README rows say "before it is respawned
  with empty context" (per-instance trigger), "Parameters govern" says "how many
  rounds one subagent instance serves before the Manager respawns it", the
  "Instance respawn" paragraph (`README.md:191-203`) states retire-and-replace,
  `workflows.md:229` and `components.md:112` use the same trigger phrasing, and
  the generator's own env-table rows say "before the … instance is respawned"
  (`gen_container_config.py:316-320`). The quoted `## Respawn log` line format is
  verbatim from rule 7 in both manager templates, and the rendered defaults are
  pinned by the golden fixture (`fixtures/golden-run/manager-prompt.md:42-45`).
- **Knowledge-base consistency.** No table row contradicts any prose paragraph:
  `interfaces.md`, `data_models.md`, `workflows.md`, and `components.md` agree
  with each other and with the templates; the §9.3 mermaid stays at one Architect
  node while the prose names the two instances — the recorded judgement call,
  which I agree with (the diagram claims no instance identity, so it cannot
  misrepresent the split). `review_notes.md`, `architecture.md`, `index.md`, and
  `dependencies.md` needed no parameter change and got none; no stale
  "three budgets" surface survives (`data_models.md:138` and `interfaces.md:44`
  enumerate the three budgets plus the two limits correctly).
- **No e2e overstatement.** No new sentence claims the live suite proves
  anything: the new paragraphs describe protocol behaviour, not test coverage,
  and `review_notes.md`'s recorded gaps (image build and live session e2e-only,
  judgment fallback live-only) remain true. The step's notes make no live claim
  either.
- **REUSE.** The glob `.agents/planning/autonomous-pdd-prevent-ctx-window-exhaustion/**`
  sits in the first annotation block ("Original content by demiourgoi", MIT) with
  its two siblings, which is the right block for this run's PDD artifacts; it
  also covers this round's review file. No other block matches
  `.agents/planning/**`, so a future run directory is missed *loudly* (`reuse
  lint` fails, exactly how step 1 found this gap) and nothing is silently
  covered. I re-ran the gate with the recorded workaround
  (`uvx --cache-dir … --from 'reuse[charset-normalizer]' reuse lint`):
  285/285 files, REUSE 3.3, exit 0.
- **Gates reproduce.** `tests/run.sh`: `test-autonomous-pdd.sh` 836 tests /
  0 failures, `test-validate-skill.sh` 31/0, `test-compute-diff.sh` 33/0,
  `test-run-review.sh` 87/0, `test-install.sh` 42/54 on the recorded missing
  `make` — the exact numbers the step notes claim. The notes record the
  validator result, the reuse `NoEncodingModuleError` workaround and its cause,
  and the absent `make` honestly; no live run is claimed.

## Findings

1. **The pitfall still teaches a per-config bound the Manager does not enforce**
   (`skills/autonomous-pdd/SKILL.md:227-229`) — MUST FIX (round 1's optional
   finding, re-decided)
   - **What this is:** The new "Instance respawn limits are parameters" pitfall
     ends: "They are independent of the budgets — a review loop may run
     `max_impl_step_review_rounds` rounds while each reviewer config serves at
     most `max_review_rounds_per_reviewer` of them — so do not derive one from
     the other".
   - **Problem:** The limit bounds one *instance*, not one config and not one
     loop. Rule 3 retires the instance, resets that config's count to 0, and
     spawns a fresh one that continues the same loop
     (`manager-prompt.md.tpl:141-153`, `pdd-manager.toml.tpl:257-262`, rendered
     in the golden fixture), so a config's total service in one loop can exceed
     the limit. The clause is the manual's only invariant statement of what the
     limit bounds, and it is false under the documented defaults. **Why it must
     be fixed now rather than left optional:** (a) the failing case is the
     default configuration, not an exotic one; (b) every other sentence this
     step shipped — the README rows, "Parameters govern", the "Instance respawn"
     paragraph, `workflows.md` §9.3, the templates' "Respawn limits" line, the
     generator's env-table meanings — teaches the correct trigger model, so the
     two manuals now contradict each other on the new feature's core semantics,
     which is exactly the docs-agree bar the knowledge base records
     (`review_notes.md`: "README, `SKILL.md`, script docstrings, and tests
     agree"); (c) the wrong invariant invites the coupling the paragraph forbids
     (an operator sizing the limit to "cover" the loop's rounds); (d) there is
     no later fix point — Step 6 is docs-free and the branch goes to final
     review next — and the fix is one clause that leaves both gates green
     (verified: validator 0/0, suite 836/0).
   - **Fix:** Bound the instance and state the continuation, e.g.: "a review
     loop may run `max_impl_step_review_rounds` rounds while no reviewer
     instance serves more than `max_review_rounds_per_reviewer` of them before
     the Manager retires it and a fresh instance continues the loop". While
     there, the same entry's trailing "so an unattended run cannot use two
     budget sets" (`SKILL.md:377-378`) becomes "two parameter sets" — the
     drift guard now also compares the respawn limits, as the sentence's own
     first half already lists. No other text changes.
   - **If we skip it:** An operator reads the pitfall, believes a 3-round limit
     caps a 5-round design loop, and watches the advanced reviewer get replaced
     mid-loop under the documented defaults — correct behaviour the manual says
     cannot happen — or raises the limit to "cover" the budget, the exact
     coupling the paragraph exists to prevent. **Concrete failing case:**
     defaults, `max_design_review_rounds = 5`, `max_review_rounds_per_reviewer =
     3`: the advanced config authors all five design review rounds; instance 1
     writes `v1`-`v3`, is retired (`- pdd-reviewer-advanced instance 1 retired
     after 3 round(s)`), and instance 2 writes `v4`/`v5`. The config served 5
     rounds of that loop; the pitfall says at most 3.

2. **The planning-directory enumeration misses this run** — OPTIONAL, excluded
   from the fix list
   - **What this is:** `codebase_info.md:83` says `.agents/planning/` "holds the
     PDD projects used to develop this repository's own features" and lists only
     `2026-11-26-mistral-vibe-cli/` and `autonomous-pdd/`.
   - **Problem:** A third committed directory exists — this run's
     `autonomous-pdd-prevent-ctx-window-exhaustion/` — so the enumeration is
     incomplete, and the step's justification for leaving the file untouched
     ("every statement in them is still accurate") is slightly optimistic. The
     gap predates step 5 (the directory has existed since part 1), the file was
     not in the Manager's delegation, and the statement is incomplete rather
     than false, so this is not a step-5 defect.
   - **Fix:** None required in this step. Record it for the run-end
     knowledge-base refresh with the codebase-summary skill (the mechanism
     `summary.md` already documents) or the final review, so the enumeration
     gains the third directory then.
   - **If we skip it:** A future agent reading `codebase_info.md` to inventory
     `.agents/planning/` misses this branch's own design and review artifacts,
     including the record of the very change it may be reviewing.

**Not checked:** the live e2e suite (needs Docker and `MISTRAL_API_KEY`, absent
here). The step claims no live result, so nothing above depends on it; the
documented respawn behaviour is verified against the templates and the golden
fixtures only.

Verdict: fix 1.
