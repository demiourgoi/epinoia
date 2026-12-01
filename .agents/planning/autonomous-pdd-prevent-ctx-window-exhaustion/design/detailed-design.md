# Detailed Design: prevent context-window exhaustion in autonomous-pdd

Target of the change: the `autonomous-pdd` skill in the epinoia repository
(`skills/autonomous-pdd/`). All repository paths below are relative to the
epinoia checkout. PDD artifact names (`summary.md`, `idea-honing.md`,
`research/`, `design/`, `implementation/`) are relative to the run's PDD
project directory, written `{project_dir}` (in the container:
`/workspace/.agents/planning/{branch}`). This document is standalone: every
requirement and research finding it relies on is inlined here.

## Overview

### Problem statement

One autonomous-pdd run drives the same subagent configs through many review
rounds and long tasks. The container entrypoint starts a single long-lived
Manager Vibe session (`vibe --agent pdd-manager --max-turns 400`), and the
Manager spawns `pdd-architect`, `pdd-coder`, `pdd-reviewer-basic`, and
`pdd-reviewer-advanced` subagents via `agents_spawn`. Subagents cannot see
the Manager's context, and only what a subagent writes to `/workspace`
survives it. Today the number of delegations per agent config is unbounded
within a run (bounded only indirectly by the review budgets), so a single
subagent context can accumulate across many rounds of a long task. Long
contexts degrade model performance (see Appendix B), and the harness's
auto-compaction, when it triggers, is lossy summarization — not a control.

The PDD artifacts are already a durable handover medium: `{project_dir}`
(`rough-idea.md`, `idea-honing.md`, `research/`, `design/`,
`implementation/`, `summary.md`), the git history (commit grammar), and the
host-side run directory. The design makes that medium the explicit handover
mechanism and bounds every subagent context by construction, by respawning
fresh instances of the subagent configs on a deterministic schedule.

### Solution in one paragraph

Add two run parameters, `max_coding_rounds_per_coder` (default 2) and
`max_review_rounds_per_reviewer` (default 3), threaded through the host
scripts exactly like the existing `max_*_review_rounds` budgets. The
Manager splits the Architect into two instances (preparation, then
design/review-rebuttals/plan), retires and respawns the Coder after
`max_coding_rounds_per_coder` coding rounds and each Reviewer config after
`max_review_rounds_per_reviewer` review rounds, and starts the final review
with a fresh Coder and Reviewer. The Manager itself is not refreshed. Every
spawned instance — fresh or not — is instructed to read the PDD artifacts
from disk in a fixed order before acting, reviewers read all previous review
rounds, and the locations of the codebase summaries are recorded in
`summary.md`. Respawn counters are derived from the committed artifacts
(review files, commit grammar), so they survive respawn and resume.

## Detailed Requirements

Consolidated from the requirements clarification (10 question/answer pairs,
each researched against the code or marked as an assumption). Requirement
IDs are used throughout this document.

| ID | Requirement | Basis |
| --- | --- | --- |
| R1 | Two instances of `pdd-architect` per run, same config: instance 1 does the codebase summary, autonomous requirements clarification, and research; instance 2 (fresh context) writes the detailed design, performs design-review rebuttals/revisions, and writes the implementation plan. Implemented as two separate `agents_spawn` delegations, not a new agent config. | rough idea; researched |
| R2 | The Coder is replaced by a fresh instance with empty context after `max_coding_rounds_per_coder` coding rounds. New parameter, default 2, positive-int validated, overridable per run. | rough idea; name assumed |
| R3 | Each Reviewer (per reviewer config) is replaced after `max_review_rounds_per_reviewer` review rounds. New parameter, default 3. | rough idea; name assumed |
| R4 | The final review starts with a fresh Coder and a fresh Reviewer, under the same limits (the final loop is still bounded by `max_final_review_rounds`, and the respawn limits still apply inside it). | rough idea |
| R5 | The Manager is not refreshed: it only exchanges short messages with subagents and commits; its own bound stays `--max-turns 400`; resume via the launcher reconstructs it from git. The Manager relies on the detailed design and the implementation plan for the PR summary. | rough idea; researched |
| R6 | Every agent is instructed to read, before acting, the latest `summary.md`, `rough-idea.md`, `idea-honing.md`, `design/detailed-design.md` (canonical; `-r{J}` revisions only for deltas), `implementation/plan.md` when it exists, and the `research/` files on demand. Instructions live in the rendered templates, not in generated files. | rough idea; researched |
| R7 | The locations of the relevant codebase summaries are recorded in `summary.md` (a `## Codebase summaries` section appended below `## Project parameters`, which stays byte-identical). The Architect records paths when it creates summaries; the Manager refreshes the summary at the end of the run. | rough idea; researched |
| R8 | Reviewers read all previous review rounds for the artifact they review: every `<stem>-v{1..n}.md` and every `<stem>-v{k}-rebuttal.md` (`k <= n`), not only the latest rebuttal. | rough idea; researched |
| R9 | The two new parameters are threaded exactly like `max_design_review_rounds`: CLI flags on `scaffold_pdd.py`, `gen_container_config.py`, `launch_container.py` (not `create_project.py`); `summary.md` `## Project parameters` lines; `{checkout_root}.run/params.json` keys + launcher drift guard; container env vars; template placeholders. Validation mirrors `positive_int` (integer >= 1, else exit 2). | researched plumbing; names assumed |
| R10 | Respawn counts are per agent config per run and are reconstructable from the review files and the commit grammar on resume; the Manager treats them as derived state, never as context state. | assumption, reasoned |
| R11 | Compatibility: additive only. Existing invocations without the new flags behave as before with defaults 2 and 3; the commit grammar is unchanged; a pre-change run directory is refused by the drift guard (exit 2, naming the field) until `gen_container_config.py` is re-run — the documented resume path. | researched |
| R12 | Scheduled respawn is the default mechanism. Detection of context pressure is not a default trigger: the harness exposes no reliable per-subagent, in-session context-size signal (only config-level limits and post-hoc logs/export), and compaction is lossy. A detection trigger may be added later behind a seam. | researched + assumed conclusion |

### Accepted answers to the rough idea's "Evaluate" questions

