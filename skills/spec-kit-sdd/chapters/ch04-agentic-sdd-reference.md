# Chapter 4: Agentic SDD Reference

## Core Idea
The `/speckit.*` slash commands drive the core Spec-Driven Development (SDD) process — an agentic process your coding agent runs step by step. The commands are designed to run in order, but only `/speckit.specify` is strictly required before `/speckit.plan`; clarify, checklist, and analyze are optional quality gates you add for anything with meaningful ambiguity.

## Frameworks Introduced
- **The SDD command pipeline**: `/speckit.constitution -> /speckit.specify -> /speckit.clarify -> /speckit.plan -> /speckit.checklist -> /speckit.tasks -> /speckit.analyze -> /speckit.implement -> /speckit.converge`
  - When to use: when building a new feature from a natural-language description. Bug repair and idea evaluation are independent entry points (Ch 5, Ch 6), not phases of this pipeline.
  - How: establish principles with `constitution` once up front; capture the what/why with `specify`; optionally tighten with `clarify`; add tech stack with `plan`; break down with `tasks`; gate with `checklist`/`analyze` as needed; execute with `implement`; close the loop with `converge`.
- **Optional quality gates (clarify, checklist, analyze)**: gates inserted into the pipeline only when the work carries meaningful ambiguity.
  - When to use: when the spec has underspecified areas (`clarify`), when requirements quality needs explicit review (`checklist`), or when artifacts may conflict (`analyze`).
  - How: `clarify` asks up to five targeted questions per run and encodes answers back into `spec.md`; `checklist` generates requirements-quality checklists; `analyze` produces a read-only cross-artifact consistency report. Why it works: each gate is cheap while artifacts can still be adjusted, and expensive to skip once implementation starts.
- **The converge loop**: an append-only assessment of the codebase against the feature's spec, plan, and tasks, run only after `/speckit.implement` has run on the current `tasks.md`.
  - When to use: after implementation, to confirm nothing was missed.
  - How: `converge` prints a severity-graded findings summary, then resolves to exactly one of two outcomes (see Reference Tables). If tasks are appended, re-run `implement` then `converge`; each pass finds fewer items, so you repeat until it reports converged. Why it works: the loop terminates on evidence — a byte-for-byte unchanged `tasks.md` — rather than on optimism.

## Key Concepts
- **Constitution**: the project's guiding principles, created or updated by `/speckit.constitution`, that every later phase is evaluated against; the command keeps dependent templates in sync.
- **Specification (`spec.md`)**: the what and why — user-facing behavior and goals — produced by `/speckit.specify`; the tech stack belongs to `/speckit.plan`, not the spec.
- **Quality gate**: an optional command (`clarify`, `checklist`, `analyze`) added to the pipeline to resolve ambiguity or verify artifact quality before it propagates downstream.
- **Built-in requirements checklist**: `checklists/requirements.md`, created by `/speckit.specify` and re-evaluated by `/speckit.clarify`; its lifecycle is separate from custom checklists.
- **Custom checklist**: a reviewer-owned requirements-quality review artifact from `/speckit.checklist`; `[x]` means the reviewer determined the requirements-quality criterion is satisfied — not that implementation work is complete.
- **Read-only analysis**: `/speckit.analyze` never edits files; it reports conflicts, gaps, and ambiguities across `spec.md`, `plan.md`, and `tasks.md`, and can suggest remediations for you to approve.
- **Append-only convergence**: `/speckit.converge` never edits or deletes code; its only possible write is adding tasks to `tasks.md`.
- **Command invocation syntax**: this reference writes commands as `/speckit.*`; GitHub Copilot's default skills mode uses `/speckit-*`, Codex and ZCode use `$speckit-*`, and Kimi uses `/skill:speckit-*`.

## Mental Models
- Use `/speckit.clarify` when you are about to plan on top of ambiguity — clarifying before planning keeps you from designing on top of it, and you can run it as many times as needed, each time on a different area.
- Think of `/speckit.checklist` as "unit tests for your requirements": it checks whether the spec itself is complete, clear, unambiguous, and consistent rather than testing code.
- Use `/speckit.analyze` before implementing, while artifacts can still be adjusted cheaply; when it surfaces issues, return to the earlier step that owns them instead of patching downstream artifacts.
- Think of the pipeline as ordered options, not a mandatory sequence: add gates in proportion to the ambiguity of the work.

## Anti-patterns
- **Planning on top of ambiguity**: running `/speckit.plan` while areas of the spec are underspecified propagates guesses into every design artifact.
- **Letting implementation self-approve custom checklists**: custom checklists are reviewer-owned; an agent may help evaluate them only when explicitly asked, and implementation must not silently mark items `[x]`.
- **Fixing `analyze` findings at the wrong layer**: patching `tasks.md` to hide a requirement gap instead of returning to `/speckit.specify` or `/speckit.clarify` leaves the source of the conflict in place; fix at the owning step and re-run `analyze` until clean.
- **Running `/speckit.converge` before `/speckit.implement`**: converge assesses the codebase against the artifacts, so it is only meaningful after implement has run on the current `tasks.md`.
- **Treating all nine commands as mandatory**: only `specify` is strictly required before `plan`; running every gate on a trivial feature wastes effort.

## Code Examples
```text
/speckit.constitution -> /speckit.specify -> /speckit.clarify -> /speckit.plan -> /speckit.checklist -> /speckit.tasks -> /speckit.analyze -> /speckit.implement -> /speckit.converge
```
- **What it demonstrates**: the full command order; only the specify → plan edge is strict, and the remaining commands are ordered options and optional quality gates.

