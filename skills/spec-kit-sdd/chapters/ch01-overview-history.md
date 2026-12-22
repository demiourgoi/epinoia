# Chapter 1: Overview & History

## Core Idea

Spec Kit gives your coding agent structured processes that keep intent and evidence ahead of implementation: the core Spec-Driven Development (SDD) sequence **Specify → Plan → Tasks → Implement → Converge** ships ready to use, while bug fixing and idea assessment are bundled, opt-in extensions. What began in August 2025 as a toolkit for making specifications the starting point of AI-assisted development has grown into an extensible harness of composable primitives — integrations, extensions, presets, workflows, and workflow steps — for coding agents, software delivery processes, and other structured work.

## Frameworks Introduced

- **Three independent process entry points**: Spec-Driven Development (build a feature or application), bug fixing (diagnose and repair broken behavior), and idea assessment (decide whether an idea deserves investment).
  - When to use: choose by need, per the "Choose your process" table — these are independent entry points, not mandatory phases. SDD ships in core; bug fixing and assessment are bundled, opt-in extensions. Assessment can stand alone; a decision to proceed does not automatically start implementation.
  - How: install Spec Kit, initialize a project for your coding agent, then follow the matching quickstart. Adding Spec Kit to an established codebase? Start with the existing-project guide instead.
- **The core SDD sequence**: **Specify → Plan → Tasks → Implement → Converge**.
  - When to use: the default process for building a feature or application; define what to build before building it.
  - How: each phase produces a Markdown artifact that feeds the next — rich templates, quality checklists, and cross-artifact analysis come out of the box, giving the agent structured context instead of ad-hoc prompts.
  - Why it works: durable artifacts carry intent forward phase by phase, and Converge (added June 2026) closes the loop by assessing the code against the specification, plan, and tasks rather than treating implementation as the endpoint.
- **The five composable primitives** (the model the project grew into during February–April 2026):
  - **Integrations** connect Spec Kit to coding agents — 43 integration options: 41 coding-agent integrations, plus `generic` for other tools and `none` for agent-neutral scaffolding. Switch freely between agents with a single command; no lock-in.
  - **Extensions** add capabilities, commands, templates, scripts, and hooks.
  - **Presets** customize or replace behavior (templates and commands become replaceable or composable while preserving the same CLI experience).
  - **Workflows** automate multi-step processes, coordinating reusable steps instead of requiring manual invocation of every command.
  - **Workflow steps** provide reusable units of workflow behavior.
  - **Bundles** (added June–July 2026) package extensions, presets, workflows, and steps as a coherent, versioned setup for a role or team, optionally targeting a specific integration.
  - When to use: tune the core process with presets, extend it with extensions, orchestrate it with workflows, and package it all as shareable bundles — or replace the process entirely. The process itself lives in these building blocks, so you are never locked to SDD, or even to software.
- **The three original development paths** (present from the first full check-in, and still valid):
  - **0-to-1 Development ("Greenfield")**: generates a new system from requirements.
  - **Creative Exploration**: compares parallel implementations, technology choices, and experience designs.
  - **Iterative Enhancement ("Brownfield")**: adds features to and modernizes existing systems.
  - All three moved from durable planning artifacts into implementation via the core sequence.

## Key Concepts

- **Specify CLI (`specify`)**: initializes projects and manages integrations, extensions, presets, workflows, workflow steps, and bundles. Process commands such as `/speckit.specify` run inside your coding agent, not in the terminal.
- **Durable artifacts**: specs, plans, and tasks remain useful beyond a single prompt or agent session — each phase's Markdown artifact feeds the next.
- **Convergence loop**: `/speckit.converge` assesses the codebase against the specification, plan, and tasks, then appends traceable tasks for remaining gaps; those tasks return to `/speckit.implement`, creating a loop without rewriting the specification or plan.
- **Agent independence**: centrally configured, agent-specific scaffolding keeps the process independent of any one model or tool; teams can change coding agents without abandoning their development method.
- **Catalog listing ≠ endorsement**: a catalog listing made a component visible, but did not mean its code had been audited or endorsed. Featuring community projects is not an audit or endorsement — review their source code before installation and use.
- **Runtime events vs command hooks** (July 2026): agent-native runtime events let extensions react to coding-agent lifecycle events (session start, tool use) by executing scripts directly, rather than asking the agent to follow additional instructions.