1. **Does this make sense?** Yes. All durable state in a run is already
   file-based (PDD artifacts, git history, run directory); subagents cannot
   see the Manager's context and return minimal text, so splitting the
   Architect and respawning Coder/Reviewer instances loses nothing — each
   fresh instance reads what the previous one wrote. Not refreshing the
   Manager is sound because its per-round input is bounded (verdict + review
   file + short report) and its session is bounded by `--max-turns 400`.
2. **Are 2 and 3 sensible defaults?** Yes. With the default per-step review
   budget of 5 (floor(5/2) = 2 basic + 3 advanced rounds), a reviewer
   refresh after 3 rounds means the advanced reviewer is refreshed about
   once per step; a coder refresh after 2 coding rounds bounds the longest
   contexts (code + tests + plan) at a couple of spawns per step. Both are
   below or equal to the budgets, add respawn points inside existing loops
   only, never change the commit grammar, and remain overridable (the e2e
   suite runs with budgets of 1 and can set these to 1).
3. **"Can we instead detect …"** (the rough idea ends mid-sentence; read as
   "can we instead detect context exhaustion"). No reliable in-session
   signal exists today: per-model limits are config (`max_context_length` /
   `auto_compact_threshold`, set only on the `reviewer-advanced` preset at
   1,000,000 / 800,000), auto-compaction is silent and lossy, and token usage
   lands post-hoc in `{checkout_root}.run/vibe/logs/vibe.log` and
   `vibe/export.json`, not in a per-subagent API the Manager can poll. A
   round-count schedule is deterministic, tokenizer-independent,
   hermetically testable, and resume-safe. Detection stays a possible later
   additional trigger, not the default (R12).

## Architecture Overview

### Run architecture (what exists and what changes)

```mermaid
graph TB
    subgraph HOST[Host]
        OP[Operator / host agent] -->|runs scripts| SC[scaffold_pdd.py<br/>+ new flags] 
        OP --> GC[gen_container_config.py<br/>+ new flags] -->|writes| RUN["{checkout_root}.run/<br/>params.json (+2 keys, host-only)<br/>env.txt mode 600<br/>vibe/ = config.toml, agents/*.toml,<br/>manager-prompt.md (rendered, +2 placeholders)"]
        OP --> LC[launch_container.py<br/>+ new flags, drift guard +2 fields] -->|"docker run -d, -e PDD_* (+2), -v …"| DK[Docker daemon]
    end
    subgraph CONT[Container autonomous-pdd:latest]
        EP[ENTRYPOINT run_manager.py<br/>unchanged] -->|"exec vibe --agent pdd-manager<br/>--max-turns 400, NOT refreshed"| MGR[Manager session<br/>counts rounds per agent config,<br/>respawns subagents on schedule]
        MGR -->|agents_spawn instance 1| A1[pdd-architect #1<br/>summary + honing + research]
        MGR -->|agents_spawn instance 2| A2[pdd-architect #2<br/>design + rebuttals + plan]
        MGR -->|agents_spawn instance k<br/>retire after max_coding_rounds_per_coder| C[pdd-coder instance k]
        MGR -->|agents_spawn instance j<br/>retire after max_review_rounds_per_reviewer| RB[pdd-reviewer-basic instance j]
        MGR -->|agents_spawn instance j| RA[pdd-reviewer-advanced instance j]
        MGR -->|"final review: fresh C + RA"| FR[final review loop]
    end
    A1 & A2 & C & RB & RA -->|write artifacts| WS[/"workspace = checkout, live-mounted rw<br/>{project_dir} = PDD artifacts<br/>git history = commit grammar"/]
    MGR -->|verdict.py + git add -f + git commit| WS
```

The only long-lived context is the Manager session; every subagent instance
is bounded by the respawn schedule. All handover state crosses instance
boundaries through `{project_dir}` and git, never through conversation.

### Subagent respawn / handover flow

```mermaid
sequenceDiagram
    participant M as Manager session (long-lived, counts rounds)
    participant OLD as current subagent instance (context about to be dropped)
    participant D as disk: {project_dir} + git log
    participant NEW as fresh instance (empty context)
    M->>M: round counter for this agent config >= limit?
    alt counter reached limit (or final review start, or architect split point)
        M->>OLD: let the current delegation finish, commit its artifact
        Note over M,OLD: retire OLD, its context is discarded
        M->>NEW: agents_spawn: self-contained message naming instance ordinal,<br/>rounds served, exact input/output files, acceptance checks
    else counter below limit
        M->>OLD: next delegation to the same instance
    end
    NEW->>D: read in order: summary.md → git log/status → rough-idea.md →<br/>idea-honing.md → design/detailed-design.md → implementation/plan.md →<br/>all previous <stem>-v*.md reviews + <stem>-v*-rebuttal.md → research/ on demand<br/>→ codebase summaries listed in summary.md
    NEW->>D: write its artifact (design / plan / review-v{n} / rebuttal / code)
    NEW-->>M: minimal text result (path + verdict), context discarded at respawn
    M->>D: verdict.py on review files, git add -f {project_dir}, git commit (grammar)
    Note over M,D: counters are derivable from review files + commits, so resume reconstructs them
```

### Component relationships (which script owns which piece)

```mermaid
flowchart LR
    SC["scaffold_pdd.py<br/>owns: summary.md ## Project parameters lines"] -->|renders| SM[summary.md]
    GC[gen_container_config.py<br/>owns: values dict, placeholder rendering,<br/>env-var table, params.json, run dir] -->|imports| RC[run_config.py<br/>owns: run_env contract, run_dir_for,<br/>project_dir_for, mount mapping]
    GC -->|renders templates| TPL[harness/vibe/*.tpl<br/>own: all agent instructions,<br/>respawn protocol, reading lists]
    GC -->|writes| RUN[(" {checkout_root}.run/ ")]
    LC[launch_container.py<br/>owns: drift guard check_generated_parameters,<br/>docker run -e via run_env, mounts, report] -->|imports| RC
    LC -->|reads| RUN
    RM[run_manager.py<br/>owns: session start, unchanged] -->|execs| V[vibe --agent pdd-manager]
    V -->|reads rendered| RUN
    V -->|spawns, counts, respawns| SUB[subagent instances]
    SUB -->|write| ART["{project_dir} artifacts"]
    V -->|commits via grammar| ART
    VD[verdict.py<br/>unchanged] -->|ship/fix| V
```

