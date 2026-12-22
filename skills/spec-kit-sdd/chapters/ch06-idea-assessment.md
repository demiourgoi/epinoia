# Chapter 6: Idea Assessment

## Core Idea
The bundled, opt-in **assess** extension evaluates an idea through **intake → research → define → shape → decide**, producing an evidence-backed `go`, `needs-clarification`, or `kill` decision — not an implementation. It is a standalone process: it runs in an initialized project with no source code, works for software and non-software decisions alike, and does not automatically start SDD.

## Frameworks Introduced
- **The five-stage assessment pipeline**: `/speckit.assess.intake -> /speckit.assess.research -> /speckit.assess.define -> /speckit.assess.shape -> /speckit.assess.decide`, with every artifact written under `.specify/assessments/<slug>/`.
  - When to use: to decide whether an idea deserves investment before committing to a solution — before writing a spec, not instead of one. Bug repair (Ch 5) and feature delivery (Ch 4) are independent entry points.
  - How: install with `specify extension add assess`; capture the idea with `intake`; gather supporting and opposing evidence with `research`; define users, problem, goals, non-goals, metrics, and cost of inaction with `define`; compare concept-level options with `shape`; record the scorecard and verdict with `decide`. None of the commands modify source code.
- **Stage prerequisites and scope rules**: the five-stage sequence is the normal path, but not every stage is mandatory.
  - When to use: when deciding which stages a given idea actually needs.
  - How: `define` can work directly from user input — intake and research are optional for producing a problem definition; `shape` requires `problem.md` and stays at concept level (architecture, data models, APIs, tasks, and implementation belong to delivery, not assessment); `decide` requires `problem.md` and reads every available assessment artifact. A `go` verdict additionally requires a shaped concept and adequate evidence — skipping research does not waive the evidence requirement. Why it works: the rules keep assessment cheap for clear ideas while making evidence non-negotiable for a `go`.
- **The needs-clarification revisit loop**: a verdict that names its own blockers and the stage that can resolve them.
  - When to use: when `decide` returns `needs-clarification`.
  - How: read the blocking questions and the **Revisit stage** entry in `decision.md`, supply the missing facts, and rerun the named stage with the same slug (e.g. `/speckit-assess-research slug=offline-mode`); once the updated artifacts answer the blockers, rerun `/speckit-assess-decide slug=offline-mode` to reassess the verdict. Interactive runs ask before overwriting an existing artifact; automated runs refuse to overwrite it.
- **Optional handoff to SDD**: a `go` decision includes a handoff summary you can choose to pass to `/speckit.specify`.
  - When to use: only when you choose to build a software idea that received a `go`.
  - How: establish your project constitution if needed, then pass the decision's handoff summary to the specification command. No lifecycle hooks install assessment as a prerequisite of SDD, and non-software ideas need not enter SDD at all.

## Key Concepts
- **Slug**: the shared handle for all five stages, naming one idea's directory under `.specify/assessments/`; user-provided slugs are normalized to lowercase kebab-case and retained without appended timestamps or numbers.
- **Scorecard**: the decision artifact rating criteria as `strong`, `adequate`, `weak`, or `unknown`, with justifications drawn from the artifacts.
- **Verdict**: the decision outcome — `go`, `needs-clarification`, or `kill`.
- **ASSUMPTION**: the marker kept on unsourced claims; research must not invent citations or present uncertain evidence as fact.
- **Handoff summary**: the portion of a `go` decision formatted so it can be passed to `/speckit.specify` if you choose to build the idea.
- **Evidence against**: research must include evidence opposing the idea, not only a case for it; uncited assumptions are not established facts.
- **Overwrite rules**: interactive runs ask for confirmation before overwriting existing artifacts; automated runs refuse to overwrite them.

## Mental Models
- Use assessment when the question is "should we invest in this?" — use SDD (Ch 4) when the question is "how do we build this?" and bug fixing (Ch 5) when something is already broken.
- Think of `kill` as a successful outcome: a documented decision to stop is a useful result, and the recorded rationale is kept.
- Think of the research stage as a challenge, not a cheerleader: it should try to falsify the idea, with sources and confidence levels attached.
- Use the slug as the idea's single thread: every stage reads and writes the same directory, so the decision is traceable back to its evidence.

## Anti-patterns
- **Inventing citations or presenting uncertain evidence as fact**: unsourced claims remain marked `ASSUMPTION`; fabricated support corrupts the scorecard.
- **Claiming `go` without adequate evidence**: weak or unknown evidence, or a missing concept, cannot justify `go` — skipping research does not waive the evidence requirement.
- **Doing delivery work inside assessment**: detailed architecture, implementation tasks, and source changes are deliberately outside the shape stage; they belong to SDD.
- **Letting assessment auto-start SDD**: assessment is standalone; no lifecycle hooks install it as a prerequisite of the specification process, and the handoff is always your choice.
- **One-sided research**: gathering only supporting evidence produces a case, not a decision; the stage must challenge the idea.
- **Treating `kill` as a failure**: stopping with a recorded rationale is a successful outcome of the process.

## Code Examples
```bash
specify extension add assess
```
```text
/speckit-assess-intake "Let users work offline and sync when they reconnect." slug=offline-mode
/speckit-assess-research slug=offline-mode
/speckit-assess-define slug=offline-mode
/speckit-assess-shape slug=offline-mode
/speckit-assess-decide slug=offline-mode
```
- **What it demonstrates**: installation plus the five stages sharing one slug; artifacts land in `.specify/assessments/offline-mode/` as `intake.md`, `research.md`, `problem.md`, `concept.md`, and `decision.md`. The reference page writes the same commands in `/speckit.assess.*` form; Copilot's default skills mode uses `/speckit-assess-*`, and other integrations may use a different prefix. These are agent skills invoked separately in your agent's chat — the terminal command only installs the extension.

