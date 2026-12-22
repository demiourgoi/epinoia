# Chapter 8: Adoption & Complex Features

## Core Idea

Adopt Spec Kit in place on a reviewable baseline with one bounded change; scale to monorepos through directory-scoped projects, and to very large features through context-bounded implementation runs and roadmap decomposition ("spec of specs"). The how-to index maps each goal — existing code, monorepo, context limits, decomposition, contracts, persistence — to its guide.

## Frameworks Introduced

- **In-Place Adoption (five steps)**: Initialize an existing repository in place, capture the rules that matter, and use the workflow for the next bounded change — no need to recreate the system from specifications first.
  - When to use: Brownfield repositories with code but no specs.
  - How: 1) **Reviewable baseline** — commit/stash and branch, then `specify init --here --force --integration <key>` from the repo root. `--here` targets the current directory; `--force` permits a non-empty directory and may replace files at conflicting managed paths (only after a baseline; it does not delete the rest of the application). Review the diff: init adds `.specify/` and integration command/skill files; it does not rewrite the application or infer specs for existing behavior. 2) **Guardrails** — `/speckit-constitution` with principles already true or explicitly agreed, evidenced by README, architecture decisions, contribution guide, and CI config. 3) **Bounded first change** — an independently reviewable slice stating the outcome plus the compatibility boundaries that must remain intact. 4) **Plan against the repository** — `/speckit-clarify` → `/speckit-plan` (verify reuse of existing architecture, dependencies, test conventions) → `/speckit-tasks` → `/speckit-analyze` → `/speckit-implement` → `/speckit-converge`, looping until complete. 5) **Decide how specs age** — choose a persistence model (Ch 9).
  - Why it works: the codebase remains implementation context; the new `spec.md` defines the intended change, not a retroactive spec of existing behavior — and unrealistic constitution rules create noise because the constitution governs later planning and analysis.
  - Notes: Git init/feature branches are optional via the **git** extension (`specify extension add git`); a repair or proposal evaluation can follow the bug-fixing or idea-assessment quickstart after init instead (Ch 5, Ch 6).

- **Directory-Scoped Projects (monorepo)**: A Spec Kit project is whichever directory contains `.specify/`; one repository root can hold several independent projects, each with its own `.specify/`, `specs/`, constitution, and feature numbering.
  - When to use: Multiple apps/packages in one Git repository evolving as independent Spec Kit projects.
  - How: Initialize each member independently (`specify init apps/web --integration claude`). Root resolution prefers the **nearest** `.specify/` over the Git toplevel, so commands run inside a member resolve to it. From the root (CI/non-interactive), set `SPECIFY_INIT_DIR` to the member root (the directory *containing* `.specify/`). `SPECIFY_INIT_DIR` selects the **project**; `SPECIFY_FEATURE_DIRECTORY` selects the **feature**; they compose, and project-scoped CLI subcommands (`specify workflow list`, `specify integration status`) honor the same variable.
  - Failure mode (deliberate): the path must exist and contain `.specify/` — otherwise the command **errors and does not fall back**, so a typo never writes specs into the wrong project (nonexistent path reported as typed; existing non-project path as its resolved absolute path). A relative feature path joins the project root **without a containment check** (`../shared-feature` escapes it); absolute paths are used as-is.
  - Agent reach: read by the slash-command shell scripts (`get_repo_root` Bash / `Get-RepoRoot` PowerShell); export in the same shell for scripted/CI runs, and *before* launching an interactive agent — then verify once that a feature lands under the intended `specs/`.
  - Git and constitutions: project files scope to the resolved project root, but Git operations run in the containing work tree — with one root repo, feature branches are created in the shared root repository while spec directories live under the member. Each member has its own `.specify/memory/constitution.md`; no built-in inheritance — duplicate/sync shared rules or maintain the wiring yourself.

- **Bounded Implementation Runs (four-option ladder)**: Mid-`/speckit.implement` degradation (losing the plan, ignoring tasks, hallucinating — usually around context compaction) is caused by **context window exhaustion**. Scope each run to stay well within limits using free-form input to `/speckit.implement`; no tooling changes needed.
  - When to use: Any feature whose implementation run approaches context limits.
  - How (escalating): 1) **Limit tasks per invocation** — `/speckit.implement only execute tasks T001-T010, then stop and report progress`, or scope by phase; `[X]` markers in `tasks.md` let the next invocation resume. 2) **Sub-agent delegation** — `/speckit.implement delegate each parallel [P] task to a sub-agent`; each sub-agent gets one task plus relevant plan excerpts, so compaction never triggers in the main session. 3) **Combine both** — scope a phase and delegate `[P]` tasks. 4) **Decompose into smaller specs** — only when even a single phase overwhelms context; adds the most overhead.

