# Spec Kit SDD — Reusable Patterns

## Choose the Process Entry Point by Need
**When to use**: Starting any work — pick SDD (build), bug fixing (repair), or idea assessment (decide) as independent entry points, not phases (Ch 1, Ch 3).
**How**: Match need to process: `/speckit.*` for features, `/speckit.bug.*` for repairs, `/speckit.assess.*` for investment decisions; a `go` does not auto-start implementation.
**Trade-offs**: Wrong choice adds ceremony (a spec for a one-line fix) or skips evidence.

## Install and Upgrade on Deliberate Tracks
**When to use**: Obtaining the CLI or keeping an existing project current (Ch 2).
**How**: Install persistent from a pinned tag (leading `v`) or PyPI; `uvx` for one-off runs. Upgrade on two tracks — CLI (`specify self upgrade`) and project files (manifest-aware default) — both for major versions.
**Trade-offs**: Two tracks avoid clobbering local customizations; pinning costs manual cadence.

## Chain Artifacts Through the SDD Pipeline, Gate by Ambiguity
**When to use**: Building a feature from a natural-language description; steps are identical across integrations, only spelling differs (Ch 3, Ch 4, Ch 12).
**How**: Each phase writes an artifact feeding the next: constitution (once) → specify (what/why) → plan (stack) → tasks → implement. Gate by ambiguity: `clarify` (≤5 questions folded into `spec.md`), `checklist` ("unit tests for requirements"), read-only `analyze`; fix findings at the owning step.
**Trade-offs**: Gates are cheap while artifacts can change and expensive to skip once coding starts; only `specify` is required before `plan`.

## Close the Loop with the Append-Only Converge Loop
**When to use**: After `/speckit.implement` has run on the current `tasks.md` (Ch 3, Ch 4).
**How**: `converge` assesses code against spec/plan/tasks: **Converged** (`tasks.md` byte-for-byte unchanged → review or PR) or **Tasks appended** (gaps added → re-run implement, then converge); repeat until converged.
**Trade-offs**: Terminates on evidence, not optimism; append-only, never accepting code as intent.

## Run Slug-Scoped Opt-In Processes
**When to use**: Broken behavior needing diagnosis (bug fixing) or an idea needing an investment decision (assessment) — not SDD phases (Ch 5, Ch 6).
**How**: Both are opt-in extensions sharing one slug naming a directory: `.specify/bugs/<slug>/` or `.specify/assessments/<slug>/`. Bug triage: `assess` (read-only) → `fix` (only source-editing stage) → `test` (verdict `verified`/`partial`/`failed`). Assessment: `intake` → `research` → `define` → `shape` → `decide` (`go`/`needs-clarification`/`kill`); `go` needs a shaped concept plus evidence; `needs-clarification` reruns the named Revisit stage.
**Trade-offs**: One handle keeps stage artifacts traceable; automated runs refuse overwrites. Assessment never modifies source; bug `fix` is the only source-editing stage.

## Gate Agent Automation Behind Maintainer-Applied Labels
**When to use**: Public projects where a new issue is untrusted input, not permission to run an agent (Ch 7).
**How**: Split each SDLC stage into regular automation (deterministic scripts), agent automation (posts evidence), and human work (frames, reviews, decides). Trigger agentic workflows only via maintainer-applied labels; issues start at `needs-triage`.
**Trade-offs**: Keeps repeatable work deterministic and agents bounded, at the cost of triage latency.

## Adopt In Place on Brownfield Repositories
**When to use**: Existing repository with code but no specs (Ch 8).
**How**: Five steps: (1) baseline — commit/stash + branch, `specify init --here --force --integration <key>`, review the diff; (2) guardrails — constitution of principles already true; (3) one bounded first change; (4) plan against the repository (clarify → plan → tasks → analyze → implement → converge); (5) decide how specs age (Ch 9).
**Trade-offs**: No retroactive spec of existing behavior, but `--force` may replace managed files and unrealistic constitution rules create noise.