```text
/speckit-specify Use the handoff summary in .specify/assessments/offline-mode/decision.md to specify the approved offline-mode concept.
```
- **What it demonstrates**: the optional, human-chosen handoff from a `go` decision into the SDD pipeline — assessment never invokes this itself.

## Reference Tables

| Command | Purpose | Output |
| --- | --- | --- |
| `/speckit.assess.intake` | Capture an idea from text, a URL, a ticket, or a codebase pointer | `intake.md` |
| `/speckit.assess.research` | Gather evidence for and against the idea, with sources and confidence | `research.md` |
| `/speckit.assess.define` | Define users, the problem, goals, non-goals, metrics, and cost of inaction | `problem.md` |
| `/speckit.assess.shape` | Compare concept-level options, appetite, and trade-offs | `concept.md` |
| `/speckit.assess.decide` | Record a scorecard, verdict, rationale, and optional SDD handoff | `decision.md` |

| Verdict | Requirement or meaning | What to do |
| --- | --- | --- |
| `go` | Problem validity and evidence strength are at least `adequate`, and a concept option is recommended | Decide whether to act; optionally hand a software idea to SDD |
| `needs-clarification` | Named unknowns block the decision; weak or unknown evidence, or a missing concept, cannot justify `go` | Answer the blocking questions and rerun the stage named in `decision.md`, then rerun `decide` |
| `kill` | The idea is not worth pursuing now; the decisive reason is recorded explicitly | Keep the recorded rationale; stopping is a successful outcome |

| Stage | Requires | Stays out of scope |
| --- | --- | --- |
| `define` | Nothing mandatory — can work directly from user input | — |
| `shape` | `problem.md` | Architecture, data models, APIs, tasks, implementation |
| `decide` | `problem.md`; reads every available assessment artifact | — |
| `decide` → `go` | Additionally: a shaped concept and adequate evidence | Skipping research does not waive the evidence requirement |

## Worked Example
The offline-mode idea, walked end to end:

1. **Set up**: install Spec Kit and initialize a project — an empty project is enough, or use an existing repository when the idea relates to its code. Run `specify extension add assess` at the project root and launch your coding agent there.
2. **Intake**: `/speckit-assess-intake "Let users work offline and sync when they reconnect." slug=offline-mode`. A URL, ticket, or codebase pointer also works. The agent captures the input in `.specify/assessments/offline-mode/intake.md`.
3. **Research**: `/speckit-assess-research slug=offline-mode` gathers supporting and opposing evidence in `research.md`. Review sources and confidence levels — uncited assumptions stay marked as `ASSUMPTION`, and the stage should challenge the idea, not just build a case for it.
4. **Define**: `/speckit-assess-define slug=offline-mode` writes `problem.md`: affected users, problem, goals, non-goals, success metrics, and the cost of doing nothing.
5. **Shape**: `/speckit-assess-shape slug=offline-mode` compares concept-level options, constraints, appetite, and trade-offs in `concept.md` — deliberately no architecture, tasks, or source changes.
6. **Decide**: `/speckit-assess-decide slug=offline-mode` records the scorecard (criteria rated `strong`/`adequate`/`weak`/`unknown`), rationale, and verdict in `decision.md`.
7. **Revisit loop (if `needs-clarification`)**: read the blocking questions and **Revisit stage** entry in `decision.md`; suppose it calls for stronger research evidence — supply it and rerun `/speckit-assess-research slug=offline-mode` (interactive runs ask before overwriting; automated runs refuse). Once the blockers are answered, rerun `/speckit-assess-decide slug=offline-mode`.
8. **Optional handoff (if `go`)**: assessment does not automatically invoke SDD. If you choose to build the idea, establish the constitution if needed and run `/speckit-specify Use the handoff summary in .specify/assessments/offline-mode/decision.md to specify the approved offline-mode concept.`, then continue with the SDD quickstart (Ch 3/4). All five artifacts remain under `.specify/assessments/offline-mode/`, and no assessment command modified source code.

## Key Takeaways
1. Assessment is an independent entry point: it decides whether an idea deserves investment, and it neither requires nor triggers SDD or bug fixing.
2. Install the opt-in extension with `specify extension add assess`; the five stages are agent skills invoked separately, sharing one slug.
3. Not every stage is mandatory — `define` can work from raw user input — but a `go` verdict always requires a shaped concept and at least `adequate` evidence.
4. Research must include evidence against the idea; unsourced claims stay marked `ASSUMPTION` and citations are never invented.
5. A `needs-clarification` verdict names its blocking questions and the stage to revisit; rerun that stage with the same slug, then rerun `decide`.
6. `kill` is a successful outcome — a documented decision to stop, with the rationale kept.
7. The SDD handoff is optional and human-chosen; non-software ideas need not enter SDD at all, and assessment commands write only within `.specify/assessments/<slug>/`.

## Connects To
- **Ch 04**: a `go` verdict can optionally hand its summary to `/speckit.specify`; assessment is otherwise independent of the SDD pipeline.
- **Ch 05**: bug fixing addresses broken existing behavior — a different entry point from evaluating a new idea.
- **Ch 07**: the Spec Kit repository's `feature-assess` workflow dogfoods this extension on labeled feature requests, posting `go`/`needs-clarification`/`kill` verdicts to issues.
- **Ch 13**: the assess extension is bundled and opt-in, with slug/path checks, untrusted-content handling, and a URL trust policy as guardrails.
- **Ch 17**: the `assess` bundle combines this extension with a resumable workflow and a human review gate.
- **Ch 02**: installation and project initialization are prerequisites (an empty project suffices).

<!-- Sources: guides/assessment.md; reference/agentic-assessment.md -->