- **Spec of Specs (roadmap decomposition)**: One up-front pass decomposes a massive feature into a **roadmap** of independently-specified sub-features, each with its own `spec.md`/`plan.md`/`tasks.md` and its own specify→implement cycle. No new commands or extensions required.
  - When to use: Only when the lighter bounded-run options are insufficient — even a single phase too large for one run.
  - How: 1) **Roadmap pass** (lightweight planning conversation, not a full spec): state the epic in a sentence or two; propose a small set of independently testable slices; draw sharp **scope boundaries** (one line of intent + what is in vs. deferred to siblings); order by dependency (independent slices can be built in parallel in separate worktrees); record the roadmap. The roadmap names and orders slices but does **not** design them. 2) **Roadmap artifact**: plain version-controlled Markdown — `specs/<epic-slug>/roadmap.md` (feature-scoped) or top-level `ROADMAP.md` (cross-cutting); entries carry an immutable **ID** (traceability anchor), name, intent, scope boundary, dependencies, status (`planned · in-progress · done`), and a `Sub-spec` link. 3) **Specify each slice** with the normal flow when its dependencies are `done`; mark the entry `done`. 4) **Link bidirectionally**: the sub-spec's `spec.md` names the parent roadmap and entry ID in its `Input` line; the roadmap's `Sub-spec` column links to the slice directory — plain text, greppable, no metadata schema. 5) **Keep in sync**: update the roadmap first, then reconcile sub-specs (roadmap is the source of truth for the division); build prerequisites first; recurse only as deep as the context problem requires.

## Key Concepts

- **Reviewable baseline**: A commit/stash plus adoption branch before init so every generated file is visible in a normal code review.
- **Directory-scoped project**: The project is the nearest directory containing `.specify/`, preferred over the Git toplevel during root resolution.
- **`SPECIFY_INIT_DIR` / `SPECIFY_FEATURE_DIRECTORY`**: Environment variables selecting the project and the feature; they compose as two axes, and the feature directory is not containment-checked against the project root.
- **Context window exhaustion**: The root cause of mid-implementation degradation as the context window fills, typically surfacing around compaction.
- **Roadmap**: A shallow, durable Markdown file that names, bounds, and orders an epic's sub-features without designing them.
- **Scope boundary**: A per-slice statement of what is in vs. deferred to a sibling; sharp boundaries keep each sub-spec within context.
- **Bidirectional linking**: Plain-text sub-spec → roadmap ID and roadmap → sub-spec directory references, giving greppable traceability with no tooling.

## Mental Models

- Use a reviewable baseline before `specify init --here --force`, because `--force` may replace files at conflicting managed paths.
- Think of a Spec Kit project as "the nearest directory containing `.specify/`", not the Git repository root.
- Think of mid-run degradation as a context-budget problem: scope each run and let `[X]` markers in `tasks.md` carry state between runs.
- Think of the roadmap as the source of truth for how an epic is divided; sub-specs design independently but point back to it.

## Anti-patterns

- **`--force` without a baseline**: generated changes become invisible to review.
- **Inventing constitution principles**: unrealistic rules create noise in later planning/analysis; use only what is already true or agreed, with repository evidence.
- **"Document the entire system" as the first feature**: start with a bounded, independently reviewable change unless the inventory is the deliverable.
- **One `/speckit.implement` run holding the whole feature in context**: the direct cause of context exhaustion.
- **Assuming `SPECIFY_INIT_DIR` falls back**: it deliberately errors on a bad path rather than writing to the wrong project.
- **Decomposing before trying lighter options**: spec of specs adds the most overhead; escalate only as context pressure demands.
- **Mutating roadmap IDs after sub-specs reference them**: IDs are the traceability anchor and must stay immutable.

## Code Examples

```bash
# Adopt in place (after commit/stash + branch), from the repository root:
specify init --here --force --integration <key>

# Monorepo: initialize each member, then target one from the root without cd:
specify init apps/web --integration claude
export SPECIFY_INIT_DIR=apps/web
specify workflow list          # lists apps/web's workflows
```

- **What it demonstrates**: In-place adoption and monorepo targeting; `SPECIFY_INIT_DIR` selects the project for slash-command scripts and project-scoped CLI subcommands.

```text
/speckit-constitution Preserve public API compatibility. Follow the existing
service boundaries. Every database migration must include a rollback plan.
Run the repository's established unit and integration test suites.

/speckit-specify Add CSV export to the existing orders page. Preserve current
filters and authorization behavior. Export only the rows visible to the signed-in
user, and do not change the existing JSON API response.

/speckit.implement only execute tasks T001-T010, then stop and report progress
/speckit.implement delegate each parallel [P] task to a sub-agent
```