## Components and Interfaces

Deterministic logic lives in `scripts/`, instructions live in
`harness/vibe/` templates; nothing is reimplemented in prose elsewhere.

### C1. Host CLI parameters and validation

Exact names (spelling is contractual):

| Surface | Name |
| --- | --- |
| Parameter | `max_coding_rounds_per_coder` (default `2`), `max_review_rounds_per_reviewer` (default `3`) |
| CLI flags (on `scaffold_pdd.py`, `gen_container_config.py`, `launch_container.py`) | `--max-coding-rounds-per-coder`, `--max-review-rounds-per-reviewer` |
| Validation | the existing `positive_int` rule in each script: integer >= 1, else argparse error, exit 2 |
| `summary.md` `## Project parameters` lines (written by `scaffold_pdd.py` `render_summary`, inserted after `max_final_review_rounds`) | `- max_coding_rounds_per_coder: 2` / `- max_review_rounds_per_reviewer: 3` |
| `params.json` keys (written by `gen_container_config.py`) | `"max_coding_rounds_per_coder"`, `"max_review_rounds_per_reviewer"` |
| Launcher drift guard (`check_generated_parameters` `given` dict) | same two keys; mismatch or missing field → exit 2 naming the field |
| Container env vars (`run_config.py` `run_env`, appended after `PDD_MAX_FINAL_REVIEW_ROUNDS`) | `PDD_MAX_CODING_ROUNDS_PER_CODER`, `PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER` |
| Generator stdout env-var table rows | `PDD_MAX_CODING_ROUNDS_PER_CODER` / `PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER` with rendered values |
| Template placeholders (added to the `values` dict in `gen_container_config.py`) | `{{max_coding_rounds_per_coder}}`, `{{max_review_rounds_per_reviewer}}` |

`create_project.py` intentionally does not take the budgets and does not
take these either. `render_template` already rejects unknown placeholders,
so a template that uses one without a `values` entry fails loudly at
generation time (exit 3).

### C2. params.json / env contract

`run_config.py::run_env` gains two parameters and returns, in this stable
order: `PDD_PROJECT_DIR`, `PDD_CHECKOUT`, `PDD_BRANCH`, `PDD_RO_PATHS`,
`PDD_MAX_DESIGN_REVIEW_ROUNDS`, `PDD_MAX_IMPL_STEP_REVIEW_ROUNDS`,
`PDD_MAX_FINAL_REVIEW_ROUNDS`, `PDD_MAX_CODING_ROUNDS_PER_CODER`,
`PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER`. `gen_container_config.py` prints them
in its env-var table and writes `params.json` (host-only, `json.dumps`
indent 2, sorted keys). `launch_container.py` passes them with
`docker run -e` via the same `run_env` call and compares them in the drift
guard. `run_manager.py` is unchanged: it reads only `PDD_CHECKOUT` and
`PDD_RO_PATHS`; the Manager reads the budgets from the rendered prompt and
`summary.md`, the subagents from their rendered agent files.

### C3. Rendered agent templates and their new instructions

All instructions are added to the templates under
`skills/autonomous-pdd/harness/vibe/`, never to generated files. **Every**
rendered file — `manager-prompt.md.tpl` and all four agent templates
(`pdd-manager.toml.tpl`, `pdd-architect.toml.tpl`, `pdd-coder.toml.tpl`,
`pdd-reviewer.toml.tpl`, the latter rendered twice as the two reviewer
variants, giving five agent files) — gains the list in its Basic context,
with a single home per file: after the existing
"Read `{project_dir}`/summary.md first" line in the four agent templates,
and after the "Project parameters: {{project_dir}}/summary.md
(`## Project parameters`)" line in `manager-prompt.md.tpl` (whose Basic
context has no "Read … first" line):

- the handover reading list (fixed order, see Data Models D4) plus one
  sentence: "You may be a fresh instance respawned mid-run; reconstruct
  your state from these files and `git log`, never from conversation."
- a "Respawn limits" line rendering both new placeholders —
  `{{max_coding_rounds_per_coder}}` and `{{max_review_rounds_per_reviewer}}`
  — next to the review budgets. (Today only `manager-prompt.md.tpl`,
  `pdd-manager.toml.tpl`, and `pdd-reviewer.toml.tpl` render `{{max_*}}`
  budgets; the architect and coder templates gain the line.)

- `manager-prompt.md.tpl` and `pdd-manager.toml.tpl` (they must keep
  byte-identical workflow mermaid diagrams — a test asserts it):
  - Basic context "Review budgets" line extended with: respawn the Coder
    after `{{max_coding_rounds_per_coder}}` coding rounds and each Reviewer
    config after `{{max_review_rounds_per_reviewer}}` review rounds; start
    the final review with a fresh Coder and Reviewer.
  - New "Instance respawn protocol" subsection (deterministic rules, see
    C5) in Phase details; Phase 1 split into delegation 1a (codebase
    summary if missing, idea honing, research) and 1b (detailed design),
    both to `pdd-architect`, with the single `PDD design for {branch}`
    commit after 1b returns; the workflow mermaid annotated with respawn
    points (architect split, coder respawn, reviewer respawn, fresh
    final-review pair).
  - Phase 6 (closing summary): before writing `## PR summary`, re-read the
    latest `design/detailed-design.md` and `implementation/plan.md` **from
    disk** and derive the PR summary from those files, not from session
    memory (R5); a resumed Manager must not write it from what its own
    session happens to remember.
  - In `pdd-manager.toml.tpl` (which has `## Steps` 1-8, no Phase details)
    the same content has named homes: the protocol's counting/reconstruction
    constraints go in Step 1, the retirement/spawn rules in the loop steps
    3-5, and the phase-6 re-read rule in Step 6 beside the existing
    `## PR summary` constraint.
- `pdd-architect.toml.tpl`: Overview and Step 1 note that the Manager
  spawns two instances (preparation, then design/rebuttals/plan) and that
  each instance must first reconstruct the phase from `summary.md` +
  `git log`; the note also states that instance 2 may assume preparation is
  complete once the `PDD design for {branch}` commit — or the
  `pdd-architect` line in the `## Respawn log` (C5 rule 7) — exists; Step 6
  (review rebuttals) additionally requires reading
  `design/detailed-design-review-v{1..n}.md` and their
  `-rebuttal.md` files, and the previous design revision
  `design/detailed-design-r{J}.md` for deltas.
