# Spec Kit SDD Glossary

**Active feature state** — Feature directory in `.specify/feature.json`; commands resolve from this pointer, not Git branch (Ch 3, Ch 10).

**Append-only converge** — `/speckit.converge` only adds work to `tasks.md`; never rewrites artifacts (Ch 4, Ch 9).

**Assess extension** — Opt-in idea evaluation: intake → research → define → shape → decide, producing `go`/`needs-clarification`/`kill` (Ch 6).

**Authoritative owner** — The one side owning the authoritative contract for an interface (Ch 9).

**Bug extension** — Opt-in repair process: assess → fix → test, each bug in `.specify/bugs/<slug>/` (Ch 5).

**Bundle** — Versioned composition of extensions, presets, workflows, steps declared in `bundle.yml`; no runtime behavior (Ch 17).

**Bundle manifest** — `bundle.yml` (schema `"1.0"`/`"1.1"`) declaring metadata, version constraint, component pins (Ch 17).

**Catalog** — Per-component-type discovery index with its own schema and resolution stack (Ch 11).

**Checklist (custom)** — Reviewer-owned requirements-quality artifact; `[x]` means requirement quality satisfied, not implementation complete (Ch 3, Ch 4).

**Constitution** — Project guiding principles in `.specify/memory/constitution.md` (Ch 3, Ch 4).

**`continue_on_error`** — Boolean step field recording `FAILED` and continuing; never overrides gate abort (Ch 15).

**Contract** — Observable obligations letting each interface side be implemented independently (Ch 9).

**Contract-driven development** — Agree on contract first, implement each side against it, verify both (Ch 9).

**Converge** — Final SDD step checking codebase against spec/plan/tasks; appends gaps until Converged (Ch 3, Ch 4).

**Default integration** — The one active agent integration receiving extension/preset registrations (Ch 12).

**Direct-source installation** — `--from` URL or `--dev` path install, not blocked by discovery-only policy (Ch 11).

**Directory-scoped project** — Project is whichever directory contains `.specify/` (Ch 8, Ch 10).

**Discovery-only catalog** — Searchable but not installable by ID; built-in `community` catalog (Ch 11, Ch 15).

**Executable specifications** — Specs directly generate working implementations (Ch 3).

**Extension** — Modular package adding commands, hooks, events, templates, scripts; installs into `.specify/extensions/<id>/` (Ch 13).

**Extension manifest** — `extension.yml` (schema `"1.0"`) with metadata, `requires`, `provides`, `hooks`, `events` (Ch 13).

**Fan-in** — Workflow step aggregating results via `wait_for:` (Ch 15, Ch 16).

**Fan-out** — Workflow step dispatching its template per item in `items:` (Ch 15, Ch 16).

**Flow-back / flow-forward / living spec / constitution-only** — Four post-delivery persistence models (Ch 9).

**Gate** — Workflow step prompting for human approval or pausing; `verdict_input` can auto-decide (Ch 15).

**Hook** — Declarative extension prompt before/after Spec Kit commands (Ch 13).

**Install-allowed** — Catalog policy permitting installation by component ID (Ch 11).

**Integration** — Connection to 40+ AI coding agents via `specify integration` commands (Ch 12).

**Integration manifest** — `integration.yml` (schema `"1.0"`) for external adapters (Ch 12).

**`on_reject`** — Gate rejection policy: `abort` (default), `skip`, `retry` (Ch 15).

**Overlay** — YAML edit operations applied to installed workflow steps at load time (Ch 15).

**Plan.md** — Technical design artifact from `/speckit.plan` (Ch 3, Ch 4).

**Preset** — Stackable, priority-ordered customization of templates, commands, scripts (Ch 14).

**Preset manifest** — `preset.yml` (schema `"1.0"`) with metadata, `requires`, `provides.templates` (Ch 14).

**Provider-first rollout** — Five-step contract evolution: publish, deploy provider first, test, track, rollback (Ch 9).

**replace / prepend / append / wrap / replace-section** — Five preset composition strategies (Ch 14).

**`requires.speckit_version`** — Advisory version constraint; not enforced by installer (Ch 13, Ch 16).

**Reviewable baseline** — Commit/stash plus branch before `specify init --here --force` (Ch 8).

**Roadmap** — Shallow Markdown naming and ordering an epic's sub-features (Ch 8).

**SDD** — Specify → Plan → Tasks → Implement → Converge, preceded by constitution (Ch 1, Ch 3).

**Slug** — Lowercase kebab-case handle for a bug or idea directory (Ch 5, Ch 6).

**Spec Kit** — Extensible harness of composable primitives, begun August 2025 (Ch 1).

**Spec.md** — What-and-why artifact from `/speckit.specify` (Ch 3, Ch 4).

**Spec of specs** — Roadmap decomposition into independently-specified sub-features (Ch 8).

**Specify CLI** — The `specify` tool installed via uv/pipx/pip (Ch 2).

**Step package** — Directory with `step.yml` + `__init__.py` providing a custom step type (Ch 16).

**StepBase** — Python contract: `validate(config)` and thread-safe `execute(config, context)` (Ch 16).

**Strategy** — How a preset contribution combines with lower layers (Ch 14).

**Tasks.md** — Ordered work breakdown from `/speckit.tasks` (Ch 3, Ch 4).

**Trust boundary** — Separation between install-allowed and discovery-only catalogs (Ch 11, Ch 13).

**Two-track upgrade** — CLI upgrades and project file upgrades are separate tracks (Ch 2).

**Verdict** — `go`/`needs-clarification`/`kill` (assessment) or `verified`/`partial`/`failed` (bug test) (Ch 5, Ch 6).

**`verdict_input`** — Workflow input bound to a gate; matching value auto-decides (Ch 15).

**Workflow** — YAML-defined automation chaining commands, prompts, shell tasks, gates into resumable runs (Ch 15).

**Workflow function** — Python callable exposed as a pipe filter (Ch 15).

**Workflow step** — Reusable unit of behavior selected by `type:`; fourteen built-in types (Ch 16).
