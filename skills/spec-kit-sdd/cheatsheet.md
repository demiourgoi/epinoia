# Spec Kit SDD — Decision Cheatsheet

Reasoning aid: pick a process, order gates, choose a mechanism, spot smells. Refs: (chNN).

## 1. Which process? (ch03, ch05, ch06)

| Situation | Process | Verdict |
| --- | --- | --- |
| Defect in existing behavior | Bug: `extension add bug` → `/speckit-bug-assess` → `-fix` → `-test`, same `slug=` | `verified`/`partial`/`failed` |
| Unproven idea | Assess: `extension add assess` → intake → research → define → shape → decide | `go`/`needs-clarification`/`kill` |

- Bug: only `-fix` edits source; `-test` re-runs the **original reproduction** (not just the suite); unexercised repro → `partial` (ch05).
- Assess: `go` needs shaped concept **and** adequate evidence (skipping research never waives it); `kill` with rationale is success; no auto-handoff to SDD (ch06).

## 2. SDD pipeline: ordered options, not mandatory (ch03, ch04)

`constitution` (once/project) → `specify` → `clarify`* → `plan` → `checklist`* → `tasks` → `analyze`* → `implement` → `converge` (* = optional gate)

- Only `specify` required before `plan`; add gates ∝ ambiguity. Spec ambiguity → `clarify` **before** `plan`.
- `analyze` before `implement`; fix findings at the owning earlier step, never patch `tasks.md` to hide a gap.
- `converge` only **after** `implement`; append-only; repeat implement → converge until converged.
- Custom checklists are reviewer-owned; implementation never self-marks `[x]`.

## 3. Mid-implement degradation = context exhaustion: ladder (ch08)

1. Limit tasks per run (`only execute tasks T001-T010, then stop`); `[X]` markers resume.
2. Delegate parallel `[P]` tasks to sub-agents. 3. Combine 1+2.
4. Decompose into sub-specs (roadmap) — **only** if one phase still overflows; roadmap IDs immutable.

## 4. Customization chooser (ch09)

| Goal | Use |
| --- | --- |
| Connect agent / adapt delivery | Integration |
| New command, capability, external tool | Extension |
| Change spec/plan/task format or terms | Preset |
| One-off tweak, single project | `.specify/templates/overrides/` |
| Automate multi-step process | Workflow |
| Custom executable step type | Step package |
| Role-based setup in one op | Bundle (`bundle info` first) |

Template resolution, first match: **overrides > presets (priority, ID) > extensions > core** (ch09, ch14). Commands materialize at install, not per invocation.

## 5. Catalog trust defaults (ch11)

| Type | `catalog add` default |
| --- | --- |
| Integrations, workflows, steps, bundles | **Install-allowed** |
| Extensions, presets | Discovery-only; needs `--install-allowed` |

Listing, stars, `verified: true` = metadata check only, **never** a code audit (ch11/13/17). `--from`/`--dev` bypass catalogs.

## 6. Persistence after delivery — pick one (ch09)

| Model | Rule | Risk |
| --- | --- | --- |
| Flow-back | Edit any artifact, reconcile | Silent drift |
| Flow-forward | New reqs → new feature dir | Fragmented context |
| Living spec | `spec.md` first; plan/tasks regenerated | Lost rationale |
| Constitution-only | Retire feature artifacts | Lost requirements |

## 7. Workflows & steps (ch15, ch16)

- Bundled: `speckit` (gates `review-spec`, `review-plan`), `bugfix` (`review-assessment`), `assess`; verdict inputs optional, default `""`.
- Custom `execute()`: return `PAUSED` to stop — `PENDING`/`RUNNING` count as **completed**; `validate()` not auto-called.
- Gate inside fan-out unsupported; place before fan-out or after fan-in.

## 8. Smells & dangerous defaults

- `preset update` = destructive remove-then-add, no rollback; failure leaves preset removed (ch14).
- `--force` without committed baseline hides changes from review (ch08). `SPECIFY_INIT_DIR` bad path **errors**, no fallback (ch08/10).
- `SPECKIT_*_CATALOG_URL` replaces whole catalog stack **and allows installation** — trusted only; bundles have no env override (ch10).
- Shell `run` + unconstrained `inputs.*` → injection; use `enum` allowlists; quoting ≠ boundary. Untrusted gate `message` → ANSI injection; use `show_file` (ch15).
- No exactly-once across resume — make writes idempotent (ch15).
- Installs/updates **not transactional** (ch16/17). Bundle-local `steps/` payloads don't resolve offline — steps resolve via catalogs only (ch16/17).
- CI: add `--non-interactive` (default integration `copilot`); exit `2` = usage, `1` = JSON error on stderr (ch03/10).
