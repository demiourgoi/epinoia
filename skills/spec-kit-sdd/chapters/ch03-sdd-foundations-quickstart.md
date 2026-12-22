# Chapter 3: SDD Foundations & Quickstart

## Core Idea

Spec-Driven Development **flips the script** on traditional software development: instead of code being king and specifications being discardable scaffolding, **specifications become executable** — directly generating working implementations rather than just guiding them. The core sequence **Specify → Plan → Tasks → Implement → Converge**, preceded once per project by a constitution and optionally gated by clarify, checklist, and analyze steps, carries a feature from natural-language intent to verified code through durable Markdown artifacts, each feeding the next.

## Frameworks Introduced

- **SDD core philosophy** (four emphases):
  - **Intent-driven development**: specifications define the "*what*" before the "*how*".
  - **Rich specification creation** using guardrails and organizational principles.
  - **Multi-step refinement** rather than one-shot code generation from prompts.
  - **Heavy reliance** on advanced AI model capabilities for specification interpretation.
  - When to use: building a feature or application from a specification. For a repair, use the bug-fixing process; to decide whether an idea deserves investment, use idea assessment — these are independent processes, not prerequisites for SDD.
- **Two process paths** (invoke each `/speckit-*` skill separately in your agent's chat and review the result before moving to the next step):
  - **Shorter path** — for smaller features: `/speckit-specify` → `/speckit-plan` → `/speckit-tasks` → `/speckit-implement` → `/speckit-converge`.
  - **Full path** — for production features, adding quality gates: `/speckit-constitution` (once per project) → `/speckit-specify` → `/speckit-clarify` → `/speckit-plan` → `/speckit-checklist` → `/speckit-tasks` → `/speckit-analyze` → `/speckit-implement` → `/speckit-converge`.
  - Establish a constitution once per project with `/speckit-constitution` before starting either path.
- **Quality-gate framework** (the optional steps in the full path):
  - `/speckit-clarify`: asks targeted questions about anything underspecified and folds your answers back into the spec, so you are not planning on top of ambiguity. Run it before planning, optionally with a focus area.
  - `/speckit-checklist`: generates a custom quality checklist — "unit tests for your requirements" — to confirm the spec is complete, clear, and consistent before breaking the work down.
  - `/speckit-analyze`: reports conflicts, gaps, and ambiguities across `spec.md`, `plan.md`, and `tasks.md`. It is read-only — if it flags issues, fix them at the source and re-run before implementing.
- **Convergence loop**: `/speckit-converge` checks the codebase against the spec, plan, and tasks; if it finds gaps it appends new tasks to `tasks.md`. Run `/speckit-implement` and converge again until it reports **Converged** — then proceed to review or open a PR.
  - Why it works: implementation is not treated as the endpoint; the code is checked against recorded intent, and remaining gaps become traceable tasks rather than rewrites of the spec or plan.
- **Three development phases** (the paths SDD supports):
  - **0-to-1 Development ("Greenfield")**: generate from scratch — start with high-level requirements, generate specifications, plan implementation steps, build production-ready applications.
  - **Creative Exploration**: parallel implementations — explore diverse solutions, support multiple technology stacks and architectures, experiment with UX patterns.
  - **Iterative Enhancement ("Brownfield")**: brownfield modernization — add features iteratively, modernize legacy systems, adapt processes.

## Key Concepts

- **Executable specifications**: specs directly generate working implementations rather than just guiding them — the central inversion of traditional development.
- **Active feature state**: Spec Kit tracks the active feature by the feature directory recorded in `.specify/feature.json` (overridable with the `SPECIFY_FEATURE_DIRECTORY` environment variable). Commands resolve the feature from that state, **not** from the checked-out Git branch — no Git required. The opt-in **git** extension adds numbered feature branches (e.g. `001-feature-name`) for organizing work in version control, but the active feature is still whichever directory that state points to; `git checkout` alone does not change it. To point commands at a different feature, update `.specify/feature.json` or set `SPECIFY_FEATURE_DIRECTORY`.
- **Key artifacts**: `.specify/memory/constitution.md` (project principles); `specs/<feature>/spec.md` (what to build and why); `specs/<feature>/plan.md` (technical design); `specs/<feature>/tasks.md` (ordered work and progress); `specs/<feature>/checklists/` (requirements-quality checks); `.specify/feature.json` (active feature).
- **Checklist semantics**: custom checklists are reviewer-owned requirements-quality review artifacts — mark an item `[x]` only when the reviewer determines that requirement-quality criterion is satisfied; checked custom items do **not** mean implementation work is complete. `/speckit-implement` reads checklist checkbox state as a gate before implementation and asks before proceeding if any items are unchecked; it does not change any checklist files or markers. The built-in `checklists/requirements.md` checklist is maintained by `/speckit-specify` and `/speckit-clarify`, while custom checklists remain reviewer-owned.
- **Skills vs. terminal**: `/speckit-*` skills are agent skills invoked in your coding agent's chat, not terminal commands; only CLI installation and project setup use the terminal. Examples here use GitHub Copilot's default skills mode (`/speckit-*`); other agents and modes use different syntax (see the command-invocation reference).
- **Phased implementation**: `/speckit-implement` executes the tasks in `tasks.md` in dependency order — run it once to build everything, or scope it to one phase at a time for large features.
- **Experimental goals** (the research hypotheses behind SDD): technology independence (the process is not tied to specific technologies, languages, or frameworks); enterprise constraints (mission-critical development with organizational constraints and compliance); user-centric development (different user cohorts, from vibe-coding to AI-native approaches); creative and iterative processes (parallel implementation exploration, robust iterative workflows, upgrades and modernization).

## Mental Models

- Think of the specification as **executable intent**: code is generated from it and then checked back against it (Converge), not the other way around.
- Use the **what/why lens** in `/speckit-specify` and the **how lens** in `/speckit-plan` — keep the tech stack out of the specification phase; implementation detail belongs in planning.
- Think of custom checklists as **unit tests for requirements, not for code** — they certify requirement quality, and a human reviewer owns the checkboxes.
- Use the shorter path when the feature is small; add clarify/checklist/analyze when production risk justifies the gates.
- Think of `.specify/feature.json` as the **single pointer to active work** — branch switches don't move it.

## Anti-patterns

- **One-shot code generation from prompts**: SDD is multi-step refinement; skipping the artifacts loses the durable context each phase feeds forward.
- **Focusing on the tech stack during the specification phase**: specify the what and why; stack and architecture decisions belong to `/speckit-plan`.
- **Planning on top of ambiguity**: run `/speckit-clarify` before planning when the spec is underspecified, optionally with a focus area.
- **Treating checked custom checklist items as implementation-complete**: they certify requirement quality only; implementation status lives in `tasks.md`.
- **Implementing despite `/speckit-analyze` findings**: analyze is read-only — fix flagged conflicts, gaps, and ambiguities at the source and re-run before implementing.
- **Expecting `git checkout` to switch the active feature**: update `.specify/feature.json` or set `SPECIFY_FEATURE_DIRECTORY` instead.
- **Treating bug fixing or idea assessment as prerequisites for SDD**: they are independent processes with their own entry points.

## Code Examples

```bash
# Terminal: install the CLI and initialize the project (requires uv)
uv tool install specify-cli
specify init taskify --integration copilot
cd taskify
# For CI / agent harnesses, add --non-interactive so unspecified choices use documented defaults
```

```text
# Agent chat: the running example's key invocations, one at a time, reviewing each result
/speckit-constitution Taskify is a "Security-First" application. All user inputs must be validated. We use a microservices architecture. Code must be fully documented.

/speckit-specify Develop Taskify, a team productivity platform where predefined users create projects, assign tasks, comment, and move tasks across Kanban columns (To Do, In Progress, In Review, Done). Five users (one product manager, four engineers), three sample projects, no login for this first phase.

/speckit-clarify Focus on task card behavior — status changes, comment permissions, and user assignment.

/speckit-plan Use .NET Aspire with Postgres. The frontend is Blazor Server with drag-and-drop boards and real-time updates. Expose REST APIs for projects, tasks, and notifications.

/speckit-checklist
/speckit-tasks
/speckit-analyze
/speckit-implement
/speckit-converge
```

- **What it demonstrates**: the full-path SDD workflow for the running example — constitution sets ground rules once per project; specify captures the what/why with no tech stack; clarify resolves ambiguities with a focus area; plan introduces the stack (.NET Aspire, Postgres, Blazor Server, REST APIs); checklist, tasks, analyze act as quality gates; implement executes dependency-ordered tasks (gated on checklist state); converge verifies completeness and closes the loop.

## Reference Tables

**Development phases** (from `how-to/sdd.md`):

| Phase | Focus | Key activities |
| --- | --- | --- |
| 0-to-1 Development ("Greenfield") | Generate from scratch | Start with high-level requirements; generate specifications; plan implementation steps; build production-ready applications |
| Creative Exploration | Parallel implementations | Explore diverse solutions; support multiple technology stacks & architectures; experiment with UX patterns |
| Iterative Enhancement ("Brownfield") | Brownfield modernization | Add features iteratively; modernize legacy systems; adapt processes |

**Skills and their purpose** (from `cheat-sheet.md`; `*` = optional quality gate):

| Skill | Purpose |
| --- | --- |
| `/speckit-constitution` | Establish project principles (once per project) |
| `/speckit-specify` | Define the **what** and **why** |
| `/speckit-clarify`* | Resolve ambiguities |
| `/speckit-plan` | Design the **how** and choose the stack |
| `/speckit-checklist`* | Create a requirements-quality checklist |
| `/speckit-tasks` | Produce dependency-ordered tasks |
| `/speckit-analyze`* | Check artifacts for inconsistencies; read-only |
| `/speckit-implement` | Execute the tasks |
| `/speckit-converge` | Find gaps and append remaining tasks |

Review and mark custom checklists yourself. If convergence adds tasks, repeat **implement → converge** until converged.

**Key artifacts** (from `cheat-sheet.md`):

| Path | Contents |
| --- | --- |
| `.specify/memory/constitution.md` | Project principles |
| `specs/<feature>/spec.md` | What to build and why |
| `specs/<feature>/plan.md` | Technical design |
| `specs/<feature>/tasks.md` | Ordered work and progress |
| `specs/<feature>/checklists/` | Requirements-quality checks |
| `.specify/feature.json` | Active feature; switching Git branches alone does not change it |

**Independent sibling processes** (from `cheat-sheet.md`; each uses the same slug for every step):

| Process | Terminal setup | Agent-chat steps | Outcome |
| --- | --- | --- | --- |
| Fix a bug | `specify extension add bug` | `/speckit-bug-assess "symptom" slug=login` → `/speckit-bug-fix slug=login` → `/speckit-bug-test slug=login` | Assess the cause, fix it, then verify the original symptom |
| Assess an idea | `specify extension add assess` | `/speckit-assess-intake "idea" slug=offline` → `/speckit-assess-research` → `/speckit-assess-define` → `/speckit-assess-shape` → `/speckit-assess-decide` (all `slug=offline`) | `go`, `needs-clarification`, or `kill` — not an implementation |

## Worked Example

**Taskify, end-to-end** (the running example reconstructed from `quickstart.md`): Taskify is a small team productivity platform.

1. **Terminal setup**: `uv tool install specify-cli`, then `specify init taskify --integration copilot`, `cd taskify`. Launch your coding agent in the project directory.
2. **Constitution (once per project)**: `/speckit-constitution` with the principles as arguments — Taskify is "Security-First", all user inputs validated, microservices architecture, fully documented code. Every later step is evaluated against these ground rules.
3. **Specify**: `/speckit-specify` with a natural-language description focused on what and why — predefined users create projects, assign tasks, comment, and move tasks across Kanban columns (To Do, In Progress, In Review, Done); five users (one product manager, four engineers), three sample projects, no login for this first phase. No tech stack mentioned.
4. **Clarify** (full path): `/speckit-clarify Focus on task card behavior — status changes, comment permissions, and user assignment.` Targeted questions are folded back into the spec before planning begins.
5. **Plan**: `/speckit-plan Use .NET Aspire with Postgres. The frontend is Blazor Server with drag-and-drop boards and real-time updates. Expose REST APIs for projects, tasks, and notifications.` This is where implementation detail belongs — design artifacts are generated from the spec.
6. **Checklist** (full path): `/speckit-checklist` generates a custom requirements-quality checklist; a reviewer marks items `[x]` only when each criterion is genuinely satisfied.
7. **Tasks**: `/speckit-tasks` generates an actionable, dependency-ordered `tasks.md` from the design artifacts.
8. **Analyze** (full path): `/speckit-analyze` reports conflicts, gaps, and ambiguities across `spec.md`, `plan.md`, and `tasks.md` — read-only; fix issues at the source and re-run before implementing.
9. **Implement**: `/speckit-implement` executes `tasks.md` in dependency order, first reading checklist checkbox state as a gate and asking before proceeding if anything is unchecked. Run once for everything, or scope to one phase at a time for large features.
10. **Converge**: `/speckit-converge` checks the codebase against the spec, plan, and tasks. If gaps are found, new tasks are appended to `tasks.md` — run `/speckit-implement` and converge again until it reports **Converged**. Then proceed to review or open a PR.

Throughout: invoke each skill separately in the agent's chat and review its result before moving to the next step; the active feature is resolved from `.specify/feature.json`, not the Git branch.

## Key Takeaways

1. The exact core formulation: **Specify → Plan → Tasks → Implement → Converge** — with `/speckit-constitution` once per project up front, and `/speckit-clarify`, `/speckit-checklist`, `/speckit-analyze` as optional quality gates on the full path.
2. Specifications become executable: intent (what/why) is captured before technical decisions (how), and code is checked back against the recorded intent.
3. Each phase produces a durable Markdown artifact that feeds the next — review every result before proceeding; this is multi-step refinement, not one-shot generation.
4. The active feature comes from `.specify/feature.json` (or `SPECIFY_FEATURE_DIRECTORY`), never from the checked-out Git branch.
5. `/speckit-analyze` is read-only; `/speckit-implement` gates on checklist state without modifying checklists; custom checklists are reviewer-owned and certify requirement quality, not implementation completeness.
6. Converge closes the loop: repeat **implement → converge** until it reports **Converged**, then review or open a PR.
7. SDD is one of three independent processes — bug fixing (`specify extension add bug`) and idea assessment (`specify extension add assess`) have their own slug-scoped command sequences and are not prerequisites for SDD.
8. Spec Kit does not prescribe how teams preserve or mutate `spec.md`, `plan.md`, and `tasks.md` after requirements change — see the persisting-specs and evolving-specs guides; use contract-driven development when components expose interfaces to external consumers.

## Connects To

- **Ch 01**: overview and the history of the core sequence (Converge added June 2026).
- **Ch 02**: installation and `specify init` — everything before the first `/speckit-*` skill.
- **Ch 04**: agentic SDD reference — full detail on every command's arguments, output, phased implementation, and interactions.
- **Ch 05 / Ch 06**: bug fixing and idea assessment — the independent sibling processes summarized in the cheat sheet.
- **Ch 08**: adopting Spec Kit in existing projects (brownfield path) before starting this workflow on established codebases.
- **Ch 09**: persisting specifications, evolving specs, contract-driven development, and customization of the process.
- **Ch 12**: command invocation syntax for agents other than Copilot's default skills mode.
- **External concept**: the complete SDD methodology (`spec-driven.md`) and the core templates in the repository.

<!-- Sources: quickstart.md, cheat-sheet.md, how-to/sdd.md -->