- `pdd-coder.toml.tpl`: Step 1 reading list includes all previous
  `implementation/step-{m}-review-v*.md` and `summary-review-v*.md` plus
  rebuttals when the task is a fix round; note that a fresh coder instance
  may be spawned mid-step-loop and must reconstruct step m and round n
  from the plan and the review files.
- `pdd-reviewer.toml.tpl`: Step 1 extended — before writing round n, list
  and read **all** previous review files for the same artifact sequence
  (`<stem>-v1..v{n-1}.md`) and **all** their rebuttals
  (`<stem>-v{k}-rebuttal.md`), where `<stem>` is
  `design/detailed-design-review`, `implementation/step-{m}-review`, or
  `summary-review`; Step 4 (account for rebuttals) extended from "the same
  round" to "every previous round's rebuttal"; Step 5 requires the review
  file's first line to be `Reviewer: {reviewer_name}` (`pdd-reviewer-basic`
  or `pdd-reviewer-advanced`, rendered per variant), because C5 rule 2
  attributes each round to a reviewer config by that line. This is exactly
  the respawn handover: a respawned reviewer with empty context gets the
  whole review trail from disk, and a respawned Manager rebuilds the
  reviewer counters from it.
- `config.toml.tpl`: unchanged (model presets, `max_subagents = 4`,
  `max_concurrent_subagents = 1`, global tool policy all stay; the
  `reviewer-advanced` 1M/800k preset stays per repo rule 10).

### C4. summary.md project-parameter lines

`scaffold_pdd.py::render_summary` inserts two entries after
`max_final_review_rounds`, so a scaffolded `## Project parameters` reads:

```
- max_design_review_rounds: 5
- max_impl_step_review_rounds: 5
- max_final_review_rounds: 3
- max_coding_rounds_per_coder: 2
- max_review_rounds_per_reviewer: 3
```

Agents append below the section and never inside it, so the section stays
byte-identical after scaffold (a test asserts the section's first line and
each line). A `## Codebase summaries` section (R7) is appended by the
Architect below the parameters; for this run it lists the repo's
`AGENTS.md` and the knowledge base under `.agents/summary/` plus the
autonomous-pdd test suites.

### C5. The Manager's respawn protocol (deterministic rules)

The protocol is prompt logic in the rendered Manager prompt/agent file; it
is deterministic and reconstructable from disk, and rule 7 makes every
respawn observable in `summary.md`:

1. **Instance naming.** Each `agents_spawn` message names the instance:
   `pdd-architect` instance 1 (preparation) or 2 (design/rebuttals/plan);
   `pdd-coder` instance k; `pdd-reviewer-basic` / `pdd-reviewer-advanced`
   instance j. The ordinal is `1 + (number of `## Respawn log` lines already
   recorded for that agent config)`: the Manager appends the retiring
   instance's line (rule 7) **before** spawning the fresh one, so per config
   the ordinals are exactly 1, 2, 3, … — strictly increasing and never
   repeating, at rule-3 retirements and at rule 4's forced final-review
   reset alike — and the value reconstructs on resume exactly like the
   counters (rule 2), because the log lines are committed or dirty-visible.
   (`run_total` still exists for rule 2's since-last-respawn subtraction;
   it no longer feeds ordinals.) The message also states the rounds the
   previous instance served, the exact input files (the handover read list,
   D4), the output file(s), and the acceptance checks.
2. **Counters (derived state, never context state).** Rule 2's counts are
   per-run totals. The since-last-respawn value that rule 3 compares against
   the limit is `run_total − (sum of the rounds recorded for retired
   instances of that config in the `## Respawn log`, rule 7)`, so the log
   is part of the counter state on resume.
   - Coder coding-round counter C (run total): +1 for each
     `PDD implementation step {m}` commit (one coder delegation), **plus +1
     per existing `implementation/step-{m}-review-v{n}-rebuttal.md` or
     `summary-review-v{n}-rebuttal.md`** (committed or merely dirty in the
     working tree). The rebuttal file is the fix-round event because it is
     1:1 with coder fix delegations: every fix+rebuttal delegation writes
     exactly one (the Manager prompt's phases 4-5 and the coder template's
     step 2 require it also for rejected findings), a budget-exhausted final
     round writes none, a `verdict.py` exit-1 round that the judgment
     fallback decides as fix writes one, and a failed/empty delegation
     writes none. `design/detailed-design-review-v{n}.md` rebuttals
     (`design/detailed-design-review-v{n}-rebuttal.md`) **never** count
     toward C: their fix rounds are Architect delegations, not coder ones.
     `verdict.py` is not part of C's reconstruction.
   - Reviewer counter R per reviewer config (run total): +1 per review file
     that config authored, read off the file's own author line. Every review
     file's first line is `Reviewer: pdd-reviewer-basic` or
     `Reviewer: pdd-reviewer-advanced` (C3, the reviewer template's step 5),
     so a review is attributed to the config that line names, in every loop
     and at every round number, and never by arithmetic on `n`: the advanced
     loop continues the basic loop's round numbering, so a basic loop that
     ships before its allocation is used up hands the advanced reviewer a
     round number the basic allocation also covers — with
     `max_impl_step_review_rounds = 5`, a step whose basic review ships at
     round 1 has its round-2 review written by the advanced reviewer, while
     `floor(5/2) = 2` would name the basic config. Reconstruct R by listing
     the review files and reading each one's first line. A review file
     without that first line predates this rule: count it for the reviewer
     the numbering split gives it (`n <= floor(max_impl_step_review_rounds/2)`
     → basic) and record that attribution plus the missing line in
     `summary.md` as a judgement call, because the split is a fallback only
     — it cannot separate a basic round from an advanced round that
     continued the numbering.
   - Architect: no numeric counter — the split keys on the
     `PDD design for {branch}` commit plus the rule-7 log marker: if the
     commit exists, both architect instances are done; if it does not and
     the `## Respawn log` contains no `pdd-architect instance 1 retired`
     line (committed **or** dirty), spawn instance 1 — 1a is incomplete or
     never started, and re-delegating 1a is safe because honing appends
     Q/A pairs and research appends one file per topic; if the log line is
     present but the commit is not, spawn instance 2 (1a done, 1b
     interrupted — phase 0 finishes and commits 1b's work as the design
     commit, creating it).
