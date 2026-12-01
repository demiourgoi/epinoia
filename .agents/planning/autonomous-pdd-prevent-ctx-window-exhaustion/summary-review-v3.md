Reviewer: pdd-reviewer-advanced

# Final review (round 3): the whole branch after rounds 1 and 2

**Reviewed change.** Branch `autonomous-pdd-prevent-ctx-window-exhaustion`
from the baseline `b1a66d9` ("PDD project setup for
autonomous-pdd-prevent-ctx-window-exhaustion", the branch's first commit) to
HEAD (`44f2827`, "PDD final review round 2"): the committed PDD artifacts
under `.agents/planning/autonomous-pdd-prevent-ctx-window-exhaustion/` plus
the delivered change —
`skills/autonomous-pdd/scripts/{scaffold_pdd,gen_container_config,launch_container,run_config}.py`
(the two run parameters end to end),
`skills/autonomous-pdd/harness/vibe/manager-prompt.md.tpl` and
`harness/vibe/agents/{pdd-manager,pdd-architect,pdd-coder,pdd-reviewer}.toml.tpl`
(handover reading list, respawn limits, the instance-respawn protocol rules
1-7 with the `## Respawn log` trace and the reviewer author line),
`tests/skills/autonomous-pdd/{lib.sh,test-autonomous-pdd.sh,test-e2e-autonomous-pdd.sh}`,
the regenerated `fixtures/golden-run/` tree, `SKILL.md`, `README.md`,
`.agents/summary/{codebase_info,components,data_models,interfaces,workflows}.md`,
and the `REUSE.toml` annotation. `git status` is clean. `create_project.py`,
`run_manager.py`, `verdict.py`, `git_identity.py`, `config.toml.tpl`,
`AGENTS.md`, the Makefile and CI are untouched, exactly as design C3/C7
require (verified by diff against the baseline). This round's delta is
`44f2827` itself: round 2's fix (the e2e first-line assertion, the budgets
bullet's "at most", the shared helper, the README paragraph).

**What this change does:** It adds two run parameters —
`max_coding_rounds_per_coder` (default 2) and `max_review_rounds_per_reviewer`
(default 3) — threaded through the three host scripts exactly like the
existing review budgets, and turns the rendered Manager prompt and agent
files into a deterministic respawn protocol: two Architect instances per run,
Coder and Reviewer instances retired at the limits with fresh instances
continuing the same loops, a forced fresh pair at the final review, a fixed
disk reading list in every rendered file, one log line per retirement in
`summary.md`, and each review file attributing itself to its reviewer config
on its own first line. The hermetic suite pins every parameter surface and
the rendered protocol text (879 assertions), the e2e suite asserts the trace
and the author lines in a live run, and the manuals, knowledge base and REUSE
annotation match the code.

**Round 2's fix verified, not trusted.** The e2e suite's review-files loop
(`test-e2e-autonomous-pdd.sh`, group "e2e: PDD artifacts and review
verdicts") really does assert the author line over live review files: it
walks `find "$E2E_PROJECT" -type f -name '*review-v*.md' ! -name
'*-rebuttal.md' | sort` — the review files the live Manager session wrote
under the container-mounted checkout's planning directory, with rebuttals
correctly excluded — and calls `assert_first_line_is` with both
`Reviewer: pdd-reviewer-basic` and `Reviewer: pdd-reviewer-advanced` before
`verdict.py` runs. The helper is correct as asked: `first_line_is`
(`lib.sh`) reads `head -n 1` and compares it for exact string equality with
one of the expected lines — the first line itself, never a whole-file grep —
and `assert_first_line_is` quotes the actual first line on failure. The
predicate is pinned hermetically in the "approval: reviewer author line does
not change the verdict" group (live shape passes, a markerless file fails, a
body-only line fails), so weakening the helper back to a grep fails
`make test`, not only a live run; the same group proves `verdict.py` is
blind to the line in both directions (ship stays ship, fix stays fix).

**Scope of what else I checked (and found sound).** I walked R1-R12 and
C1-C7/D1-D4 against the delivered files: the parameters reach every surface
exactly as specified (flags, `render_summary` position, `params.json` keys,
env order, `docker run -e`, drift guard that names a missing field); the
nine-item reading list, the fresh-instance sentence and the "Respawn
limits" line sit once in each of the six rendered files (item 9 pinned per
file); protocol rules 1-7 in both manager files match the design's C5,
including the author-line attribution with the numbering split demoted to a
labeled legacy fallback, the log-count ordinals, the run-total-minus-log
subtraction, and the phase-6 re-read rule; the reviewer template's first-line
MUST renders per variant (both golden fixtures carry their own name); the
budgets bullet reads "at most the first floor(n/2)" in both manager files
and the README paragraph carries the early-ship qualifier; the corrected
`reviewer_scope` strings are in `gen_container_config.py`; and the old
attribution wording is gone from the delivered files (the sweeps for
"n at most", "larger n", "applying that split" and unqualified `floor(`
come back empty outside the review trail). The design's Error Handling
"Interrupted round on resume" row still calls Phase 0 "(unchanged)" although
this branch's Phase 0 gained the design-phase exception sentence — the
step-3 round-1 rebuttal's recorded, deliberate non-edit, which invited a
later round to decide. I re-checked it rather than reopened it: the same row
routes a no-line mid-1a state to instance 1, C5 rule 2 in the same document
states the carve-out, the delivered templates match rule 2, and hermetic
assertions pin the exception in both manager files, so no design edit is
needed to open the PR; that closes the loop the rebuttal left open. The two
disclosed residuals stand as recorded and need no action: this run's own
markerless review files (legacy attribution is best-effort by construction,
recorded in `summary.md`'s open findings) and this run's pre-change
`## Project parameters` (the R11 compatibility consequence, not a gap).
The docs are operable without this conversation: SKILL.md and README.md
document the flags, defaults, per-instance semantics, the drift-guard
remedy and the resume path; the knowledge base rows match the scripts; a
maintainer can set the limits, resume an old run (the guard names the
missing field; the remedy is documented), and audit retirements from the
`## Respawn log`.

**Gates re-run at HEAD myself:** `tests/run.sh` → validate-skill 31/0,
autonomous-pdd **879/0** (the byte-for-byte golden comparison and the
byte-identical manager-mermaid assertion included), compute-diff 33/0,
run-review 87/0; `ruff check`, `ruff format --check` and
`mypy --python-version 3.11` over `skills/autonomous-pdd/scripts` clean;
`validate-skill.py skills/autonomous-pdd` 0 errors / 0 warnings; `reuse
lint` REUSE 3.3 at 301/301 files. `tests/test-install.sh` fails 42/54 both
here and (per the record since step 1) before the branch: I verified `make`
is absent in this container, the suite drives `make install`, and the branch
touches no install path — CI, which runs `make test` with make present, is
unaffected.

**The one question this round exists for.** Is the branch ready for a human
to open the PR? Yes. The only unverified piece is the live `--e2e` suite,
and the limitation is recorded where a PR reviewer will see it: Docker is
missing in this container (I verified no `docker` binary and no socket;
`MISTRAL_API_KEY` is present, exactly as recorded), and the gap is stated in
the committed `summary.md` (step 4/5/6 and both final-round sections), in
`implementation/plan.md`'s Step 6 Limitations bullet, in every review
round's Not-checked line, and in the knowledge base's standing note that
the image build and live session are e2e-only. Everything runnable is green,
the protocol is coherent across scripts, templates, tests, fixtures, manuals
and knowledge base, and both previous rounds' fixes are in place and
verified at the code level.

Not checked: the live `--e2e` suite — Docker is missing in this container
(no `docker` binary, no socket; the harness API key is present), the
standing limitation. Its assertions were verified against the launcher's
rendered values, rule 7's line format, the suite's own helper and its
hermetic pinning cases.

Looks good. Ship.
