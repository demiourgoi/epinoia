# Idea honing: prevent context window exhaustion in autonomous-pdd

Autonomous requirements clarification for the rough idea in `rough-idea.md`
("Prevent context window exhaustion"). The base pdd skill asks one question
at a time to a user; this run is unattended, so each question is answered here
from the rough idea, the repository, and the research files under
`research/`, and every answer is marked **(researched)** (found in the code or
cited external sources) or **(assumed)** (judgement call, revisitable).

Note on the input: `rough-idea.md` ends mid-sentence at "Can we instead
detect". **(assumed)** The intended question is "can we instead detect
context exhaustion (rather than only scheduling fresh agent instances)?"; it
is answered in Q8.

## Q1. What is the concrete agent-instance lifecycle today: which agent configs exist, how many instances, when is a fresh instance spawned, and what state must be handed over through files?

**Answer (researched).** One container per run. The image entrypoint
(`skills/autonomous-pdd/scripts/run_manager.py:35,44-63`) execs a single
Vibe session: `vibe --agent pdd-manager --trust --output streaming
--output-dir /home/agent/.vibe --prompt-file …/manager-prompt.md
--max-turns 400`. The per-run generator
(`skills/autonomous-pdd/scripts/gen_container_config.py:44-87`) renders five
agent files from four templates into `{checkout_root}.run/vibe/agents/`:

- `pdd-manager.toml` — `agent_type = "agent"`, the session started by the
  entrypoint; the only committer.
- `pdd-architect.toml`, `pdd-coder.toml`, `pdd-reviewer-basic.toml`,
  `pdd-reviewer-advanced.toml` — `agent_type = "subagent"`; the reviewer file
  is one template rendered twice with different name/description/scope/model
  (`gen_container_config.py:56-87`). `max_subagents = 4` and
  `max_concurrent_subagents = 1` in `harness/vibe/config.toml.tpl:13-14`.

The Manager spawns subagents with the `agents_spawn` tool
(`pdd-manager.toml.tpl:300`); subagents cannot see the Manager's context
("Keep subagent prompts self-contained: subagents cannot see this
conversation", `manager-prompt.md.tpl` guardrails). So today every
delegation is in principle a spawn of a configured agent; the contexts that
grow without bound are (a) any single long-lived spawn that is driven through
many rounds inside one task, and (b) the Manager session itself, bounded only
by `--max-turns 400`. The rough idea's "same subagent for many review rounds"
corresponds to repeated spawns of the same agent config within one Manager
session; whether Vibe reuses a subagent session across spawns is a harness
detail the design must not depend on — the deterministic lever is the number
of delegations per agent config, which the Manager controls and which is
reconstructable from `git log` and the review files on resume.

All state handed between instances lives in files, never in conversation:
the PDD artifacts under `{project_dir}` (`rough-idea.md`, `idea-honing.md`,
`research/`, `design/`, `implementation/`, `summary.md`), the git history
(commit grammar, `interfaces.md:253`), and the host-side run directory
`{checkout_root}.run/` (`params.json`, `env.txt`, `vibe/logs/vibe.log`,
`vibe/export.json`). The Manager session state persists in
`/home/agent/.vibe` (mounted from `{checkout_root}.run/vibe/`); subagent
context does not survive outside the session. **(assumed)** A fresh instance
is therefore spawned exactly when the Manager issues a new `agents_spawn`
delegation, and the handover contract is "read the artifacts from disk" —
which is what the proposal makes explicit.

## Q2. Where do the two new parameters live, their exact names and spelling, validation rules, and are the defaults sensible against the existing budgets (design 5, per-step 5, final 3)?

**Answer (researched for the plumbing pattern; assumed for the new names
themselves).** The rough idea names them `max_coding_rounds_per_coder`
(default 2) and `max_review_rounds_per_reviewer` (default 3). Following the
existing `max_*_review_rounds` pattern exactly, they must be threaded through:

1. Host CLI flags `--max-coding-rounds-per-coder` and
   `--max-review-rounds-per-reviewer` on the same three scripts that take the
   review budgets — `scaffold_pdd.py:70-72`, `gen_container_config.py:123-125`,
   `launch_container.py:86-88` — with the same `positive_int` validation
   (integer >= 1, else argparse error / exit 2) and defaults 2 and 3.
   `create_project.py` deliberately does not take the budgets, so it does not
   take these either.
2. `summary.md` `## Project parameters` via `scaffold_pdd.py:87-107`
   (`render_summary`), as `- max_coding_rounds_per_coder: 2` etc.
3. `{checkout_root}.run/params.json` via `gen_container_config.py:398-404`,
   and the launcher drift guard `launch_container.py:270-300`
   (`check_generated_parameters`) must compare them, so a run directory
   generated with different values is refused (exit 2).
4. Container env vars `PDD_MAX_CODING_ROUNDS_PER_CODER` /
   `PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER` via `run_config.py:53-73` (`run_env`),
   printed in the generator's env-var table (`gen_container_config.py:273-320`)
   and passed with `docker run -e` by `launch_container.py`.
5. Template placeholders `{{max_coding_rounds_per_coder}}` /
   `{{max_review_rounds_per_reviewer}}` added to the `values` dict
   (`gen_container_config.py:355-364`) and used in `manager-prompt.md.tpl`
   and the agent templates, exactly like `{{max_design_review_rounds}}`
   today. `gen_container_config.py` already rejects unknown placeholders
   (`render_template`), so a forgotten template update fails loudly.

Sensibility vs the run's budgets (summary.md parameters: design 5, per-step
5, final 3): **(researched + assumed)** with per-step budget 5 (floor(5/2)=2
basic rounds + 3 advanced rounds), a reviewer refresh after 3 rounds means
the advanced reviewer is refreshed roughly once per step at the default
budget — bounded and cheap. A coder refresh after 2 coding rounds means the
coder is respawned at most a couple of times per step; implementation steps
are the longest single contexts (code + tests + full plan), so 2 is the
right order of magnitude. Both defaults are positive integers, keep every
loop bounded (they only *add* respawn points inside existing budgets), and
never change the commit grammar, so they are safe defaults. They must be
overridable per run, like the review budgets, because the e2e suite runs
with budgets of 1.

