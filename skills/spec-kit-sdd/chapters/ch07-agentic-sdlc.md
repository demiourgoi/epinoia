# Chapter 7: Agentic SDLC

## Core Idea
Spec Kit's own development layers agentic work onto a conventional software delivery life cycle rather than replacing it: agents assess feature requests, help develop substantial changes, and investigate bugs, while deterministic tests, lint, scanning, and releases remain ordinary GitHub Actions and maintainers make every proceed-or-merge decision. The result is a production practice to learn from — explicitly not a prescribed recipe.

## Frameworks Introduced
- **The SDLC stage map**: Planning → Requirements → Design → Development → Testing → Deployment → Maintenance.
  - When to use: as a map for locating where work and automation live in a project.
  - How: treat the stages as a map, not a required sequence — work can begin wherever its starting material and goal call for it (a feature request in planning, an existing change in testing, a bug report in maintenance); stages can overlap, repeat, or be skipped, and feedback from maintenance can inform the next planning cycle. Why it works: one feature issue can feed an assessment, record requirements, and carry design discussion without forcing every item through every stage.
- **Three work modes**: regular automation, agent automation, and human work — a stage can combine them.
  - When to use: when deciding what kind of worker should own a given activity.
  - How: **regular automation** (scripts and bots) follows predefined rules — checks, dependency updates, releases — and does not interpret feature requests or choose designs; **agent automation** (a coding agent) interprets context and produces an assessment, SDD artifacts, a proposed change, or a test report, whether contributor-invoked, self-run, or label-triggered; **human work** frames issues, discusses approaches, writes or revises changes, reviews evidence, applies labels, and decides whether to proceed or merge. Running an agent on GitHub Actions does not make its reasoning a deterministic script.
- **Human-gated agentic workflows**: repository-owned agentic workflows activated by maintainer-applied labels.
  - When to use: in a public project where a new issue is untrusted input, not permission to run an agent.
  - How: a maintainer applies the trigger label (e.g. labeling a feature request for assessment, or `pr-assess` on a PR); the workflow runs its agentic stages and posts evidence; a human decides how to act on the verdict. Filing an issue never launches an agent by itself — the issue starts with `needs-triage`.
- **Layered adoption**: agentic practices added incrementally onto an existing SDLC.
  - When to use: when introducing agents into a project that already has conventional checks and releases.
  - How: keep repeatable work (tests, lint, scanning, publishing) in deterministic automation; add agentic workflows for bounded tasks that require interpretation; use SDD on substantial features; require disclosure so contributor-run agents stay visible. The Spec Kit timeline (Reference Tables) shows these as separate additions, not steps every issue must follow — and there is no automatic handoff between assessment and SDD.

## Key Concepts
- **Agentic workflow**: a repository workflow in which an agent interprets evidence or proposes a change; contrasted with regular automation, which follows predefined rules.
- **Dogfooding**: the project using Spec Kit itself where its processes fit — e.g. the `feature-assess` workflow consumes the bundled `assess` extension, and the historical bundler feature produced its constitution, spec, plan, and tasks through SDD.
- **AI disclosure policy**: the contribution requirement to disclose the tool, model, settings or mode, and extent of AI assistance; agent-authored commits and comments need their own attribution. The known bug-fix and community-catalog workflows are exempt because their agent identity is inherent. Disclosure provides provenance, not a lower evidence or review bar.
- **Trust boundary**: for this public project, a new issue is untrusted input; a maintainer activates each repository-owned agentic workflow with its label and decides when work advances.
- **`pr-assess` outcome labels**: `pr-description-aligned`, `pr-description-needs-update`, or `pr-description-inconclusive`, applied by the pr-assess workflow after comparing a PR description with the cumulative diff.
- **Spec Kit workflows vs. GitHub Actions workflows**: the project ships Spec Kit's own extensions, presets, workflows, and bundles (e.g. the `assess` and `bugfix` bundles, the `lean` preset) — these are distinct from the repository's GitHub Actions workflows.
- **Convergence pass**: an SDD check of implementation against intent; the bundler work includes one that appended a missing task, complementing — not replacing — independent conventional checks.

## Mental Models
- Use the SDLC stages as a map, not a sequence: enter wherever the starting material and goal call for it, and let stages overlap, repeat, or be skipped.
- Think of agentic work as interpretation and conventional automation as repetition: agents handle bounded work that requires judgment about context; scripts handle repeatable checks and publishing.
- Think of maintainer labels as trust boundaries: in a public project, activation of an agentic workflow is a human decision, not an automatic consequence of filing an issue.
- Use "agentic" to mean human-amplified, not human-free: contributors still bring problems and changes, and maintainers still steer direction and review evidence.

