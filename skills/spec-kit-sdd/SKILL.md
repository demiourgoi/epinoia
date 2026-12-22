---
name: spec-kit-sdd
description: "Knowledge base from \"GitHub Spec Kit\" by GitHub Spec Kit contributors. Use when applying Spec-Driven Development, Specify CLI, bug fixing, idea assessment, catalogs, integrations, extensions, presets, workflows, workflow steps, or bundles; studying the documentation; or referencing its commands and contracts."
license: MIT
---

<!-- argument-hint: [topic, framework name, command, or chapter number] -->

# GitHub Spec Kit
**Author**: GitHub Spec Kit contributors | **Sources**: 127 Markdown files (~109,100 words) | **Chapters**: 17 | **Generated**: 2026-12-22

## How to Use This Skill

- **Without arguments** — load the core frameworks and decision rules below.
- **With a topic** — ask about `catalog trust`, `preset strategies`, `workflow resume`, `monorepos`, or another indexed topic; I find and read the relevant chapter.
- **With a chapter** — ask for `ch05` or `ch15`; I load that chapter file.
- **Browse** — ask “what chapters do you have?” to see the full index.
- **With an exact command or field** — I verify the chapter reference before answering; invocation spelling and contracts can vary by integration and Spec Kit version.

When you ask about a topic not covered below, I read the relevant chapter file before answering.

---

## Core Frameworks & Mental Models

### 1. Choose the entry point before choosing commands

- **Use Spec-Driven Development (SDD) when building a feature or application.** The core sequence is **Specify → Plan → Tasks → Implement → Converge**. Specifications become executable: durable Markdown artifacts carry intent into implementation and verification instead of being discarded after coding.
- **Use bug fixing when behavior is broken, without running SDD first.** The independent flow is **assess → fix → test**. Only the fix stage edits source; the test verdict is `verified`, `partial`, or `failed`, and evidence never gets upgraded into a stronger claim.
- **Use idea assessment when deciding whether an idea deserves investment.** Its independent flow is **intake → research → define → shape → decide**, producing an evidence-backed `go`, `needs-clarification`, or `kill` outcome. A decision to proceed does not automatically start implementation.
- **Do not treat the three entry points as mandatory phases of one process.** SDD ships in core; bug fixing and assessment are opt-in bundled extensions.

### 2. Carry intent through artifacts and quality gates

- **Start with a constitution once per project.** Then use `/speckit.specify` before `/speckit.plan`; command spelling varies by integration, so follow the active integration’s invocation contract.
- **Add clarify, checklist, and analyze only when their risk is present.** Ambiguity calls for clarify; acceptance criteria call for checklists; cross-artifact inconsistency calls for read-only analyze. Only `/speckit.specify` is strictly required before planning.
- **Use each artifact as input to the next.** Specify captures intent, Plan records technical decisions, Tasks bounds implementation, Implement works in stages, and Converge appends evidence rather than rewriting history.
- **Read checklist marks as reviewer approval, not proof of implementation.** Use the convergence loop when verification exposes gaps; do not silently edit analyze reports or collapse dissent into a green checklist.

### 3. Scale without losing the plot

- **Use In-Place Adoption on existing code:** establish a reviewable baseline, initialize in place, and make one bounded first change.
- **Use Directory-Scoped Projects in a monorepo.** Project selection and feature selection are separate axes (`SPECIFY_INIT_DIR` and `SPECIFY_FEATURE_DIRECTORY`); resolve the nearest `.specify/` deliberately and never assume fallback or constitution inheritance.
- **Use Bounded Implementation Runs when context is the constraint.** If a feature exceeds a safe run, decompose it with **Spec of Specs**: a roadmap, immutable feature IDs, bidirectional links, and roadmap-first synchronization.
- **Use Contract-Driven Development across components.** Give each contract one authoritative owner, agree it before dependent implementation, share it deliberately, and roll out provider-first with an explicit rollback path.
- **Choose a persistence model after delivery.** Specs may remain spec-first, anchored to code, or treated as source; retiring or evolving them requires an explicit decision, not neglect.

### 4. Keep CLI, project state, and credentials explicit