## Q3. How is each agent told to read the PDD artifacts (idea-honing, latest detailed design, implementation plan, summary.md, research on demand), given that the agent instruction templates are rendered per run?

**Answer (researched).** The templates under `skills/autonomous-pdd/harness/vibe/`
are rendered per run by `gen_container_config.py` (`render_template`,
placeholder substitution with `toml_escape` for agent files), so all
instructions must be added to the templates, not to generated files. Today
every agent template already says "Read `{project_dir}`/summary.md first" in
its Basic context block (asserted by `test-autonomous-pdd.sh` for all five
agents). The change adds to each template's Basic context an explicit
reading list: `summary.md` (project parameters + phases + codebase-summary
locations), `rough-idea.md`, `idea-honing.md` (latest), `design/detailed-design.md`
(latest; `design/detailed-design-r{J}.md` only for deltas), `implementation/plan.md`,
and `research/` on demand. Because `{{project_dir}}` is rendered per run, the
instruction stays correct for any branch. The Manager prompt
(`manager-prompt.md.tpl`) gets the same list in its Phase details, plus the
rule that a freshly spawned instance MUST read these before acting — that is
the handover mechanism of Q1 made explicit.

## Q4. Where are the locations of the relevant codebase summaries recorded in summary.md, and who writes them?