3. **Retirement.** Before each delegation: if the config's counter has
   reached its limit, retire the current instance (let the in-flight
   delegation finish and be committed first — never retire mid-delegation),
   reset the counter to 0, and spawn a fresh instance. Otherwise delegate
   to the current instance.
4. **Final review.** At the start of the final review loop, reset C and the
   advanced reviewer's R to 0 and spawn a fresh `pdd-coder` and
   `pdd-reviewer-advanced`, even if their counters are below the limits.
   The loop remains bounded by `max_final_review_rounds`; the respawn
   limits still apply inside it.
5. **Handover.** Nothing in-context transfers. The handover is (a) the
   self-contained delegation message and (b) the on-disk artifacts read in
   the D4 order. The retiring instance writes its artifact before
   retirement; the Manager commits it with the phase grammar.
6. **Review-trail naming (so a respawn cannot lose it).** For an artifact
   with stem `<stem>` (`design/detailed-design-review`,
   `implementation/step-{m}-review`, `summary-review`): round n's review is
   `<stem>-v{n}.md`; the rebuttal to round n is `<stem>-v{n}-rebuttal.md`.
   Every round and rebuttal is committed with `PDD design review round {n}`
   / `PDD code review step {m} round {n}` / `PDD final review round {n}`.
   A fresh reviewer instance lists `<stem>-v*.md` and
   `<stem>-v*-rebuttal.md`, reads them all (mandatory: at minimum
   `<stem>-v{n-1}-rebuttal.md` before writing round n), and takes the next
   free `v{n}`. Because the trail is files + commits, respawn and resume
   cannot lose it.
7. **On-disk trace.** At every retirement/respawn the Manager appends one
   line to a `## Respawn log` section of `summary.md` (appended below
   `## Project parameters`, via the existing `git add -f {project_dir}`):
   `- {agent_config} instance {ordinal} retired after {rounds} round(s)`.
   One round = one delegation for every config, including the architect: at
   the 1a→1b boundary the Manager appends
   `- pdd-architect instance 1 retired after 1 round(s)` when 1a returns
   (the line is visible as a dirty change on resume) and it rides the
   `PDD design for {branch}` commit; the split is unconditional, so this
   line is deterministic in every run. For coder/reviewer respawns the line
   rides the same grammar commit as the round that triggered it; the
   final-review fresh pair's two lines are appended at loop start and ride
   the first `PDD final review round {n}` commit. With both limits at 1,
   every live run records at least the final-review pair (rule 4 / R4), so
   the protocol is observable in the artifacts, not only in the prompt. On
   resume the Manager cross-checks the log against the counters
   reconstructed per rule 2 (run total minus logged retired rounds); a
   mismatch is a judgement call recorded in `summary.md`.

### C6. Docs

- `skills/autonomous-pdd/SKILL.md`: Parameters section gains the two
  parameters (defaults 2 and 3); Steps 2 and 3 command lists gain the two
  flags on `scaffold_pdd.py`, `gen_container_config.py`,
  `launch_container.py`; Examples gain them; a Pitfall notes that the
  respawn limits are parameters like the budgets.
- `skills/autonomous-pdd/README.md`: Parameters table gains two rows; the
  "Parameters govern" note extended; the "Review loops" section gains a
  short "Instance respawn" paragraph.
- `.agents/summary/interfaces.md` (env-var table, script rows) and
  `.agents/summary/data_models.md` (`params.json` fields) updated to match.
  `AGENTS.md` rules 14-19 are unchanged: the run-directory contract, tool
  policy, Vibe pin, and commit grammar do not change.

### C7. Script ownership summary

| File | Owns in this change |
| --- | --- |
| `scripts/scaffold_pdd.py` | the two CLI flags; the two `render_summary` entries (summary.md parameter lines) |
| `scripts/gen_container_config.py` | the two CLI flags; two `values[...]` entries; two env-table rows; two `params` keys; renders all templates |
| `scripts/run_config.py` | `run_env` signature + the two `PDD_MAX_*` entries |
| `scripts/launch_container.py` | the two CLI flags; two `given` fields in `check_generated_parameters`; `-e` passing via `run_env` |
| `scripts/create_project.py`, `run_manager.py`, `verdict.py`, `git_identity.py`, `build_image.py`, `setup.py` | unchanged |
| `harness/vibe/manager-prompt.md.tpl`, `harness/vibe/agents/*.tpl` | all new agent instructions: reading lists, respawn protocol, read-all-previous-rounds, two-architect split |
| `harness/vibe/config.toml.tpl` | unchanged |
| `SKILL.md`, `README.md`, `.agents/summary/{interfaces,data_models}.md` | documentation of the new parameters and env vars |

## Data Models

### D1. Run parameters record (`{checkout_root}.run/params.json`, host-only)

`json.dumps(params, indent=2, sort_keys=True) + "\n"`; keys:

| Key | Type | Example |
| --- | --- | --- |
| `project_git_branch` | string | `"feature/login"` |
| `max_design_review_rounds` | int >= 1 | `5` |
| `max_impl_step_review_rounds` | int >= 1 | `5` |
| `max_final_review_rounds` | int >= 1 | `3` |
| `max_coding_rounds_per_coder` | int >= 1 | `2` |
| `max_review_rounds_per_reviewer` | int >= 1 | `3` |
| `read_only_mount_paths` | list[string] | `[]` |

The launcher's `check_generated_parameters` compares every key of its
`given` dict against this file; any mismatch **or missing key** exits 2
naming the field.

### D2. `summary.md` parameter block

First section of `{project_dir}/summary.md`, written once by
`scaffold_pdd.py`; lines `- {name}: {value}` with empty rendered as
`(empty)`. New lines (exact): `- max_coding_rounds_per_coder: 2`,
`- max_review_rounds_per_reviewer: 3`, inserted after
`- max_final_review_rounds: ...`. Everything agents append (phases, codebase
summaries, judgement calls, PR summary) goes below, never inside the block.