## Anti-patterns
- **Treating the stage map as a mandatory sequence**: forcing every issue through all seven stages ignores that bounded changes can stay in an issue and PR.
- **Assuming an agent on GitHub Actions is deterministic**: running an agent in CI does not make its reasoning a predefined script; keep deterministic checks in conventional workflows.
- **Assuming automatic handoffs between processes**: a `go` assessment verdict does not automatically open a feature PR or start SDD; there is no automatic handoff between assessment and specification.
- **Treating catalog discovery as endorsement**: catalog discovery does not audit or endorse community code; users must review third-party components before use.
- **Assuming the project's bug workflows use the bundled bug extension**: today the repository's bug-assess/bug-fix/bug-test workflows do not consume it; having them do so is a direction for future work, not a current capability or promised release.
- **Skipping AI disclosure**: contributor-run agents must be disclosed (tool, model, settings or mode, extent); undisclosed agent work undermines provenance without lowering the review bar.

## Code Examples
```mermaid
flowchart LR
    P["Planning"] --> Q["Requirements"] --> D["Design"] --> I["Development"]
    I --> T["Testing"] --> R["Deployment"] --> M["Maintenance"]
```
- **What it demonstrates**: the traditional SDLC stages as a map of where the project's practices live — the arrows show one familiar path, not mandatory transitions; work can begin at any stage, and maintenance feedback can inform the next planning cycle.

## Reference Tables

