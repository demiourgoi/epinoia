# Step 5 review (round 3): documentation + compliance

**Reviewed change:** implementation step 5 — commits `6630c88` ("PDD
implementation step 5") and `d1ddc7e` ("PDD code review step 5 round 2", the
round-2 fix plus its review and rebuttal; `34636ad` is the round-1 review
file). Files touched: `skills/autonomous-pdd/SKILL.md`,
`skills/autonomous-pdd/README.md`,
`.agents/summary/{interfaces,data_models,workflows,components,codebase_info}.md`,
`REUSE.toml` (plus the step's own `plan.md`/`summary.md` bookkeeping). No
script, template, test, or fixture changed in either round; the working tree
at HEAD is clean. Round 2's must-fix finding is fixed as the rebuttal claims,
and round 2's optional finding (`codebase_info.md`) is fixed too, so nothing
from earlier rounds is re-raised.

**What this change does:** It documents the two new run parameters
(`max_coding_rounds_per_coder`, default 2, and
`max_review_rounds_per_reviewer`, default 3) in the two manuals and the
knowledge base, adds this run's planning directory to the original-content
REUSE annotation, and — the round-2 fix — corrects every sentence that
treated a respawn limit as a per-config or per-loop cap to the instance
model the rendered Manager protocol enforces (rule 3: retire the instance,
reset the config's count, a fresh instance continues the same loop).

## What I verified (the round-2 fix, not trusted)

- **Every corrected sentence now bounds an instance.** The SKILL.md pitfall
  (`SKILL.md:227-234`) states "Each limit bounds one **instance**, never one
  loop", names the continuation, and states where the total is bounded:
  "the loop budget is what bounds the total number of rounds". Its concrete
  example is arithmetically right against rule 3: defaults
  (`max_design_review_rounds` 5, `max_review_rounds_per_reviewer` 3) put the
  advanced instance 1 on rounds 1–3 (count 3 = limit before round 4's
  delegation → retired, `- pdd-reviewer-advanced instance 1 retired after
  3 round(s)`) and a fresh instance on 4–5. The same model now holds in the
  SKILL.md parameter entries (46-47, "continues the same loop"), the README
  rows (89-90) and "Instance respawn" paragraph (191-204, "the loop budgets
  bound the total, and the loop simply continues across respawns"),
  `workflows.md:229` ("the loop budgets, not the respawn limits, bound the
  total rounds"), `interfaces.md:271` (instance unit, separate reviewer
  counters), and `components.md:112` ("a limit bounds one instance, not a
  loop"). A sweep for cap language
  (`at most|no more than|capped|cap the|cap of|serves at most|config serves|
  per config|per-config|per loop|per-loop|bounds|replaced|whole loop|entire
  loop|covers`) over the seven documentation files finds no per-loop or
  per-config bound on the limits; the only hits are skill-metadata character
  limits, the correct `components.md` parenthetical, and true statements
  about what the budgets bound. The README's "Parameters govern" note now
  states the split in one sentence pair: budgets bound loops, limits bound
  instances.
- **No new contradiction.** Handover: the README's "Nothing passes
  in-context: a fresh instance reads the PDD artifacts plus `git log` in a
  fixed order" matches rule 5 and the templates' fresh-instance sentence.
  Templates' "Respawn limits" line ("respawn the Coder after N coding
  round(s) and each Reviewer config after N review round(s)"): it names the
  counter owner (per-config count, reset at retirement per rule 3 in the
  same files), not a cap on a config's loop total, so the corrected docs
  describe the same mechanism; the templates are steps 2-4 artifacts, out of
  this step's scope, and the golden fixtures pin them byte-for-byte. The
  generator's own env-table rows (`gen_container_config.py:314-320`, "before
  the Coder/a Reviewer instance is respawned") and `interfaces.md`'s env row
  agree. The final-review fresh pair ("always starts with a fresh Coder and
  advanced Reviewer") matches rule 4, and container-resume text stays
  distinct from instance respawn. The quoted `## Respawn log` line format is
  verbatim rule 7 in both manager templates.
- **Docs match the code.** Flags on exactly `scaffold_pdd.py`,
  `gen_container_config.py`, `launch_container.py`
  (`:73-76`/`:126-129`/`:89-92`), defaults 2/3, `positive_int` validation,
  `create_project.py` absent everywhere, the SKILL.md command lists matching
  each script's full argparse set, Examples 1-2 passing 2/3 to the three
  scripts only, `render_summary` writing all 16 parameters with the two new
  ones after `max_final_review_rounds` (`scaffold_pdd.py:96-112`), env names
  and order (`run_config.py:75-76`), and `params.json` keys
  (`gen_container_config.py:415-416`). The round-2 nit is fixed: the
  drift-guard troubleshooting entry now says "two parameter sets"
  (`SKILL.md:383`).
- **Skill format.** I ran
  `.agents/skills/agent-sop-author/validate-skill.py skills/autonomous-pdd`
  in this session: exit 0, 0 errors, 0 warnings, including the Agent Skills
  specification pass. `SKILL.md` is 389 lines, under the suite's 500-line
  assertion.
- **Knowledge base self-consistency.** `interfaces.md`, `data_models.md`,
  `workflows.md`, `components.md`, and `codebase_info.md` agree with each
  other and with the templates; the untouched files
  (`review_notes.md`, `architecture.md`, `index.md`, `dependencies.md`,
  `AGENTS.md`, root `README.md`/`DEVELOPER_GUIDE.md`, `references.md`)
  mention no parameters and no respawn model, so leaving them alone is right;
  `data_models.md:138` correctly lists the params.json keys without stating a
  bound. `review_notes.md`'s recorded gaps (image build and live session
  e2e-only) remain true.
- **No unverifiable claim.** Nothing in the manuals, the knowledge base, or
  the step notes claims a live result; the plan notes, the rebuttal, and
  `summary.md` all state plainly that `--e2e` was not run (no Docker, no
  `MISTRAL_API_KEY`), and the corrected wording is verified against rule 3
  and the golden fixtures — stated where a maintainer reads it.
- **Gates reproduce in this session.** `tests/run.sh`:
  `test-autonomous-pdd.sh` 836 tests / 0 failures, `test-validate-skill.sh`
  31/0, `test-compute-diff.sh` 33/0, `test-run-review.sh` 87/0,
  `test-install.sh` 42/54 on the recorded missing `make` (rc=127 failures,
  the pre-existing sandbox gap, unchanged since step 1). `validate-skill.py`
  0/0 (above). `uvx --cache-dir … --from 'reuse[charset-normalizer]' reuse
  lint`: 287/287 files, REUSE 3.3, exit 0 (the plain `uvx reuse lint` still
  cannot start here: `NoEncodingModuleError`, the recorded sandbox gap; the
  count is the committed HEAD state and will grow by one when this review
  file lands, still covered by the planning-directory glob).
  `ruff check`, `ruff format --check`, `mypy --python-version 3.11` over
  `skills/autonomous-pdd/scripts`: clean (no Python changed, as recorded).

**Not checked:** the live e2e suite (needs Docker and `MISTRAL_API_KEY`,
absent here). The step claims no live result, so nothing above depends on
it; the respawn behaviour the docs describe is enforced by the rendered
templates and pinned by the hermetic suite and golden fixtures.

Looks good. Ship.