### D3. Container env contract

`run_config.py::run_env(branch, max_design_review_rounds,
max_impl_step_review_rounds, max_final_review_rounds,
max_coding_rounds_per_coder, max_review_rounds_per_reviewer, mounts)`
returns the ordered pairs `PDD_PROJECT_DIR`, `PDD_CHECKOUT`, `PDD_BRANCH`,
`PDD_RO_PATHS`, `PDD_MAX_DESIGN_REVIEW_ROUNDS`,
`PDD_MAX_IMPL_STEP_REVIEW_ROUNDS`, `PDD_MAX_FINAL_REVIEW_ROUNDS`,
`PDD_MAX_CODING_ROUNDS_PER_CODER`, `PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER`.
The generator prints them as a table; the launcher passes each as
`docker run -e KEY=VALUE`.

### D4. Per-agent handover contract (what a fresh instance is told to read, in order)

Every spawn message repeats this list; every agent template carries it:

1. `{project_dir}/summary.md` — project parameters, phases done, open
   findings, `## Codebase summaries` locations, judgement calls.
2. `git log --oneline` and `git status --porcelain` in `/workspace` — phase
   and round reconstruction; the respawn counters (C5.2) are derived from
   these plus the review files.
3. `{project_dir}/rough-idea.md` — the original ask.
4. `{project_dir}/idea-honing.md` — the accepted requirements (each answer
   marked researched/assumed).
5. `{project_dir}/design/detailed-design.md` — latest canonical revision;
   `design/detailed-design-r{J}.md` only to diff revisions.
6. `{project_dir}/implementation/plan.md` — once it exists (checklist,
   working agreements, steps, Implementation notes).
7. All previous review rounds for the artifact in scope:
   `design/detailed-design-review-v*.md`, `implementation/step-{m}-review-v*.md`,
   `summary-review-v*.md`, and every `*-rebuttal.md`, read in round order;
   the latest round's rebuttal is mandatory before writing the next round.
8. `{project_dir}/research/*.md` — on demand, by topic.
9. The codebase summaries at the paths recorded in `summary.md`'s
   `## Codebase summaries` section.

## Error Handling

| Case | Behavior | What it records |
| --- | --- | --- |
| Review budget exhausted without a ship (design, per-step, or final loop) | Existing behavior, unchanged by respawn: stop the loop, record the open findings in `summary.md`, commit `PDD summary update`, proceed to the next phase. Never block on an unapproved artifact. The review file of the last round is still committed with the round's grammar commit. For the step and final loops no fix+rebuttal delegation runs for the exhausted final round (the existing workflow mermaid routes an exhausted budget away from the coder fix nodes); the design loop may still write `design/detailed-design-review-v{n}-rebuttal.md` on its exhausted final round (an Architect delegation). | Open findings + the round's review file + `PDD summary update` commit; the coder counter C is unaffected in all three loops because C counts delegation artifacts by stem (C5 rule 2): step/final exhaustion writes no coder rebuttal, and design rebuttals never count toward C. |
| A fresh instance finds a named artifact missing | Architect: create it if the pdd skill defines it, else stop and record the failure in `summary.md`. Reviewer: do not write a review of nothing — record the missing artifact in `summary.md` and return it as the result (blocker). Coder: stop and record in `summary.md` instead of inventing inputs. Manager: if `summary.md` itself is missing the scaffold is broken — stop cleanly with the session report. | The failure and its impact in `summary.md` (committed by the Manager), so the next fresh instance sees it in step 1 of the handover list. |
| Interrupted round on resume | Phase 0 of the Manager prompt (unchanged): a dirty tree belongs to the interrupted round/step — inspect, finish, commit with that phase's grammar; never discard. Counters are reconstructed per C5 rule 2 (coder: step commits + rebuttal files; reviewer: the author line of each review file), and the since-last-respawn value subtracts the retired rounds recorded in the `## Respawn log` (C5 rules 2 and 7), so the respawn decision after resume is the same as before the interruption. The architect split keys on the `PDD design for {branch}` commit plus the `pdd-architect` log line (committed **or** dirty): no line means an interrupted-mid-1a state routes to instance 1. Resume is launcher-only. | The finished round's files + its grammar commit; any ambiguity as a judgement call in `summary.md`. |
| A subagent returns nothing usable | Existing guardrail, unchanged: retry once with a clearer, self-contained task; if it fails again, record the failure and its impact in `summary.md` and proceed if the phase allows, otherwise stop cleanly with the session report. A failed/empty delegation writes no artifact, so it does **not** increment the respawn counter (C5 rule 2 counts delegation artifacts), and a retry cannot trigger a spurious respawn. | Failure, retry outcome, and impact in `summary.md`. |
| Existing run directory (pre-change) + drift guard | `params.json` gains two keys, so a run directory generated before the change lacks them: the launcher exits 2 naming the missing field and refuses to start. Remedy is the documented resume path: re-run `gen_container_config.py` with the same parameters (regenerates the run dir, including rendered templates with the new placeholders), then `launch_container.py`. Old CLI invocations without the new flags work unchanged (defaults 2/3). The commit grammar is unchanged, so git-based phase reconstruction is unaffected. | Exit-2 stderr naming the drifted/missing field; no container is started (`docker run` never appears in the stub log); after regeneration the run resumes from git + `summary.md`. |

Additional guardrails that already exist and stay: `verdict.py` exit 1 →
safety-biased judgment fallback recorded in `summary.md`; exit 2 → caller
bug, stop the loop cleanly and record; never guess a verdict.

## Testing Strategy

Suites: `tests/skills/autonomous-pdd/test-autonomous-pdd.sh` (hermetic,
stubbed `docker`, 1924 lines), `test-e2e-autonomous-pdd.sh` (live, `--e2e`
only), `lib.sh`, golden fixtures under
`tests/skills/autonomous-pdd/fixtures/golden-run/`, discovered by
`tests/run.sh`; `tests/test-install.sh` covers install placement (unchanged).
Run with `make test` (= `make lint` + `make typecheck` + `tests/run.sh`),
`make test-e2e` for the live suite; CI (`.github/workflows/tests.yml`) runs
`make test` only.