```text
/speckit.implement Implement only the Setup and Foundational phases: project scaffolding and the project/task data model with basic CRUD. Stop before the user-story features.
```
- **What it demonstrates**: scoping a large feature's implementation run with an argument to avoid overwhelming the agent's context — validate each stage, then continue (e.g. `/speckit.implement Now implement the Kanban board user story: drag-and-drop between columns.`).

## Reference Tables

| Command | Agent skill | Purpose |
| --- | --- | --- |
| `/speckit.constitution` | `speckit-constitution` | Establish or update project principles |
| `/speckit.specify` | `speckit-specify` | Define requirements and user stories |
| `/speckit.plan` | `speckit-plan` | Create the technical implementation plan |
| `/speckit.tasks` | `speckit-tasks` | Break the plan into actionable tasks |
| `/speckit.implement` | `speckit-implement` | Execute the tasks |
| `/speckit.converge` | `speckit-converge` | Assess implementation against the artifacts and append remaining work |
| `/speckit.clarify` | `speckit-clarify` | Resolve ambiguity before planning (optional quality gate; formerly `/quizme`) |
| `/speckit.analyze` | `speckit-analyze` | Check artifact consistency after tasks and before implementation (optional quality gate) |
| `/speckit.checklist` | `speckit-checklist` | Generate requirements-quality checklists (optional quality gate) |

| Converge outcome | Meaning | What to do |
| --- | --- | --- |
| **Converged** | No gaps found; `tasks.md` is left byte-for-byte unchanged (e.g. `✅ Converged — the implementation satisfies the spec, plan, and tasks.`) | You're done; proceed to review or open a PR |
| **Tasks appended** | Gaps found; converge appends them as new tasks under a Convergence section in `tasks.md` and tells you how many | Run `/speckit.implement` again to complete them, then `/speckit.converge` once more; repeat until converged |

## Worked Example
A photo-album feature, walked end to end through the pipeline:

1. **Specify (what/why only)**: `/speckit.specify Build an application that can help me organize my photos in separate photo albums. Albums are grouped by date and can be re-organized by dragging and dropping on the main page. Albums are never in other nested albums. Within each album, photos are previewed in a tile-like interface.` This produces `spec.md`; no tech stack appears here.
2. **Clarify (optional gate)**: if areas such as the drag-and-drop rules are underspecified, run `/speckit.clarify` with an optional focus area — the reference's own example is `/speckit.clarify Focus on the task card behavior: status changes, comment limits, and who can be assigned.` Each run asks up to five targeted questions and encodes your answers back into `spec.md`; repeat per area as needed before planning.
3. **Plan (tech stack belongs here)**: `/speckit.plan The application uses Vite with minimal number of libraries. Use vanilla HTML, CSS, and JavaScript as much as possible. Images are not uploaded anywhere and metadata is stored in a local SQLite database.` This generates the design artifacts.
4. **Tasks**: `/speckit.tasks` generates a dependency-ordered `tasks.md` organized into **Setup**, **Foundational** (blocking prerequisites), **one phase per user story** in priority order, and a final **Polish** phase; tests are generated within a user story's phase when requested, and tasks are marked for parallel execution where possible.
5. **Analyze (optional gate)**: `/speckit.analyze` reports conflicts, gaps, and ambiguities across the three artifacts without editing them — for example a task with no matching requirement. Fix issues at the owning step (`specify`/`clarify` for requirement problems, `plan` for design problems, `tasks` to regenerate), then re-run until clean.
6. **Implement, staged**: for a large feature, scope each run — e.g. implement only Setup and Foundational, verify, then implement one user story per run — because an unscoped run can overwhelm the agent's context. Before executing, `implement` reads checklist checkbox state as a gate: it counts checked and unchecked items and asks before proceeding when any are unchecked, but never changes the markers itself.
7. **Converge**: `/speckit.converge` prints a severity-graded findings summary. Either it reports converged and `tasks.md` is untouched, or it appends gap tasks under a Convergence section — in which case you run `implement` again and converge once more, repeating until the result is clean.

## Key Takeaways
1. Only `/speckit.specify` is strictly required before `/speckit.plan`; scale clarify, checklist, and analyze to the ambiguity of the work.
2. Keep the what/why in `specify` and the tech stack in `plan` — artifact ownership stays clear when each command holds its own concern.
3. In custom checklists, `[x]` marks reviewer approval of requirements quality, never completed implementation; `implement` reads checkbox state as a gate but must not change markers.
4. `analyze` is read-only: fix findings at the step that owns them, then re-run until the report comes back clean.
5. Stage `implement` runs with arguments for large features, and verify each stage before moving to the next.
6. `converge` is append-only and loops with `implement` until it reports converged — each pass finds fewer items.
7. Command syntax varies by integration (`/speckit.*`, `/speckit-*`, `$speckit-*`, `/skill:speckit-*`); integrations that support optional skills mode select it with `--integration-options="--skills"`, and some (including Copilot) use skills by default.

## Connects To
- **Ch 03**: the quickstart gives a guided end-to-end run; this chapter is the detailed per-command reference with arguments, output, and interactions.
- **Ch 05**: bug fixing is an independent entry point — it does not require the SDD feature workflow first.
- **Ch 06**: idea assessment is optional and independent of the SDD process; a `go` verdict can optionally hand off to `/speckit.specify`.
- **Ch 12**: per-integration command invocation syntax.
- **Ch 15**: workflows compose these commands into resumable, gated processes.
- **Spec-Driven Development philosophy**: the reasoning behind the process lives in the SDD foundations material (Ch 03) rather than in this command reference.

<!-- Sources: reference/agentic-sdd.md -->
