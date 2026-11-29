# Research: existing epinoia skills and repo conventions

Sources: repo files under `skills/`, `.agents/skills/`, `.vibe/`, `Makefile`,
`AGENTS.md`.

## skills/pdd (the process being automated)

- Parameters: `rough_idea` (required), `project_name` (optional),
  `project_dir` (optional, default `.agents/planning/{project_name}`).
- 8 steps: project structure → initial planning → requirements clarification
  (one question at a time) → research → iteration checkpoint → detailed
  design → implementation plan → summary.
- Key detail for automation: the interactive steps (2, 3, 5) and every
  "MUST ask the user" constraint is exactly what the autonomous version has
  to replace with agent judgment ("research to figure out the answer, use
  your best judgement").
- Design doc must include: Overview, Detailed Requirements, Architecture
  Overview, Components and Interfaces, Data Models, Error Handling, Testing
  Strategy, Appendices (technology choices, research findings, alternatives);
  mermaid diagrams for architecture/data flow/components.
- Implementation plan: checklist at the top, `Step N:` entries, each with
  objective, guidance, test requirements, integration, **Demo**.
- `{project_dir}/summary.md` is created in step 8 by the standard skill; the
  autonomous variant creates it in step 2 instead (per the rough idea) and
  appends later phases to it — the rough idea already specifies this.

## skills/ponytail-review (review engine)

- Output contract: `What this change does:` → findings grouped
  **Must fix / Should fix / Nice to have**, numbered across groups →
  ends with `Verdict: Ship.` or `Verdict: fix 1 and 3 first.` (and optional
  `Lean:`, `Not checked:` lines). Nothing found: `Looks good. Ship.`
- **The verdict line is machine-parseable** and is the natural
  approval/"ship it" signal for the autonomous loop's early-stop condition.
  A robust check: verdict starts with `Verdict: Ship` (case-insensitive
  match on `ship` with no numbered fixes).
- The skill reviews "a change" — for PDD artifact reviews (design vs rough
  idea) the Reviewer prompt must scope it (review the design document, its
  compliance with the rough idea and idea honing), since the skill's default
  subject is a code diff.

## skills/codebase-summary

- Parameters: `output_dir` (default `.agents/summary`), `consolidate`
  (default true, target `AGENTS.md`), `codebase_path`. Produces
  `.agents/summary/index.md` + detail files and refreshes `AGENTS.md`.
- The Architect's first task ("make sure a codebase summary is available,
  create if missing, read the right ones for monorepos") maps directly onto
  invoking this skill with `codebase_path` per component.

## .agents/skills/agent-sop-author (authoring conventions for this skill)

- Skills are directories with `SKILL.md`: frontmatter (`name` matching the
  directory, `description`, `license`, optional `metadata.version`), then
  Overview / Parameters / Steps / Examples / Troubleshooting.
- Steps are numbered with RFC 2119 (MUST/SHOULD/MAY) constraints; negative
  constraints ("MUST NOT ... because ...") must state why.
- Deterministic logic goes into `scripts/`, not prose. SKILL.md under 500
  lines; push detail to `references/`.
- Validate with `.agents/skills/agent-sop-author/validate-skill.py
  skills/<name>` after every change (exit non-zero on errors).
- `bin/agent-sop-to-skill.sh` converts legacy `*.sop.md` sources.

## .vibe/ config patterns (precedent for the generated agent files)

- `.vibe/config.toml`: minimal — `[[models]]` preset with `alias =
  "reviewer"` referenced by the agent's `active_model`.
- `.vibe/agents/ponytail-reviewer.toml`: the full pattern for a locked-down
  agent: `enabled_tools` allowlist, `[tools.bash]` with `permission`,
  `allowlist` (command prefixes: `git status`, `git diff`, `rg`, ...) and
  `denylist` (`git push`, `git commit`, `git -C`, `sed`, `awk`, ...),
  `[tools.write_file]` with path-glob `allowlist` and
  `outside_workdir = "deny"`, plus inline `instructions` including the
  no-grep-tool / `rg` / `read_file` offset-limit workaround.
- The rough idea says custom agent instructions must stay harness-specific
  (not abstracted into a skill) — this file is the template to generalize.

## Repo integration requirements (from AGENTS.md + Makefile + tests)

- `Makefile` `SKILLS` list: every distributable skill under `skills/` must be
  listed; a new `skills/autonomous-pdd` needs an entry, otherwise install
  fails with an explicit error.
- `make install` copies `skills/*` → `TARGET_DIR/.agents/skills/` and
  `.vibe/` → `TARGET_DIR/.vibe/`. The new skill's own setup script
  (`-g` for global, `-harness vibe`, builds the Docker image) is separate
  from and additional to `make install`.
- Tests: `tests/test-*.sh` suites, hermetic (no network) by default, run via
  `make test` / `tests/run.sh`; e2e suites are `test-e2e*` and spend tokens.
  Any new logic in `scripts/` should get a hermetic suite.
- Compliance: every new file needs REUSE annotations; third-party content
  needs a `LICENSE` sidecar, `THIRD-PARTY-NOTICES.md` entry, `REUSE.toml`
  annotation; finish with `uvx reuse lint` (see the
  `update-third-party-notices` skill).
- Repo gotchas that apply to the artifacts this skill generates:
  - `run-review.sh`'s stdout/stderr contract (report only on stdout) — the
    autonomous skill's scripts should keep a similar clean contract.
  - Revision files never overwrite; oldest review is `v1` and the latest
    always has the unversioned name (the rough idea restates this).
  - Reviewer is read-only by construction; never `--auto`.

## Parameters the rough idea adds to the PDD skill (recap for design)

`project_git_repo`, `rough_idea_path`, `project_git_branch` (used as PDD
`project_name`), `read_only_mount_paths`, `harness` (default "vibe"),
`max_design_review_rounds` (5), `max_impl_step_review_rounds` (5),
`max_final_review_rounds` (3) — plus, from idea honing: `worktree_root`
(default `../<repo>-worktrees/<branch>`), untracked include/exclude,
`tools_mount_paths`, and git identity fallback parameters.