### Hermetic suite changes (`test-autonomous-pdd.sh`)

- **scaffold**: explicit-flag case asserts
  `^- max_coding_rounds_per_coder: 4$` and
  `^- max_review_rounds_per_reviewer: 2$` (whatever values the fixture
  passes) in `summary.md`; the defaults case asserts
  `^- max_coding_rounds_per_coder: 2$` and
  `^- max_review_rounds_per_reviewer: 3$`; new negative cases:
  `--max-coding-rounds-per-coder 0` and `--max-review-rounds-per-reviewer x`
  exit 2 before any side effect.
- **generator**: `params.json` asserts `"max_coding_rounds_per_coder": 2`
  and `"max_review_rounds_per_reviewer": 3`; stdout env table asserts
  `PDD_MAX_CODING_ROUNDS_PER_CODER.*2` and
  `PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER.*3`; rendered-file assertions
  (new group "respawn protocol"): the rendered `manager-prompt.md` and
  **each of the five** rendered agent files (`pdd-manager`,
  `pdd-architect`, `pdd-coder`, `pdd-reviewer-basic`,
  `pdd-reviewer-advanced`) contain both rendered respawn numbers
  (`max_coding_rounds_per_coder` / `max_review_rounds_per_reviewer` values)
  **and** the D4 handover reading list; the manager prompt and manager
  agent additionally contain the respawn protocol, the `## Respawn log`
  rule (C5 rule 7), and the phase-6 re-read rule (C3); the reviewer files
  contain the read-all-previous-rounds instruction; the architect file
  contains the two-instance note keyed on the `PDD design for {branch}`
  commit; the manager prompt and manager agent still share a byte-identical
  workflow mermaid diagram (existing assertion keeps passing after both
  are updated).
- **golden fixtures**: regenerate
  `tests/skills/autonomous-pdd/fixtures/golden-run/{config.toml,manager-prompt.md,agents/*.toml}`
  by running `gen_container_config.py` with the **full** fixture argument
  set of the "golden files" group — branch `feature/gen`,
  `--max-design-review-rounds 4 --max-impl-step-review-rounds 3
  --max-final-review-rounds 2 --read-only-mount-paths /deps/alpha,/deps/beta`,
  plus the fixture values passed for the two new flags (the `{{mounts}}`
  block renders from the read-only paths, so omitting them yields a
  different golden file) — into a scratch checkout, then copy the `vibe/`
  subtree over the fixtures; the existing byte-for-byte comparison then
  pins the new rendered output, and regeneration-over-existing-run stays
  deterministic.
- **launcher**: the stubbed docker log asserts
  `-e PDD_MAX_CODING_ROUNDS_PER_CODER=2` and
  `-e PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER=3`; new drift cases:
  `--max-coding-rounds-per-coder 5` and `--max-review-rounds-per-reviewer 1`
  against a run dir generated with defaults exit 2 naming
  `max_coding_rounds_per_coder` / `max_review_rounds_per_reviewer` and never
  reach `docker run`; a hand-edited old-format `params.json` missing the two
  keys exits 2 naming the first missing field.

### Assertions that prove the respawn rules

The respawn rules are prompt logic, so the hermetic suite proves them at
the level the scripts own: (a) the parameters reach every surface
(summary.md lines, `params.json`, env table, `-e` flags, drift guard,
rendered placeholders). Two directions of "forgotten surface" are covered
differently: `render_template` fails loudly (exit 3) when a template uses
a placeholder missing from the `values` dict, while the opposite direction
— a `values` entry whose template was never updated — renders silently and
is caught by the rendered-content assertions above and by the regenerated
golden fixtures, which compare every rendered file byte-for-byte; (b) the
rendered Manager prompt/agents contain the respawn protocol with the
rendered limits, the two-architect split keyed on the design commit, the
fresh final-review pair, the `## Respawn log` trace rule, the phase-6
re-read rule, the fixed handover read order, and the reviewer's
read-all-previous-rounds rule. The reviewer attribution that the counters
rest on is pinned from both sides: each rendered reviewer variant must
require the review file's first line to name that variant, and both manager
files must attribute a review to its author line and must no longer carry
the number-split attribution (`with n at most`, `step reviews with larger
n`), so restoring the index formula fails the suite. The behavioral
enforcement (counters derived per C5 rule 2 — coder: step commits + rebuttal
files, reviewer: authored review files — minus logged retired rounds,
retirement points, the on-disk trace) is exercised live by the e2e suite.

### e2e suite changes (`test-e2e-autonomous-pdd.sh`)

- The container-env dump (`docker inspect … .Config.Env | grep '^PDD_'`)
  asserts `^PDD_MAX_CODING_ROUNDS_PER_CODER=1$` and
  `^PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER=1$` when the suite launches with the
  new flags set to 1 alongside its budgets of 1 — this drives real respawns
  during the live run.
- New respawn-trace assertion: every live run's `summary.md` contains a
  `## Respawn log` section with the unconditional
  `- pdd-architect instance 1 retired after 1 round(s)` line (the 1a→1b
  split, riding the `PDD design for {branch}` commit); with both new
  parameters at 1 the log additionally names the mandatory final-review
  fresh pair (`pdd-coder` and `pdd-reviewer-advanced`), whose two lines
  ride the first `PDD final review round {n}` commit. Together these prove
  the respawn protocol actually fired — a Manager that ignores the split
  or the respawns while every other assertion passes now fails this one.
  All log lines ride existing grammar commits only, so the commit-grammar
  assertions are unchanged.
- Existing assertions keep passing unchanged: artifact existence, verdict
  parsing of every review file, the commit grammar, `export.json` — they
  prove the respawn did not break the trail.
- No structural change otherwise; it still runs only under
  `tests/run.sh --e2e` with Docker and `MISTRAL_API_KEY`.

### Gates

`make lint` (ruff check + format --check) and `make typecheck` (mypy 3.11)
cover the modified scripts — the new `run_env` parameters must be threaded
at every call site or mypy fails; `make test` runs all hermetic suites;
`make test-e2e` adds the live suite. No new dependencies.

## Appendices

### A. Technology choices