## Bound Implementation Runs to the Context Window
**When to use**: Mid-implement degradation near compaction (Ch 8).
**How**: Root cause is context-window exhaustion; escalate a four-option ladder via free-form input to `/speckit.implement`: (1) limit tasks per invocation (`only execute tasks T001-T010, then stop`; `[X]` markers resume); (2) delegate `[P]` tasks to sub-agents; (3) combine; (4) decompose into smaller specs (roadmap) only when one phase overflows.
**Trade-offs**: Options 1–3 need no tooling changes; decomposition costs the most overhead.

## Define Contracts at Implementation Boundaries with One Owner
**When to use**: A component exposes an interface across an implementation boundary — website→API, service→service (Ch 9).
**How**: Agree the contract first; repository layout does not decide this. One side owns the authoritative contract; consumers participate in changes. Evolve provider-first: compatible change + fixtures → provider support before consumer use → version-aware tests → immutable readiness references (merged ≠ deployed) → roll back consumer before provider.
**Trade-offs**: Prevents cross-deployment breakage at the cost of versioning discipline; reversing deploy order does not undo data changes.

## Resolve "Which File Wins" Through the Layered Stack
**When to use**: Debugging unexpected template/command content or auditing unfamiliar projects (Ch 10, Ch 13, Ch 14).
**How**: Each `(name, type)` resolves: project overrides (`.specify/templates/overrides/`) → presets by priority → extensions → core defaults; lower numbers win, extensions cannot outrank presets. For CI/monorepos, `SPECIFY_INIT_DIR` selects the project, `SPECIFY_FEATURE_DIRECTORY` the feature; wrong paths error, never fall back.
**Trade-offs**: Precedence differs per component type (catalogs select one layer; bundles merge by source ID) — confirm with `catalog list`.

## Treat Catalogs as a Trust Boundary
**When to use**: Adding any catalog or installing third-party components (Ch 11, Ch 13).
**How**: Every source is install-allowed or discovery-only; community catalogs stay discovery-only. Reuse vetted components by copying entries into an org-controlled catalog, not by flipping an unvetted public one. Malformed files fail closed; exact-version lookup never falls back.
**Trade-offs**: `install_allowed: true` is not evidence of code review; curation costs one catalog file per component type.

## Compose Presets with Five Strategies
**When to use**: Enforcing organizational standards or adapting terminology across projects (Ch 14).
**How**: Pick per contribution: `replace` (self-contained; highest-precedence replace wins), `prepend`/`append` (augment lower layers), `wrap` (insert lower content at a placeholder), `replace-section` (swap one section body via a `selector` anchor; exactly one heading must match).
**Trade-offs**: `replace-section` avoids copying whole documents; scripts support only `replace`/`wrap`, and no `replace` base means no output.

## Automate Workflows with Decidable Gates, Overlays, and Slots
**When to use**: Multi-step processes needing human approval (incl. CI), or customizing installed workflows (Ch 15, Ch 16).
**How**: A `gate` prompts on a TTY or pauses; bind `verdict_input` so `--input <gate>=approve` decides headlessly (per-gate; empty keeps prompt-or-pause). `capture: true` lets later expressions read `command`/`prompt` output. Overlays (YAML edits anchored on step IDs) fill `type: slot` no-ops and survive upgrades.
**Trade-offs**: Gates are auditable but easy to miswire; `continue_on_error` covers returned failures only — exceptions and gate aborts always halt.

## Package Role Setups as Bundles with Explicit Ownership
**When to use**: Shipping extensions, presets, workflows, and steps as one versioned setup for a role or team (Ch 17).
**How**: Declare `bundle.yml` (schema `"1.0"`/`"1.1"`) with `provides.*` references; `"1.1"` references walk depth-first into one plan grouped extensions → presets → steps → workflows. `.specify/bundle-records.json` separates `required_components` (expanded plan) from `contributed_components` (bundle-supplied).
**Trade-offs**: Reuses exact published releases, but shared components persist while any bundle needs them — predict remove impact from the records, not the manifest.
