# Step 5 review (round 1): documentation + compliance

**What this change does:** It documents the two new run parameters
(`max_coding_rounds_per_coder`, default 2, and `max_review_rounds_per_reviewer`,
default 3) in `skills/autonomous-pdd/SKILL.md` and `README.md`, updates four
knowledge-base files to match, and adds this run's planning directory to the
existing "original content" REUSE annotation. No script, template, or test
changed.

## What I checked, and what matched

- **Names, defaults, flag spellings.** The parameters (`SKILL.md:46-47`,
  `README.md:89-90`), the flags on the three command lists and Examples, and
  the defaults 2/3 match `scaffold_pdd.py:73-76`, `gen_container_config.py:126-129`
  and `launch_container.py:89-92`. `create_project.py` is correctly absent from
  every list, as the design requires.
- **Where the values land.** `summary.md` lines (`scaffold_pdd.py:107-108`),
  `params.json` keys (`gen_container_config.py:415-416`), the printed env table
  (`gen_container_config.py:315-320`), the env names and their order
  (`run_config.py:56-77`), and the `-e` passing plus drift guard
  (`launch_container.py:285-301`, `:442-450`). The knowledge-base synopsis and
  env-var row (`interfaces.md:44`, `:271`) and the `params.json` paragraph
  (`data_models.md:138`) match the code line for line.
- **Drift-guard behaviour.** `data_models.md:138` says a mismatch *or a missing
  field* is refused, naming it. That is what the code does: an absent key reads
  as `None` and the error text names the field (`launch_container.py:294-301`).
  The documented resume path (regenerate, then launch) is the real one.
- **No stale three-budget surface.** A repo-wide search for
  `max_design_review_rounds` outside the planning directory hits only the two
  manuals, the harness templates, and the scripts. The only "three review
  budgets" phrases (`data_models.md:138`, `interfaces.md:44`) are the ones this
  step extended. `references/references.md`, `AGENTS.md`,
  `.agents/summary/{index,architecture,dependencies,review_notes}.md` and the
  root `README.md`/`DEVELOPER_GUIDE.md` list no parameters, so leaving them
  alone is right.
- **No claim beyond the templates.** The `Respawn limits` line exists in all
  five templates (six rendered files after the reviewer is rendered twice), every
  file carries the handover reading list and the fresh-instance sentence, the
  `## Respawn log` line format `- {agent_config} instance {ordinal} retired
  after {rounds} round(s)` matches `manager-prompt.md.tpl:170-186` and
  `pdd-manager.toml.tpl` verbatim, the final-review fresh pair is rule 4, and the
  two Manager mermaid blocks are byte-identical (compared the two template blocks
  directly: equal, 1688 characters each). The Architect "spawned twice" text
  matches `pdd-architect.toml.tpl:67-75` and its Step 1 routing.
- **REUSE.** The glob `.agents/planning/autonomous-pdd-prevent-ctx-window-exhaustion/**`
  sits in the first annotation block (`REUSE.toml:17`), the block that already
  holds the two sibling planning directories; no other block in the file matches
  `.agents/planning/**`, so nothing else is covered or overridden. Running the
  gate as the run notes describe (`uvx --cache-dir ... --from
  'reuse[charset-normalizer]' reuse lint`) reports 284/284 files with copyright
  and licence information, REUSE 3.3, exit 0 — so the glob is neither too narrow
  (the 18 formerly unannotated files are now covered, including the review file
  this round writes) nor duplicated.
- **Knowledge-base edits.** One paragraph each (`workflows.md:229`,
  `components.md:112`) in the section that already owns that surface, in the
  file's existing voice, and limited to the behavior that changed. Leaving the
  §9.3 mermaid alone is defensible: its Architect node spans preparation and
  design at a granularity where "spawned twice" is still consistent with the
  drawing, and the prose states the split.
- **Notes against the commit.** `git show --stat HEAD` is nine files: the two
  manuals, the four knowledge-base files, `REUSE.toml`, `plan.md`, `summary.md`.
  The Step 5 notes record the Manager extension (`REUSE.toml`), the two extra
  knowledge-base files (deviation 2), the example values (deviation 1) and the
  log-line format (deviation 3), and they say the plan's "expect no annotation
  changes" text is superseded rather than rewritten — which matches the
  `## Manager decisions` line. The stated gates reproduce: `tests/run.sh` gives
  `test-autonomous-pdd.sh: 836 tests, 0 failures`,
  `test-validate-skill.sh: 31/0`, `test-compute-diff.sh: 33/0`,
  `test-run-review.sh: 87/0`, with `test-install.sh` failing 42/54 on the
  missing `make`, as recorded since step 1.

## Findings

1. **The pitfall promises a per-`config` bound the Manager does not enforce**
   (`skills/autonomous-pdd/SKILL.md:221-229`) — OPTIONAL
   - **What this is:** The new "Instance respawn limits are parameters"
     paragraph ends with: "a review loop may run `max_impl_step_review_rounds`
     rounds while each reviewer config serves at most
     `max_review_rounds_per_reviewer` of them".
   - **Problem:** The limit bounds one *instance*, not one config and not one
     loop. The Manager resets that config's count to 0 when it retires an
     instance (`manager-prompt.md.tpl:141-149`, `pdd-manager.toml.tpl` rule 3),
     so the same config keeps serving rounds through later instances and can
     serve more rounds in one loop than the limit. The sentence is the one that
     is supposed to prove the two knobs are independent; as written it says the
     opposite, that the per-loop share must fit inside the limit, i.e. that one
     *should* derive the respawn limit from the budget. (The neighbouring text
     is fine: the README row says "before it is respawned", which is a
     per-instance statement.)
   - **Fix:** Name the instance and the continuation: "a review loop may run
     `max_impl_step_review_rounds` rounds while each reviewer instance serves at
     most `max_review_rounds_per_reviewer` of them before the Manager respawns
     it, so a loop longer than the limit is served by more instances". One
     sentence, no other text changes. While there, the trailing "so an
     unattended run cannot use two budget sets" (`SKILL.md:378`) can become "two
     parameter sets", because the guard now compares respawn limits too.
   - **If we skip it:** An operator reads the pitfall, believes a 3-round limit
     caps a 5-round design loop, and sees the advanced reviewer replaced
     mid-loop under the documented defaults — correct behaviour that the manual
     says cannot happen. Someone may also raise the limit to "cover" the budget,
     which is the coupling the paragraph exists to prevent.
   - **Concrete failing case:** defaults, `max_design_review_rounds = 5` and
     `max_review_rounds_per_reviewer = 3`: the advanced reviewer writes
     `design/detailed-design-review-v1..v3.md` in instance 1, records
     `- pdd-reviewer-advanced instance 1 retired after 3 round(s)`, and writes
     `v4`/`v5` in instance 2. The config served 5 rounds; the pitfall says at
     most 3.

**Not checked:** I could not run
`.agents/skills/agent-sop-author/validate-skill.py skills/autonomous-pdd` here
(the approval callback denies it in this session); the hermetic
`test-validate-skill.sh` (31/0) drives the validator on fixtures, not on this
skill. By reading the validator, the changed text is safe: it modifies one
`You MUST` line that keeps its `because` clause and adds no `You MUST NOT`, so
the only content rule (`NEGATIVE_RE`) is unaffected. The live suite
(`tests/run.sh --e2e`, needs Docker and `MISTRAL_API_KEY`) was not run, so the
documented respawn behaviour is verified against the templates only.

Verdict: Ship.