| Choice | Why | Trade-off |
| --- | --- | --- |
| Deterministic round-count scheduling enforced by Manager prompt logic (not a new script) | The Manager already owns loop control, budgets, and the commit grammar; rounds are artifact-backed so counters reconstruct exactly on resume; hermetically testable via rendered-output assertions | Enforcement is instruction-level (prompt), not code-level; mitigated by e2e with respawn limits = 1 and by rendered-content assertions |
| Parameters threaded through the existing extension seam (CLI → summary.md → params.json → env → placeholders) instead of a new mechanism | Reuses the drift guard, the env table, and `render_template`'s loud failure on unknown placeholders; additive and backward compatible | Two more fields in every surface (pinned by tests) |
| File-based handover (`{project_dir}` + git) as the only instance boundary | Subagent contexts are not transferable in the Vibe harness (subagents cannot see the Manager's context; only `/workspace` writes survive); files are already committed per round | Fresh instances must read the artifacts (mitigated by the fixed D4 read order in every template) |
| Python 3.11 stdlib + argparse `positive_int` for the new flags | Matches the existing scripts; `make lint`/`typecheck` already gate them | None new |
| Vibe harness pinned via the Dockerfile `ARG VIBE_VERSION`, unchanged | The pin and the global `[tools.*]` policy are deliberate repo rules; this change needs no harness feature | Respawn depends on `agents_spawn` giving a fresh context per spawn — treated as the harness contract, not re-verified per run |

### B. Research findings (inlined; external sources by URL)

- Long-context degradation is real: models under-use the middle of long
  inputs (Liu et al., "Lost in the Middle", TACL 2024,
  <https://arxiv.org/abs/2307.03172>) and measured performance drops as
  input length grows ("context rot", Chroma research,
  <https://www.trychroma.com/research/context-rot>). An agent whose context
  accumulates across many rounds gets less reliable exactly when the task
  is largest.
- The recommended pattern for long-horizon agent work is a small
  orchestrating context plus fresh subagents whose only handover is durable
  state, with structured read-back (Anthropic, "Effective context
  engineering for AI agents",
  <https://www.anthropic.com/engineering/effective-context-engineering-for-ai-agents>).
  autonomous-pdd already matches this: subagents cannot see the Manager's
  context and return minimal text while writing artifacts.
- Vibe exposes context limits as config, not telemetry: per-model
  `max_context_length` / `auto_compact_threshold`
  (<https://docs.mistral.ai/llms/vibe/code/cli/configuration-reference/llms.txt>);
  auto-compaction is silent and lossy. Subagent spawn semantics and
  `agents_spawn` (<https://docs.mistral.ai/llms/vibe/code/cli/agents/llms.txt>);
  programmatic mode flags (`--max-turns`, `--output-dir`, `--prompt-file`)
  (<https://docs.mistral.ai/llms/vibe/code/cli/work-with-cli/llms.txt>).
  In a run, only the `reviewer-advanced` preset sets
  `max_context_length = 1000000` / `auto_compact_threshold = 800000` (1M
  window minus 128k max output); session logs and `export.json` are
  post-hoc, session-wide — no per-subagent in-session signal exists to poll.
- Lifecycle facts (from the code): one container per run; the entrypoint
  execs one Manager session with `--max-turns 400`; the generator renders
  five agent files from four templates into `{checkout_root}.run/vibe/`;
  `max_subagents = 4`, `max_concurrent_subagents = 1`; the run directory's
  `params.json` is the host-only drift-guard record; resume is
  launcher-only and reconstructs from git + `summary.md`.

### C. Alternative approaches considered

| Alternative | Why rejected (deciding constraint) |
| --- | --- |
| **Detect exhaustion instead of scheduling it** (Manager reads token usage from `vibe.log`/`export.json` between rounds and respawns early) | No reliable per-subagent, in-session, deterministic signal exists in the harness (config-only limits; post-hoc session-wide logs; provider-specific tokenization). Detection is kept as a possible later *additional* trigger behind a seam, not the default (R12). |
| **A single long-lived agent per config with periodic summarization** (let the context grow, summarize/compact periodically) | Compaction is lossy by design; the repo deliberately reserves headroom (800k of 1M) instead of relying on compaction for correctness, and lowering those values is against the repo's model-limits rule. Summarization inside a subagent would drop exactly the review-trail detail the run depends on. File handover to a fresh instance is lossless and already the run's medium. |
| **Vibe-level compaction settings** (set `auto_compact_threshold` on all presets, or lower it, to force earlier compaction) | Changes harness safety-net semantics globally, is lossy, and the repo pins the 1M/800k values for `zai-glm-5-3` deliberately (1M window, 128k max output). Compaction stays a safety net, never the primary control. |
| **Respawn the Manager too** | Unnecessary: its per-round input is bounded (verdict + review file + short reports), its session is bounded by `--max-turns 400`, and resume already reconstructs it from git + `summary.md` via the launcher. Refreshing it mid-run would add a resume path for no benefit (R5). |
| **A new agent config for the second Architect instance** | Unnecessary: `agents_spawn` of the same config with a fresh context plus the file handover is exactly the mechanism; a second config would duplicate the template and the golden fixtures (R1). |

### D. Requirements traceability

Every clarification requirement R1-R12 above is implemented by C1-C7 and
verified in the Testing Strategy; none was dropped. In particular R5's
second clause (the PR summary is derived from the latest design and plan on
disk) is implemented by the C3 phase-6 bullet and asserted in the hermetic
rendered-content group. The one interpretive judgement — the rough idea's
trailing "Can we instead detect" read as "detect context exhaustion" — is
recorded as the third Evaluate answer and as R12, and is revisitable
without a rewrite (the seam is the Manager's between-rounds decision point,
which already runs `verdict.py`).

### E. Amendment: the `Respawn limits` line is lifecycle context, not enforcement

C3 renders a `Respawn limits` line into every rendered file, including the
Architect, Coder, and Reviewer files. That line is lifecycle context, not
an enforcement duty: only the Manager spawns and retires subagents (C5),
and the subagents have no `agents_spawn` capability. The line is useful to
every subagent because it states the cadence at which the instance may be
retired and how the run's loops are bounded, so each instance keeps its
artifacts self-contained and its handover behavior consistent. The
imperative wording ("respawn the Coder after …") is addressed to the
Manager; in the subagent files it is informational.