## Mental Models

- Think of the process as **structured context delivery**: each phase's Markdown artifact feeds the next, replacing ad-hoc prompts with recorded intent.
- Use SDD when building, bug fixing when repairing, assessment when deciding — independent entry points, not phases of one mandatory pipeline.
- Think of the five primitives as **machinery, not method**: the process itself lives in these building blocks and can be modified, automated, or replaced.
- Use the history's enduring themes as design heuristics: intent comes before implementation; artifacts should be durable; the process should be agent-independent; the method should adapt to the work; the community shapes the kit.

## Anti-patterns

- **Treating the three processes as mandatory sequential phases**: they are independent entry points; assessment can stand alone, and a "go" decision does not automatically start implementation.
- **Assuming community catalog listings are audited or endorsed**: visibility in a catalog is not a security review — inspect source before installing.
- **Tying the method to a single agent or scenario**: agent-independence was part of the project from the start; the original paths explicitly covered greenfield, parallel exploration, and brownfield work.
- **Reading version 1.0.0 as a frozen shape**: the release "marked a year of work rather than a promise that the project was finished or its shape frozen" — in the lead maintainer's words, 1.0.0 is **now just a number**; as agents make adapting to change less expensive, value moves from stability to adaptability.

## Code Examples

```bash
uv tool install specify-cli
specify init my-project --integration copilot
```

- **What it demonstrates**: the minimal install-and-initialize path from the landing page. After this, process commands (such as `/speckit.specify`) run inside your coding agent's chat, not in the terminal; only CLI installation and project setup use the terminal.

## Reference Tables

**Choose your process** (from `index.md`):

| What you need | Process | What you get |
| --- | --- | --- |
| Build a feature or application | Spec-Driven Development | A specification carried through planning, implementation, and convergence |
| Diagnose and repair broken behavior | Bug fixing | An assessed cause, scoped fix, and recorded verification |
| Decide whether an idea deserves investment | Idea assessment | An evidence-backed go, clarify, or stop decision |

**Stewardship periods** (from `overview/history.md`):

| Period | Stewardship |
| --- | --- |
| August 2025 – January 2026 | Founding: Den Delimarsky and John Lam conceived Spec Kit; Den authored the initial commit on August 21, 2025 |
| January 22, 2026 – present | Community stewardship: Manfred Riem took over as lead maintainer; the global `CODEOWNERS` change to `@mnriem` became publicly visible February 23 |

**Milestone timeline** (from `overview/history.md`):

| Period | Milestone |
| --- | --- |
| Aug 21, 2025 | Repository history begins: Specify CLI, reusable templates, core SDD paths, multi-agent scaffolding from the start |
| Feb–Apr 2026 | Modular extension system (Feb, community contribution from Michal Bachorik); pluggable presets (Mar); registry-backed integration architecture; core assets embedded in the Python package for offline/air-gapped init; workflow engine with catalog-distributed automation and built-in step types, plus integration catalog (Apr) |
| Jun 5, 2026 | v0.9.5 introduces the bundled, opt-in `bug` extension (assess → fix → test) |
| Jun 2026 | `/speckit.converge` closes the core delivery loop; workflow step catalog makes custom step types community-installable; bundles package components into coherent setups |
| Jul 17, 2026 | v0.13.0 introduces the bundled, opt-in `assess` extension (intake → research → define → shape → decide); agent-native runtime events; PyPI publishing added; Python joins Bash and PowerShell as a script type |
| Aug 21, 2026 | v1.0.0 first anniversary (docs then reported 38 coding-agent integrations, 157 community extensions, 33 presets, 270+ contributors); Copilot initialization switches to skills by default; project begins applying its own idea-assessment process via the `feature-assess` agentic workflow |
| Sep 2026 | Presets gain explicit extension dependencies; workflows gain named slots; steps carry their own integration configuration; `specify artifact` command group exposes composition stacks as JSON; Azure Cosmos DB team announces the first database extension |
| Oct–Nov 2026 | Experimental local MCP server (read-only: version info, artifact inspection, installed-workflow listing); coding-agent adapters installable from catalogs; workflows call other workflows; bundles reference other bundles; run-scoped workflow definitions inspectable via `specify workflow definition` |