- **Run `specify init` once per project, not before every task.** Installation and upgrade are different operations; CLI upgrades and project-file upgrades are separate tracks (`specify self upgrade` versus `specify integration upgrade <key>` and `specify extension update`).
- **Use artifact introspection before changing generated state.** The JSON `list`/`info`/`lookup` surface is read-only and exposes active versus hidden assets, composition stacks, and ownership.
- **Treat authentication as opt-in and host-scoped.** Do not send credentials to unrelated hosts or across redirects; use the documented provider, scheme, and TLS configuration.
- **Treat the MCP server as an experimental local stdio boundary.** Use its typed tools and pagination rather than assuming a remote or unrestricted service.

### 5. Separate discovery from trust

- **Use catalogs to discover components, not to endow them with trust.** A listing is not an audit or endorsement. Community sources remain discovery-only until you vet them and mark the source install-allowed.
- **Resolve each component type through its own catalog stack.** Learn whether that stack uses first-match or priority-based precedence; priority alone does not make an untrusted source installable.
- **Treat an explicit `source` as an assertion about the winning catalog, not a precedence override.** A mismatch should fail rather than silently fall through to another catalog.
- **Prefer private or offline hosting when the content requires it.** Do not paste internal catalog URLs or credentials into untrusted project configuration.

### 6. Pick the right composable primitive

- **Use an integration to connect an agent.** Its contract covers lifecycle commands, delivery route, output format, invocation spelling, multi-install safety, and optional workflow dispatch. Only the default integration receives the shared registrations and template alignment.
- **Use an extension to add capability:** commands, hooks, runtime events, templates, or scripts, independently versioned under `.specify/extensions/<id>/`.
- **Use a preset to change existing behavior without forking core.** Each logical file resolves through **project-local overrides → enabled presets → enabled extensions → core defaults**; compose with `replace`, `prepend`, `append`, `wrap`, or `replace-section` according to the contribution type.
- **Use a workflow to automate a multi-step process.** YAML chains commands, prompts, shell tasks, control flow, and review gates; checkpoints let `specify workflow resume` replay completed occurrences into context instead of re-executing them.
- **Use a workflow step for reusable executable behavior.** The engine owns sequencing, state, checkpoints, and resume; every step implements `validate(config)` and a stateless, thread-safe `execute(config, context) -> StepResult`.
- **Use a bundle to compose existing primitives, not to add runtime behavior.** `bundle.yml` declares components and references; expansion is depth-first in declaration order, followed by the declaring bundle’s own components, into one flat plan grouped as extensions, presets, steps, then workflows.

### 7. Resolve conflicts and ownership deliberately

- **In preset and template stacks, read the winning layer before editing.** A local override can hide a preset, and an extension can hide core; changing the lower layer may have no visible effect.
- **In bundles, expect the declaring bundle’s own component declaration to win over referenced declarations**, with an override warning and origin chain. Repeated references must agree; cycles and incompatible versions fail instead of producing ambiguous installs.
- **Respect bundle graph limits:** at most 10 reference-nesting levels and 50 distinct referenced bundle IDs, excluding the root. Use `.specify/bundle-records.json` to understand required, contributed, and installed versions before removing or updating anything.
- **In agentic SDLC, keep humans and deterministic checks in charge.** Agents can assess, develop, and investigate; tests, lint, scanning, maintainers, and release gates remain the proceed-or-merge authority. Treat the project’s SDLC as a map and production practice, not a universal recipe.

---

## Chapter Index