- **What it demonstrates**: Already-true guardrails; a bounded first change stating outcome plus compatibility boundaries; free-form scoping and delegation of implementation runs.

```markdown
# Roadmap: <epic name>
**Status legend**: planned · in-progress · done

| ID | Sub-feature | Intent | Scope boundary | Depends on | Status | Sub-spec |
|----|-------------|--------|----------------|-----------|--------|----------|
| R1 | <name>      | <one line> | <in / deferred> | —      | planned | — |
| R2 | <name>      | <one line> | <in / deferred> | R1     | planned | — |
```

- **What it demonstrates**: The roadmap artifact — immutable IDs, explicit scope boundaries, dependency ordering, and the `Sub-spec` back-link column.

## Reference Tables

**Bounded-run approach selection:**

| Approach | Best for |
| --- | --- |
| Limit to N tasks or a phase | Any agent; simplest; no sub-agent support needed |
| Sub-agent delegation | Agents that support sub-agents; maximizes parallelism |
| Combine scoping + delegation | Large features on sub-agent-capable agents; balances both |
| Decompose into smaller specs | When even a single phase overwhelms the context |

**Two-axes targeting model:**

| Variable | Selects | Validation |
| --- | --- | --- |
| `SPECIFY_INIT_DIR` | The project (directory containing `.specify/`) | Must exist and contain `.specify/`; errors with no fallback |
| `SPECIFY_FEATURE_DIRECTORY` | The feature | Relative joins project root without containment check; absolute used as-is; feature need not live inside the project |

## Worked Example

**Adopt Spec Kit in an existing orders service to deliver a bounded CSV export.** (1) Commit work, create an adoption branch, run `specify init --here --force --integration copilot`; the diff shows only new `.specify/` and skill files. (2) Run `/speckit-constitution` with principles drawn from the repo's README and CI config, not invented standards. (3) `/speckit-specify` states the bounded change with compatibility boundaries: add CSV export to the orders page, preserve filters and authorization, export only rows visible to the signed-in user, do not change the JSON API response. (4) Run clarify → plan (verified against existing architecture and test conventions) → tasks → analyze → implement → converge, looping until complete; for a large feature, scope runs ("only execute tasks T001-T010, then stop") and resume via `[X]` markers. (5) Choose a persistence model for retained artifacts (Ch 9). Had the feature been too large for even one phase — e.g., a self-service billing portal — a roadmap pass would first decompose it into R1 invoice history (read-only), R2 payment methods (depends on R1), R3 plan changes (depends on R1, R2) in `specs/billing-portal/roadmap.md`, each sub-spec opening `**Input**: Parent roadmap: specs/billing-portal/roadmap.md → entry **R2**.` and the roadmap linking back to `specs/billing-payment-methods/`.

## Key Takeaways

1. Adopt in place: baseline first, then `specify init --here --force --integration <key>`; init adds project files without rewriting the application or inferring specs for existing behavior.
2. Fill the constitution only with already-true or explicitly agreed principles, evidenced from the repository.
3. Make the first change bounded and independently reviewable, stating outcome plus compatibility boundaries.
4. In a monorepo, treat each `.specify/` directory as an independent project; target runs with `SPECIFY_INIT_DIR` (project) and `SPECIFY_FEATURE_DIRECTORY` (feature), exported before launching an interactive agent.
5. Treat mid-implementation degradation as context exhaustion; scope `/speckit.implement` runs via free-form input and resume from `[X]` markers.
6. Escalate bounded-run strategies in order — limit tasks → delegate → combine → decompose — keeping roadmap IDs immutable with bidirectional links, updating the roadmap first when scope shifts.

## Connects To

- **Ch 3 / Ch 4**: Adoption reuses the standard clarify → plan → tasks → analyze → implement → converge sequence.
- **Ch 5 / Ch 6**: Bug-fixing or idea-assessment quickstarts can be the first task after init instead of the full SDD steps.
- **Ch 9**: Contracts for interacting monorepo projects; the persistence-model decision in adoption step 5; the evolving-specs loop for subsequent changes.
- **Ch 10**: `SPECIFY_INIT_DIR` / `SPECIFY_FEATURE_DIRECTORY` are core environment variables (two-axes model).
- **Ch 13**: The optional **git** extension manages Git init and feature branches.
- **External concepts**: Brownfield development; LLM context window compaction; Git worktrees for parallel slices.

<!-- Sources: how-to/index.md, how-to/existing-projects.md, how-to/monorepo.md, how-to/complex-features.md, how-to/spec-of-specs.md -->