**Answer (researched).** The Architect owns codebase summaries: the architect
template step 2 says "You MUST record the summary paths in summary.md when
you create new ones" (`pdd-architect.toml.tpl`). This project's
`summary.md` therefore gains a `## Codebase summaries` section (appended by
this run's part-1 Architect) listing `/workspace/AGENTS.md` and the knowledge
base at `/workspace/.agents/summary/` (`index.md` first, then the files it
routes to for autonomous-pdd: `codebase_info.md`, `architecture.md`,
`components.md`, `interfaces.md`, `data_models.md`, `workflows.md` §9,
`dependencies.md`, `review_notes.md`), plus the test suites under
`tests/skills/autonomous-pdd/`. The Manager refreshes the summary at the end
of the run (manager prompt phase 6, "Refresh the codebase summary yourself
with the codebase-summary skill"), so the locations stay current. The
section must be appended below `## Project parameters`, which stays
byte-identical.

## Q5. How are reviewers told to read all previous review rounds for the same artifact?

**Answer (researched).** Review rounds are separate artifacts with separate
numbering sequences (reviewer template step 1: "keep design review rounds,
step review rounds, and final review rounds in their separate sequences"):
`design/detailed-design-review-v{n}.md`, `implementation/step-{m}-review-v{n}.md`,
`summary-review-v{n}.md`, with rebuttals `…-rebuttal.md`. The template already
requires reading the same-round rebuttal (step 4). The change extends step 1
/ step 3 of `pdd-reviewer.toml.tpl`: before writing round n, list and read
**all** previous review files for that artifact (`-v1..v{n-1}`) and their
rebuttals, so findings are not repeated across rounds and the review trail is
continuous across a reviewer respawn. Since a respawned reviewer has empty
context, reading the previous rounds from disk is exactly the handover.

## Q6. Evaluate: does the proposal make sense (two Architect instances; coder/reviewer respawn after N rounds; fresh coder+reviewer for the final review; Manager not refreshed)?

**Answer (researched on the mechanics, assumed on the judgement).** Yes. The
mechanics support it: the Manager is the only long-lived context and it only
exchanges short messages with subagents plus commits; all durable state is
already file-based (Q1), so splitting the Architect into "summary + honing +
research" and "design + review rounds" loses nothing — each instance reads
the artifacts the previous one wrote. This very run is split that way (part
1: requirements + research; part 2: design), which validates the split
ergonomically. Respawning the coder after `max_coding_rounds_per_coder`
rounds and reviewers after `max_review_rounds_per_reviewer` rounds bounds
every subagent context by construction. Starting the final review with fresh
coder and reviewer is consistent, since the final review covers the whole
branch. Not refreshing the Manager is sound because its per-round input is
bounded (verdict + review file + short reports) and its own bound is
`--max-turns 400`; if a run needs more, resume via the launcher reconstructs
from git. **(assumed)** One caveat the design must carry: respawn counts are
per agent *config* within a run and must be reconstructed from the git
history / review files on resume, so the Manager tracks them as derived
state, not as context state.

## Q7. Evaluate: are the proposed default values (2 and 3) sensible?

**Answer (assumed, reasoned from the budgets).** Yes — see Q2. 2 coding
rounds per coder and 3 review rounds per reviewer are below or equal to the
default per-step review budget (5) and the final budget (3), so at default
budgets every loop still completes with at most one respawn, contexts stay
small, and no budget is wasted. They are parameters, not constants, so
tight-budget runs (e2e uses 1) can set them to 1.

## Q8. Evaluate: can context exhaustion be detected instead of, or in addition to, being scheduled? What does the Vibe harness expose (context window, auto-compaction, session logs), and why is a deterministic schedule the better default?

**Answer (researched for what the harness exposes; assumed for the
conclusion).** What the run exposes today:

- Per-model limits are config, not telemetry: only the `reviewer-advanced`
  preset sets `max_context_length = 1000000` and `auto_compact_threshold =
  800000` (`harness/vibe/config.toml.tpl:36-37`; AGENTS.md rule 10 explains
  the 1M window minus 128k max output). Vibe auto-compacts a session when its
  input tokens cross the threshold — compaction already happens silently and
  is lossy (summarization), which is precisely the degradation the rough idea
  wants to avoid, not a signal.
- Session observability is post-hoc: `log_level = "DEBUG"` writes
  `{checkout_root}.run/vibe/logs/vibe.log`, and `vibe/export.json` records
  token usage and stop reason, but these land in the run's Vibe home and are
  not a per-subagent, mid-session, deterministic signal the Manager can read
  from inside its own session before deciding to respawn.
- The only hard bounds in the run are `--max-turns 400` for the Manager
  session (`run_manager.py:35`) and the `max_*_review_rounds` parameters.

There is no reliable in-session API for "current context usage of subagent
X" that the Manager could poll; token counting is provider/model-specific
(the advanced reviewer's 1M window differs from the others), and reading the
log between spawns would couple the workflow to log format. A round-count
schedule, in contrast, is deterministic, hermetically testable, independent
of tokenizers, and resume-safe because round numbers are derivable from the
review files and the commit grammar. **(assumed conclusion)** Scheduled
respawn is therefore the default mechanism; detection can only be a
best-effort *additional* trigger later (e.g. the Manager grepping
`export.json`/log token counts between rounds), and the design should leave a
seam for it without making the default depend on it. External evidence that
long contexts degrade model performance (lost-in-the-middle, context rot)
and that file-based handover to fresh subagents is the standard mitigation is
in `research/context-degradation-and-mitigations.md`.

## Q9. Compatibility: do the existing generated config, summary parameters, scaffold templates, launcher validation, existing runs, and the commit grammar keep working?

**Answer (researched).** The change is additive along an existing extension
seam, so yes, with two explicit consequences:

- New optional flags with defaults on `scaffold_pdd.py`,
  `gen_container_config.py`, `launch_container.py`: existing invocations
  without the flags produce the same behavior with defaults 2 and 3.
- `params.json` gains two fields; the drift guard compares field-by-field
  (`launch_container.py:282-298`), so a run directory generated before the
  change lacks the fields and the launcher refuses it (exit 2, naming the
  field) — the documented remedy is to re-run `gen_container_config.py` with
  the same parameters, which is the existing resume procedure
  (`SKILL.md` troubleshooting "the run directory was generated with different
  parameters"). Existing in-flight runs therefore resume after a regenerate;
  no git history is affected.
- The commit grammar (`PDD design for {branch}`, …, `PDD summary update`) is
  unchanged; resume keeps working because phase reconstruction keys off it.
- Generated agent files and `manager-prompt.md` change (new placeholders
  render), so the golden fixtures under
  `tests/skills/autonomous-pdd/fixtures/golden-run/` must be regenerated and
  the template-content assertions in `test-autonomous-pdd.sh` extended.
- `summary.md` `## Project parameters` gains two lines via `render_summary`;
  the section is still written by `scaffold_pdd.py` at scaffold time, and
  existing summaries keep their current lines (the new lines appear on the
  next scaffold; the Manager appends below the section, never inside it).

## Q10. What is the testing and CI impact (tests/ suites covering autonomous-pdd, the e2e suite, Makefile targets)?

**Answer (researched).** Coverage today:

- `tests/skills/autonomous-pdd/test-autonomous-pdd.sh` (hermetic, 1924 lines,
  stubbed `docker`): verdict grammar, `create_project.py`, `scaffold_pdd.py`
  (summary.md parameter lines asserted at lines 611-638), `gen_container_config.py`
  (run-dir layout and `params.json` fields at 771-778, golden-file comparison
  at 781-789, env-var table at 966-977, template structure asserts at 905-963),
  `launch_container.py` (drift guard at 1367-1384, env passing at 1249-1253).
- `tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh` (live; needs Docker
  + `MISTRAL_API_KEY`, runs only under `tests/run.sh --e2e`): builds the image,
  runs the real SOP against a fixture repo, asserts artifacts, the commit
  grammar, `PDD_*` env in the container, and `export.json`.
- `tests/test-install.sh` covers install placement of the skill.
- `tests/run.sh` discovers `test-*.sh` under `tests/`; `test-e2e*` only with
  `--e2e`. CI (`.github/workflows/tests.yml`) runs `make test` (hermetic);
  `make test-e2e` is intentionally not in CI.
- Makefile: `make test` = `lint` (ruff check + format --check over
  `skills/autonomous-pdd/scripts`) + `typecheck` (mypy 3.11) + `tests/run.sh`;
  `make test-e2e` adds live suites.

Impact of this change: extend the hermetic suite with cases for the two new
flags (defaults recorded in summary.md/params.json/env table, positive_int
rejection, drift-guard refusal), regenerate `fixtures/golden-run/`, and add
template-content assertions for the new "read the PDD artifacts" and
"read all previous review rounds" instructions; the e2e suite needs no
structural change (it already dumps `PDD_*` env and checks the commit
grammar) but should assert the two new env vars. `make lint`/`typecheck`
cover the modified scripts; no new dependencies.