| # | Title | Key Frameworks |
|---|-------|----------------|
| [ch01](chapters/ch01-overview-history.md) | Overview & History | Independent entry points; core SDD sequence; composable primitives |
| [ch02](chapters/ch02-installation-upgrade.md) | Installation & Upgrade | Install-route decisions; two-track upgrades; manifest-aware project upgrade |
| [ch03](chapters/ch03-sdd-foundations-quickstart.md) | SDD Foundations & Quickstart | Executable specifications; quality gates; convergence loop |
| [ch04](chapters/ch04-agentic-sdd-reference.md) | Agentic SDD Reference | SDD command pipeline; optional gates; converge loop |
| [ch05](chapters/ch05-bug-fixing.md) | Bug Fixing | Assess → fix → test; slug workspaces; extension hooks |
| [ch06](chapters/ch06-idea-assessment.md) | Idea Assessment | Five-stage pipeline; prerequisites; needs-clarification revisit loop |
| [ch07](chapters/ch07-agentic-sdlc.md) | Agentic SDLC | SDLC stage map; three work modes; human-gated workflows |
| [ch08](chapters/ch08-adoption-complex-features.md) | Adoption & Complex Features | In-Place Adoption; Directory-Scoped Projects; Bounded Runs; Spec of Specs |
| [ch09](chapters/ch09-contracts-evolution-customization.md) | Contracts, Evolution & Customization | Authoritative ownership; provider-first rollout; persistence models; evolution loop |
| [ch10](chapters/ch10-core-cli-configuration-local-development.md) | Core CLI, Configuration & Local Development | Two-axis resolution; artifact introspection; host-scoped auth; stdio MCP |
| [ch11](chapters/ch11-catalogs-trust-community.md) | Catalogs, Trust & Community | Catalog stacks; precedence models; install-allowed versus discovery-only |
| [ch12](chapters/ch12-integrations.md) | Integrations | Lifecycle commands; delivery routes; invocation and dispatch contracts |
| [ch13](chapters/ch13-extensions.md) | Extensions | Extension manifest; hooks versus events; layered configuration; publishing |
| [ch14](chapters/ch14-presets.md) | Presets | Four-layer resolution; composition strategies; catalog trust |
| [ch15](chapters/ch15-workflows.md) | Workflows | YAML definitions; run–pause–resume; expressions; functions; overlays |
| [ch16](chapters/ch16-workflow-steps.md) | Workflow Steps | Built-in types; `StepBase` contract; capture and verdict inputs; step packages |
| [ch17](chapters/ch17-bundles.md) | Bundles | Bundle manifest; reference expansion; installed records; publishing |

## Topic Index

- **Agentic SDLC** → ch07
- **Artifact introspection** → ch10
- **Authentication** → ch10
- **Bounded implementation runs** → ch08
- **Bug fixing** → ch01, ch05
- **Bundle manifests and records** → ch17
- **Catalog trust and precedence** → ch11, ch13, ch14, ch15, ch16, ch17
- **Checklists and quality gates** → ch03, ch04
- **Command invocation** → ch04, ch12
- **Convergence** → ch03, ch04, ch09
- **Contract-driven development** → ch09
- **Customization** → ch09
- **Environment variables** → ch10
- **Extensions** → ch01, ch13
- **Feature and project resolution** → ch08, ch10
- **Hooks and runtime events** → ch05, ch13
- **Idea assessment** → ch01, ch06
- **Installation and upgrade** → ch02
- **Integrations** → ch12
- **MCP server** → ch10
- **Monorepos** → ch08
- **Overlays and slots** → ch15
- **Persistence models** → ch09
- **Presets** → ch14
- **Reference expansion** → ch17
- **Resume and checkpoints** → ch15, ch16
- **SDD commands** → ch04
- **Spec evolution** → ch09
- **Spec of Specs** → ch08
- **Spec-Driven Development** → ch01, ch03, ch04
- **Specify CLI** → ch02, ch10
- **Step packages** → ch16
- **Workflow expressions and functions** → ch15
- **Workflow steps** → ch16
- **Workflows** → ch15

## Supporting Files

- [glossary.md](glossary.md) — key terms with definitions and chapter references
- [patterns.md](patterns.md) — reusable techniques, workflows, and design patterns
- [cheatsheet.md](cheatsheet.md) — decision rules, trade-offs, thresholds, and smells

---

## Scope & Limits

This skill synthesizes the 127 Markdown sources under `docs/` as of 2026-12-22; it does not replace version-matched documentation or source code. Community listings, integration counts, release details, and third-party content are volatile: verify current sources and trust policy before installing anything. For hands-on implementation in a codebase, combine this knowledge with the project’s own instructions and tools.