**Project stats at the time of the docs** (from `index.md`): 147K+ GitHub stars, 320+ contributors, 43 integration options, 186 community extensions, 42 community presets, 11 friend projects.

## Worked Example

A team has two items on its plate: a broken login flow in an existing application, and a rough idea for a new reporting module. Walking the "Choose your process" decision end-to-end:

1. **Broken login flow** → this is broken behavior, so route to **bug fixing**: the expected outcome is an assessed cause, a scoped fix, and recorded verification. Bug fixing is a bundled, opt-in extension, so it must be added before use — it is not part of core SDD.
2. **Reporting module idea** → this is an investment decision, so route to **idea assessment** first: the expected outcome is an evidence-backed *go*, *clarify*, or *stop* decision. Assessment can stand alone; even a "go" does not automatically start implementation.
3. **Only if the assessment returns "go"** would the team later enter **SDD** (core, no extension needed) to carry a specification through planning, implementation, and convergence.

This mirrors the project's own history: the `assess` extension's intake → research → define → shape → decide process evaluates an idea *before* it enters SDD, and in August 2026 the project began applying its own idea-assessment process to incoming feature requests through the `feature-assess` agentic workflow — Spec Kit used to help maintain Spec Kit itself. The key decision rule: match the entry point to the need; none of the three processes is a prerequisite for another.

## Key Takeaways

1. The exact core formulation is **Specify → Plan → Tasks → Implement → Converge**; the founding-era sequence was four steps (**Specify → Plan → Tasks → Implement**), and Converge was added in June 2026 to check whether implementation satisfies recorded intent.
2. SDD ships in core; bug fixing and idea assessment are bundled, opt-in extensions and independent entry points — not mandatory phases.
3. The project evolved from an SDD toolkit into five composable primitives (integrations, extensions, presets, workflows, workflow steps) plus bundles; the process itself lives in these building blocks.
4. Each SDD phase produces a Markdown artifact that feeds the next — structured context instead of ad-hoc prompts.
5. Enduring themes: intent before implementation, durable artifacts, agent independence, adaptability to the work, and community shaping.
6. Catalog visibility is not endorsement; review community components before installing.
7. Stewardship moved from founders Den Delimarsky and John Lam (Aug 2025–Jan 2026) to community steward Manfred Riem (Jan 22, 2026–present); v1.0.0 shipped on the first anniversary, August 21, 2026.

## Connects To

- **Ch 02**: installation and upgrade — how to get the `specify` CLI this chapter introduces.
- **Ch 03**: SDD foundations & quickstart — the hands-on walkthrough of the core sequence named here.
- **Ch 04**: agentic SDD reference — full command detail for the core process.
- **Ch 05 / Ch 06**: bug fixing and idea assessment — the opt-in processes introduced as independent entry points.
- **Ch 07**: the Spec Kit project's own agentic SDLC, including where it uses Spec Kit itself.
- **Ch 11**: catalogs, trust, and community — the discovery model behind the ecosystem stats.
- **Ch 13–Ch 17**: extensions, presets, workflows, workflow steps, and bundles — the five primitives and their composition.
- **External concept**: Spec-Driven Development methodology (`spec-driven.md` in the repository).

<!-- Sources: index.md, overview/history.md -->