| Work mode | What it does | What it never does |
| --- | --- | --- |
| Regular automation | Scripts and bots run checks, propose dependency updates (e.g. Dependabot's weekly pip and GitHub Actions PRs), and publish releases | Interpret feature requests or choose designs |
| Agent automation | A coding agent interprets context and produces an assessment, SDD artifacts, a proposed change, or a test report | Become deterministic by running on GitHub Actions |
| Human work | Frame issues, discuss approaches, write or revise changes, review evidence; maintainers apply labels and decide whether to proceed or merge | Imply people authored every assessment, spec, fix, or test report |

| `pr-assess` outcome label | Meaning |
| --- | --- |
| `pr-description-aligned` | The description matches the cumulative diff |
| `pr-description-needs-update` | Material omissions or contradictions found; suggested updates are description-only, not code-change alternatives |
| `pr-description-inconclusive` | No defensible alignment verdict |

The workflow removes up to two stale outcome labels, adds the selected outcome only when absent, posts a new standalone comment on every completed assessment (including matching reruns), reads repository and fork changes without executing contributor code, and gives an explanatory comment — not a verdict — for a mislabeled issue or closed PR. Reassessment is manual: remove and re-add the trigger label. It checks description alignment, not author intent or general code quality, and does not replace human review.

| Month | Selected milestones (★ = agentic) |
| --- | --- |
| August 2025 | GitHub Release automation added |
| September 2025 | Documentation deployment added; contribution guidelines began requiring AI-assistance disclosure |
| October 2025 | Markdown linting added to PR and `main` checks |
| February 2026 | Dependabot weekly dependency-update PRs; CodeQL workflow; Pytest CI and Ruff linting on PRs and pushes to `main` |
| May 2026 | ★ Extension and preset submissions gained catalog validation and draft PRs |
| June 2026 | ★ Agentic bug-assess workflow added; ★ bundler feature used Spec Kit's SDD process for its specification, plan, and tasks; PyPI publishing gained a conventional workflow; ShellCheck added |
| July 2026 | ★ Bug-fix workflow extended with a human handoff; ★ bug-test added a separate verification stage; ★ bundle submissions gained catalog automation |
| August 2026 | ★ `feature-assess` workflow began using Spec Kit's `assess` extension on feature requests |
| September 2026 | AI disclosure began requiring agent, model, settings, and extent; contribution guidance added attribution for agent-authored commits and comments |

Community submission titles require the `[Extension]:`, `[Preset]:`, and `[Bundle]:` prefixes respectively; a mismatch receives a comment and run link, then processing stops without validation or other changes.

## Worked Example
Two paths through the project's SDLC, reconstructed from its public workflows:

**Path A — a substantial feature request.** (1) *Planning*: a contributor files the feature request form (problem, proposed solution, alternatives, component, use cases); the issue starts with `needs-triage` and no agent runs. (2) A maintainer labels it for assessment; the `feature-assess` agentic workflow provisions the Specify CLI from the checkout, installs the bundled `assess` extension, and follows intake → research → define → shape → decide, posting its evidence and a `go`/`needs-clarification`/`kill` verdict to the issue. (3) *Requirements*: the maintainer decides how to act — a `go` informs the planning decision but opens no PR and starts no SDD automatically; for a substantial change, contributors expand requirements with Spec Kit's core SDD commands against the project's constitution (the historical bundler work preserved exactly this: a commit containing a constitution and feature specification for `specify bundle`, since generated `specs/` artifacts are normally gitignored). (4) *Design*: the approach is refined in discussion and PR review; the bundler snapshot shows the deeper path — plan, research, data model, contracts, and tasks made actionable through `/speckit.plan` and `/speckit.tasks` — without that level of detail being the default for every change. (5) *Development*: the bundler implementation (PR #3070) added `specify bundle` after the recorded SDD work; the contributor discloses AI assistance (tool, model, settings or mode, extent). (6) *Testing*: a convergence pass appended a missing task — SDD checking implementation against intent — while conventional Actions ran Python tests, Ruff, Markdown linting, ShellCheck, and CodeQL; a maintainer can also apply `pr-assess` to compare the PR description with the cumulative diff. (7) *Deployment*: a maintainer manually dispatches the release trigger, which sets the version (or accepts the automatic patch increment), creates a tag, and opens a release PR; the tag triggers a conventional GitHub Release, PyPI publishing is dispatched separately, and a `docs/` change on `main` triggers DocFX deployment — no agent involved. (8) *Maintenance*: feedback from the release feeds the next planning cycle.

**Path B — a bug report.** (1) *Maintenance*: a reporter files the bug report form with observed behavior, expected behavior, and reproduction steps; reports can arise before or after release. (2) Maintainers triage and choose when to request each agentic step: the separate `bug-assess`, `bug-fix`, and `bug-test` workflows separate diagnosis, remediation, and verification with human-controlled handoffs, and the fix is proposed as a draft PR for maintainer review. (3) Maintainers review the proposed fix and test evidence before merging — assessing whether the patch and evidence address the stated need, not just whether checks passed. Note that these repository workflows do not today consume Spec Kit's bundled `bug` extension (Ch 5), even though it offers a corresponding assess/fix/test process for users. A newly discovered need can feed the next planning cycle instead of being folded into the repair.

## Key Takeaways
1. Agentic practices were layered into an existing SDLC, not substituted for conventional checks and releases — tests, lint, scanning, and publishing stayed in GitHub Actions throughout.
2. Use the seven SDLC stages as a map, not a required sequence; small changes can stay in an issue and PR while substantial ones use SDD.
3. In a public project, a new issue is untrusted input: maintainers activate each agentic workflow by label and decide when work advances.
4. Keep the three work modes distinct — regular automation follows rules, agents interpret context, humans decide — and remember that running an agent on Actions does not make it deterministic.
5. There is no automatic handoff between assessment and SDD; a `go` verdict informs a human planning decision.
6. Disclosure of AI assistance (tool, model, settings or mode, extent) provides provenance, not a lower evidence or review bar.
7. Treat this mix as one project's production practice, not a prescribed recipe: a closed project with a different trust model could automate more handoffs while keeping permissions, evidence, and review appropriate to the risk.

## Connects To
- **Ch 04**: the core SDD commands are what the project used on itself for the substantial bundler feature (constitution, spec, plan, tasks, convergence).
- **Ch 05**: the repository's bug-assess/bug-fix/bug-test workflows mirror the bundled bug extension's assess → fix → test separation, with human-controlled handoffs.
- **Ch 06**: the `feature-assess` workflow dogfoods the assess extension's five stages on labeled feature requests.
- **Ch 11**: community-submission workflows validate extension, preset, bundle, and workflow-step metadata and propose catalog changes in draft PRs; catalog discovery does not audit or endorse community code.
- **Ch 13 / Ch 14 / Ch 17**: the project ships its own `assess` and `bugfix` bundles and the `lean` preset — Spec Kit extensibility artifacts, distinct from GitHub Actions workflows.
- **Ch 15**: Spec Kit workflows (resumable, with human review gates) are composed from the same commands discussed in Ch 4–6.
- **Software development life cycle (SDLC)**: the external standard stage model this chapter maps the project's practices onto.

<!-- Sources: guides/agentic-sdlc.md -->
