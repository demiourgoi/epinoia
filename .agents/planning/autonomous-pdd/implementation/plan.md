# Implementation Plan: autonomous-pdd agent skill

Design reference: `../design/detailed-design.md` (latest revision; R1–R9 are
its requirement sections). The design governs on any conflict with this
plan; deviations found during implementation are recorded per step in the
"Implementation notes" subsections.

## Checklist

- [x] Step 1: Skill scaffold and `verdict.py`
- [x] Step 2: `create_project.py`
- [x] Step 3: `scaffold_pdd.py`
- [x] Step 4: Vibe harness templates and `gen_container_config.py`
- [x] Step 5: `launch_container.py`
- [x] Step 6: Docker image — `assets/Dockerfile`, `build_image.py`, `run_manager.py`
- [x] Step 7: `setup.py`, `SKILL.md`, `README.md`, and repo wiring
- [x] Step 8: End-to-end suite and full validation

## Working agreements

Proceed step by step:

- After each step, ask me for confirmation before completing it
- When completing a step, add an "Implementation notes" subsection to its section in the plan, summarizing what we did, focusing on deviations from the plan, why we made them, and implications for subsequent steps

Additional working agreements:

- All skill scripts: Python 3, standard library only (the `agent-sop-author`
  rule; see "Language correction" below). Bash only for trivial wrappers of
  at most 4 lines, guarded with `command -v`. stdout carries the result,
  errors and hints go to stderr, non-zero exit on failure (the repo's
  stdout/stderr discipline from `run-review.sh`).
- Run `make test` after each step and keep it green; run
  `.agents/skills/agent-sop-author/validate-skill.py skills/autonomous-pdd`
  after any change to the skill tree once `SKILL.md` exists (Step 7 onward)
  and fix all errors.
- The Python quality gates are part of the testing targets: `make test` and
  `make test-e2e` run `uvx ruff check`, `uvx ruff format --check`, and
  `uvx mypy` over `skills/autonomous-pdd/scripts` before the suites; `make
  format` applies ruff's formatter. Keep them green.
- Compliance is per step, not a final dump: add every new file to the
  original-content `[[annotations]]` block in `REUSE.toml` in the step that
  creates it (the repo keeps annotations out of file headers); finish with
  `uvx reuse lint`.
- One commit per step with the design's grammar: `PDD implementation step
  {m}`; after each step a ponytail review of the change, at most three
  rounds per review target, files named `step-{m}-review-v{n}.md` (+ 
  `-rebuttal`) next to this plan; commit reviews as
  `PDD code review step {m} round {n}`. That grammar is the skill's runtime
  contract: R9's messages are what the in-container Manager commits, and its
  resume clause maps them 1:1 to phases. Host-side development commits that
  cannot be rewritten (already pushed, or named by supervisor direction) are
  not a violation of it.
- Cross-cutting changes that do not belong to one step use
  `PDD implementation correction {detail}` (the language port would have
  been `PDD implementation correction script language`); step work returns
  to one commit per step from Step 4 onward.
- Tests live under `tests/skills/autonomous-pdd/` (the repo's convention —
  `tests/run.sh` discovers any `test-*.sh` recursively; the design's literal
  `tests/test-autonomous-pdd.sh` name is a placement choice, recorded here
  as the agreed deviation).

## Language correction (supervisor directive)

The supervisor directed that the skill's deterministic scripts follow the
`agent-sop-author` rule: **Python 3 with the standard library only for every
script whose bash equivalent would exceed 4 lines**, with bash allowed only
for trivial ≤4-line wrappers guarded by `command -v`. This supersedes the
design's "Script contracts" line ("All scripts: bash ...") and the `.sh`
names in the design layout and R1/R4/R5/R6; the design is not revised in
place, per the agreed option (b). The name mapping is:

`verdict.sh` → `verdict.py`, `git-identity.sh` → `git_identity.py`,
`create-project.sh` → `create_project.py`, `scaffold-pdd.sh` →
`scaffold_pdd.py`, `gen-container-config.sh` → `gen_container_config.py`,
`launch-container.sh` → `launch_container.py`, `run-manager.sh` →
`run_manager.py`, `setup.sh` → `setup.py`, `build-image.sh` →
`build_image.py`.

The test suites stay bash: they are repository test infrastructure, not
shipped skill scripts. The image gains `python3` (Step 6). The skill ships a
`.gitignore` for Python bytecode (`__pycache__/`, `*.pyc`, `*.pyo`), and any
script that imports a local helper disables bytecode writes before the
import, so the installed skill tree stays clean.

## Step 1: Skill scaffold and `verdict.py`

**Objective:** Create `skills/autonomous-pdd/` with the design's directory
layout (R1, "Skill directory layout") and the deterministic verdict parser
(R8, verdict grammar) — the approval signal for every review loop — plus
the hermetic test suite bootstrap.

**Guidance:** Empty skeleton: `scripts/`, `assets/`, `harness/vibe/agents/`,
`references/`. Implement `scripts/verdict.py` exactly per the verdict
grammar: approval = a line matching `Verdict: Ship` **or** the
no-findings ending `Looks good. Ship.` (both case-insensitive, markdown
`**` bold tolerated); fix = a `Verdict: fix …` line, with the fallback that
any numbered finding under a `Must fix` heading counts as a fix even
without a parseable verdict line; anything else exits 1 (missing file also
exits 1). On success print exactly `ship` or `fix` on stdout and exit 0.
Python 3 standard library only (no third-party dependencies).

**Tests:** New suite `tests/skills/autonomous-pdd/test-autonomous-pdd.sh`
(discovered by `make test`): fixture review files asserting —
`Verdict: Ship.`, `**Verdict: Ship.**`, `Looks good. Ship.`,
`Verdict: fix 1 and 3 first.`, a `Must fix` section with numbered findings
and no verdict line (→ `fix`), and a no-signal file plus a missing file
(→ exit 1). Add a `lib.sh` there if fixture helpers start duplicating.

**Integration:** Standalone; establishes the suite file and fixture
helpers that later steps extend.

**Demo:** `make test` green; run `verdict.py` by hand on a ship review and
a fix review, showing the printed verdict and exit codes.

**Implementation notes:**

- Created the skill skeleton (`scripts/`, `assets/`, `harness/vibe/agents/`,
  `references/`) and `scripts/verdict.py`, plus the hermetic suite
  `tests/skills/autonomous-pdd/test-autonomous-pdd.sh` and its `lib.sh`
  (26 checks). `verdict.py` uses only the Python standard library, prints
  exactly `ship` or `fix`, exits 1 on a missing/unreadable/no-signal file,
  and 2 on a usage error.
- Deviation (sequencing): the Makefile `SKILLS` entry, the mirrored
  `SKILLS_LIST` in `tests/test-install.sh`, and a minimal `SKILL.md`
  placeholder were pulled forward from Step 7. Creating the skill directory
  fails `test-install.sh`'s registry-completeness guard, and its "every
  listed skill installs" check requires `SKILL.md`. Step 7 replaces the
  placeholder with the real SOP; its Makefile wiring is already in place.
- Grammar interpretation: the reviewer's actual group label is the bold
  bullet `- **Must fix:** ...` (`skills/ponytail-review/SKILL.md` §4), so the
  fallback accepts that as well as a `## Must fix` heading. Precedence is
  explicit fix > explicit ship > numbered Must fix finding > `Looks good.
  Ship.`; the fallback decides only when no verdict line exists, per R8.
  `Looks good. Ship.` is matched as a standing line, not as the file's last
  line, because the reviewer appends a "what I checked" line after it.
  Bold stripping, case folding, and CR stripping keep the parser robust to
  the reviewer's markdown.
- Compliance: besides the new files, annotated the `autonomous-pdd` planning
  docs (same treatment as the existing planning folder) and the pre-existing
  unannotated `aletheia/.agents/planning/add_agent_instructions/` files in
  `REUSE.toml`; `uvx reuse lint` passes. The planning glob also covers the
  per-step review files this workflow adds.
- Implications: later steps extend this suite and its `lib.sh`; the image
  must copy `verdict.py` and keep it executable (Step 6); Step 7 must replace
  the `SKILL.md` placeholder and add `README.md` and the `LICENSE` sidecar.
- Review round 1 (`step-1-review-v1.md`): fixed both Should-fix findings —
  added fixtures that pin the precedence order, and restricted the verdict
  and no-findings patterns to column zero (no bullet, quote, or indent),
  which is stricter than the suggested edit so the cited indented-example
  case is actually closed. Adopted the Nice-to-have: Step 4's guidance now
  pins exit 2 as a caller bug. See `step-1-review-v1-rebuttal.md`.
- Review round 2 (`step-1-review-v2.md`): Ship. Its only Nice-to-have — use
  the agreed commit grammar from Step 2 onward — is adopted; no code change
  was needed.
- Language correction (supervisor directive): ported from bash to Python 3
  (standard library only); behavior and the suite are unchanged. See the
  "Language correction" section above.

## Step 2: `create_project.py`

**Objective:** SOP step 1 as a script (R3 step 1 + script contract): the
local checkout, its safety checks, the untracked copy, and git identity
resolution.

**Guidance:** `git clone --no-local <repo> <checkout_root>` (real file
copy; add `--recurse-submodules` when the source has submodules), then
`git checkout` the branch or `git checkout -b` for a new one. Before
cloning, fail fast (exit 2, stash/commit hint) if the source working copy
has modified tracked files. Copy untracked-but-not-gitignored files
(`git ls-files --others --exclude-standard`), honoring
`untracked_include`/`untracked_exclude`. If `{checkout_root}` exists,
require: git repo, on `{project_git_branch}`, clean — else exit 2 with the
three-way hint from R3 (wrong branch/not a repo → fix parameter or remove;
dirty with `{checkout_root}.run/` present → interrupted run, resume via
the launcher only; dirty otherwise → commit or stash). Identity
resolution: `git config user.name`/`user.email` read **in the clone**;
empty → require the `git_user_name`/`git_user_email` parameters; neither
source yields identity → exit 3. Implement the identity check as a small
helper module imported by both `create_project.py` and, later,
`launch_container.py` (it needs the same env values for `docker run`);
keep it in one place to avoid drift.

**Tests:** Fixture git repos under a temp dir: clean clone; new branch;
dirty source (exit 2 + hint); untracked copy with include/exclude;
existing directory on the wrong branch (exit 2 + hint); dirty existing
directory with a `.run/` sibling (hint names the launcher-only resume);
identity cases — host gitconfig, parameters-only, neither (exit 3).

**Integration:** Consumes the R2 parameters; produces the checkout that
every later step operates on.

**Demo:** Against a fixture repo: show the created checkout on the right
branch with untracked files copied, then the two fail-fast behaviors.

**Implementation notes:**

- Implemented `scripts/create_project.py` plus the shared
  `scripts/git_identity.py` module (imported here now and by
  `launch_container.py` in Step 5). Interface: `--project-git-repo`,
  `--project-git-branch` (required), `--checkout-root`,
  `--untracked-include`, `--untracked-exclude`, `--git-user-name`,
  `--git-user-email`. stdout is the absolute checkout path; hints and errors
  go to stderr. Exit codes: 0 success, 2 parameter/safety/git failure, 3 no
  identity or missing git.
- Interpretations and deviations:
  - The untracked copy runs for a new clone **and** for an existing clean
    checkout. R3 step 1 makes the copy part of the step; doing it on the
    existing path also makes an exit-3 run recoverable: the identity check
    runs before the copy, so the clone stays clean and a parameterized
    rerun completes the copy.
  - A remote-URL `project_git_repo` has no working copy, so it skips the
    source-dirty check and the untracked copy, and requires an explicit
    `--checkout-root` (there is no local sibling to derive the default
    from). Submodules are initialized after the branch switch when
    `.gitmodules` appears.
  - Local submodules get `--recurse-submodules` on the clone (per the
    plan) plus a post-checkout `git submodule update --init --recursive`
    so the target branch's submodule pointers win.
  - The branch is validated with `git check-ref-format refs/heads/...`,
    and a leading `-` is rejected (exit 2) before any side effect.
  - The existing-checkout hints implement R3's three-way split verbatim; a
    detached HEAD counts as the wrong branch. The dirty check uses
    `git status --porcelain`, so untracked files count as dirty.
  - The checkout path is made absolute, trailing slashes are stripped, and
    a new clone's parent directories are created recursively.
- Tests: extended the Step 1 suite (per its integration note) to 92 checks;
  `lib.sh` gained `run_split`/`run_in_split` (separate stdout and stderr),
  `assert_eq`, `assert_err_grep`, and `new_repo`. Identity runs use a
  controlled `GIT_CONFIG_GLOBAL`/`HOME`/`XDG_CONFIG_HOME` with
  `GIT_CONFIG_NOSYSTEM=1`, so the developer's real identity cannot leak
  into the fixtures.
- Compliance: both new scripts are in the original-content REUSE
  annotation; `uvx reuse lint` passes.
- Implications: Step 3 consumes the printed checkout path. Step 5 imports
  `git_identity.py` and passes `GIT_AUTHOR_*`/`GIT_COMMITTER_*` from the
  `GIT_ID_*` values whenever a field's source is `parameter` (or `missing`,
  though that exits 3 first). The image (Step 6) bakes only `verdict.py`;
  the checkout scripts stay host-side.
- Review round 1 (`step-2-review-v1.md`): fixed both Should-fix code
  findings — the untracked copy now skips (with a warning) paths tracked in
  the checkout, and the suite covers the remote-URL, per-field identity-mix,
  and submodule branches (117 checks) — and adopted the Nice-to-have dirty
  hint. The local step commit was amended to `PDD implementation step 2`;
  see `step-2-review-v1-rebuttal.md`.
- Language correction (supervisor directive): ported from bash to Python 3
  (standard library only); the 117-check suite passes unchanged. See the
  "Language correction" section above.

## Step 3: `scaffold_pdd.py`

**Objective:** SOP step 2 as a script (R3 step 2 + script contract): the
PDD project tree inside the checkout and the initial commit message.

**Guidance:** Create `{checkout_root}/.agents/planning/{branch}/` with
`research/`, `design/`, `implementation/`; copy `rough_idea_path` content
to `rough-idea.md`; write `summary.md` starting with a
`## Project parameters` section listing every SOP parameter and its value.
Missing or non-file `rough_idea_path` → exit 2 before any side effect
(create nothing). Print the initial commit message
`PDD project setup for {branch}` on stdout — the commit itself is made by
the host agent, not the script.

**Tests:** Tree layout assertions; `summary.md` contains the parameters
section with all R2 parameters and their values; the printed commit
message; missing rough idea → exit 2 and no directory created (nested
branch names, e.g. `feature/login` → `.agents/planning/feature/login/`,
create parents recursively).

**Integration:** Runs on the Step 2 checkout; its output is the
`{project_dir}` that the container agents will read (`summary.md` is the
basic context for every agent, R7).

**Demo:** Scaffold the fixture checkout; show the tree and
`summary.md`'s parameters section.

**Implementation notes:**

- Implemented `scripts/scaffold_pdd.py` (Python 3 stdlib). It validates the
  checkout, the rough idea, the branch (`git check-ref-format`), and the
  project directory before any side effect; then creates `research/`,
  `design/`, `implementation/`, copies the rough idea, creates an empty
  `idea-honing.md`, and writes `summary.md` as a bullet list of every R2
  parameter (`(empty)` for empty values). stdout is exactly the initial
  commit message.
- Deviation (addition): `idea-honing.md` is created empty. The plan's
  guidance omitted it, but R3 step 2 says "as specified by
  `skills/pdd/SKILL.md` step 1", and that step requires the file; the
  Architect appends the clarification log to it.
- Interpretation: an existing **non-empty** project directory exits 2 with a
  hint. The base skill would ask the user; unattended, failing loudly is the
  safe replacement, and it prevents merging into a previous PDD project. An
  existing empty directory is accepted.
- Interpretation: the summary values are the parameter strings as passed
  (defaults applied), with `(empty)` for empty ones; the section starts the
  file, as the plan requires. The default `project_git_repo` resolves from
  the current directory like R2 says when the option is omitted.
- Tests: extended the suite to 163 checks (tree layout, rough-idea copy,
  empty idea-honing, every parameter/value in `summary.md`, defaults, the
  exact commit message, missing/non-file rough idea creating nothing, the
  non-empty project directory, nested branch parents, and the guards).
- Compliance: `scaffold_pdd.py` is in the original-content REUSE annotation;
  `uvx reuse lint` passes.
- Implications: the Manager and every agent read `summary.md` as basic
  context (R7), so its parameter section is the source of truth for the run;
  Step 4 consumes the same parameters from the generated config.
- Review round 1 (`step-3-review-v1.md`): fixed all four Should-fix findings
  — `errors="surrogateescape"` on every decoded git output (with a
  non-UTF-8 path fixture), a scaffold check that the checkout is the root of
  a work tree on the requested branch (wrong-branch and non-repository
  fixtures), the restored `#+\s+` Must-fix heading rule, and the
  cross-cutting commit grammar — and adopted the positive-budget guard. The
  suite is now 176 checks. Step 3 landed inside the pushed language
  correction commit; from Step 4 onward, steps return to
  `PDD implementation step {m}`. See `step-3-review-v1-rebuttal.md`.
- Supervisor directive: `make test`/`make test-e2e` run ruff (linter and
  format check) and mypy via `uvx` over the skill scripts; the repo-level
  `ruff.toml` pins the rule set, CI installs uv, and the caches live under
  `.local/` (`.venv/`, `.ruff_cache/`, and `.mypy_cache/` are also ignored).
- Review round 2 (`step-3-review-v2.md`): the round-1 fixes and the quality
  gates landed in the pushed, ad-hoc-named
  `autonomous-pdd: attend step 3 review 1` commit; it is not rewritten.
  This round adopts the scaffold refactor (one local `run_git` helper) and
  closes the step with the agreed grammar: `PDD implementation step 3` for
  the implementation closure and `PDD code review step 3 round 2` for the
  review artifacts. See `step-3-review-v2-rebuttal.md`.

## Step 4: Vibe harness templates and `gen_container_config.py`

**Objective:** The per-run container configuration (R6): the run directory
with its `vibe/` subtree and unmounted `env.txt`, generated from the
`harness/vibe/` templates.

**Guidance:** Templates first, in `harness/vibe/`:
`config.toml.tpl` (five `[[models]]` presets with the R7 aliases and
thinking levels, `skill_paths = ["/opt/skills"]`,
`max_subagents = 4`, `max_concurrent_subagents = 1`), one agent template
per role in `agents/` (`pdd-manager`, `pdd-architect`,
`pdd-reviewer-basic`, `pdd-reviewer-advanced`, `pdd-coder`) carrying the
R6 permission design — denylists for everyone (`git push`, branch
creation, `git fetch`/`pull`/`remote`/`clone`, destructive commands,
`sed`/`awk`), read-only git allowlist for all, `git add`/`git commit`
only in the manager, the union rule in the manager file, the no-grep
workaround instructions in every template, and reviewer `write_file`
allowlists that match review files but **never** `-rebuttal` files; and
`manager-prompt.md.tpl` (basic context + unattended clause + the R8
mermaid workflow + the resume clause + the judgment-fallback rules +
"always use `verdict.py` first" + the verdict exit-code contract: exit 0
carries the verdict, exit 1 triggers the judgment fallback, and exit 2 is a
caller bug — stop cleanly and record it, never treat it as approval or
fallback input). Use a simple placeholder scheme
(`{{param}}`) — no templating dependency. Then
`gen_container_config.py`: render into the run directory
`{checkout_root}.run/` — `vibe/` (config, `agents/`, `manager-prompt.md`)
plus `env.txt` (mode 600, unmounted sibling, written only when
`MISTRAL_API_KEY` is set) — and print the R6 env-var table to stdout.

**Tests:** Golden-file checks of the generated run directory: snapshot
`config.toml` and the agent files for a fixed parameter set; assert
denylists present for every agent; only the manager has `git commit`; the
union rule is in the manager file; the printed `--add-dir`/`PDD_RO_PATHS`
pairs match the `read_only_mount_paths` input; the reviewer allowlist
globs match `-review-v{1..99}.md` files and reject `-rebuttal` files;
`env.txt` is mode 600 and sits outside `vibe/`; multiple
`read_only_mount_paths` basename collisions get `_2`, `_3` suffixes.

**Integration:** Consumes R2 parameters; its output is what
`launch_container.py` mounts (Step 5) and what `run_manager.py` (Step 6)
starts the session from.

**Demo:** Generate a run directory for the fixture; show the tree,
`config.toml`, one agent file, and the env-var table.

**Implementation notes:**

- Implemented the R6 harness templates in `harness/vibe/`:
  `config.toml.tpl` (five `[[models]]` presets with the R7 aliases and
  thinking levels, `skill_paths = ["/opt/skills"]`, `max_subagents = 4`,
  `max_concurrent_subagents = 1`), `agents/pdd-manager.toml.tpl`,
  `agents/pdd-architect.toml.tpl`, `agents/pdd-reviewer.toml.tpl`,
  `agents/pdd-coder.toml.tpl`, and `manager-prompt.md.tpl`. All templates use
  the `{{placeholder}}` scheme; the generator rejects unknown placeholders.
- Every agent's `instructions` is authored in the `agent-sop-author` SOP
  structure (title, Overview, Parameters with acquisition constraints,
  numbered Steps with RFC 2119 constraints, Shell Rules, Examples,
  Troubleshooting) while staying a Vibe-specific TOML file (the rough idea
  forbids abstracting agent instructions into a skill). Every agent's basic
  context points at `summary.md`, the PDD skill, and the full mount list. The
  four mandatory interactive parameter-acquisition directives are adapted to
  the unattended run: the parameters are always supplied by the environment
  and the Manager's message, so a missing value is derived from
  `summary.md`/git and recorded instead of asking. The Manager's instructions embed the R8
  workflow mermaid diagram; the initial manager prompt carries the same
  diagram and a test extracts both blocks and asserts they are identical.
  This closes the rough idea's "instructions created with /agent-sop-author"
  and "manager instructions contain a mermaid diagram" requirements.
- `scripts/gen_container_config.py` renders the run directory
  `{checkout_root}.run/` (`vibe/config.toml`, `vibe/agents/*.toml`,
  `vibe/manager-prompt.md`) and the unmounted `env.txt` (mode 600, written
  only when `MISTRAL_API_KEY` is set), then prints the R6 env-var table on
  stdout. Step 5 added the host-only `params.json` beside `env.txt`; the
  launcher uses it to reject a drifted invocation. It accepts the three R2 budgets and `read_only_mount_paths`, maps
  each read-only path to `/ro/{basename}` with `_2`, `_3` collision suffixes,
  and prints the matching `--add-dir` grants in the table. Exit codes: 0
  success, 2 bad parameters, 3 incomplete installation or filesystem failure.
- Interpretations and deviations:
  - One reviewer template, not two: R7 says the two reviewer instances come
    from the same template with different `active_model` and description, so
    `pdd-reviewer.toml.tpl` is rendered twice (`pdd-reviewer-basic`,
    `pdd-reviewer-advanced`); the plan's per-role listing is read as five
    generated agent files.
  - The templates follow `.vibe/agents/ponytail-reviewer.toml`: usage header,
    a strict shell-rules section (bare git commands; no `cd`, `pushd`, or
    `git -C`), the `rg` + `read_file` offset/limit workaround, and
    `permission = "ask"` with an allowlist/denylist for bash. The reviewer's
    `write_file` uses `permission = "ask"` with only the review-file globs,
    so the allowlist is exclusive (programmatic mode denies unmatched writes)
    and never accepts `-rebuttal` files. File tools carry
    `outside_workdir = "deny"`; `/ro/*` stays readable through the session's
    `--add-dir` grants. Each subagent's `enabled_tools` narrows the Manager's
    union (`read_file`, `write_file`, `edit`, `bash`, `skill`, `todo`, plus
    `agents_spawn` for the Manager).
  - Model IDs: `mistral-large-4-0` and `zai-glm-5-3` are Mistral's documented
    API IDs. The provider's `/v1/models` list (Step 8 live run) shows the
    account's DeepSeek ID is `deepseek-v4-1-flash-1017`; the manager and coder
    presets use that exact ID at `thinking = "max"`. `config.toml.tpl` remains
    the single source.
  - Network egress: the Architect may `curl` documentation and the Coder may
    run package managers (`pip`, `npm`, `uv`, `cargo`, …) that download and
    execute third-party code. This is accepted on purpose: the container is
    the trust boundary, the run is disposable, and `MISTRAL_API_KEY` never
    enters the container (R5's hidden `--env-file`). A future reader must not
    "tighten" these allowlists without replacing the research fetches and
    build/test steps they enable.
  - Empty `read_only_mount_paths`: the printed `PDD_RO_PATHS` value is empty,
    never a placeholder. Steps 5–6 must pass it empty (or unset) and add no
    `--add-dir` flags; a literal placeholder must never be forwarded as a
    path list.
  - `env.txt` is removed when the key is unset, so an absent or rotated key
    cannot leave a stale secret; the generator exits 0 with a warning and
    `launch_container.py` (Step 5) owns the fail-fast exit 3.
  - The generator does not verify the project tree: SOP ordering (scaffold
    before launch) owns that, and the Manager's basic context fails loudly if
    `summary.md` is absent.
- Tests: extended the suite to 429 checks, including golden-file snapshots
  under `tests/skills/autonomous-pdd/fixtures/golden-run/` (exact rendered
  output for a fixed parameter set), generated-TOML parse checks, denylist and
  git allowlist assertions for all five agents, the union rule, the reviewer
  allowlist's positive/negative glob matches, the env-var table and
  `--add-dir` pairs, basename collisions, and the `env.txt` mode/absence
  cases. The SOP-structure checks assert the required agent-instruction
  sections for all five agents, and the diagram checks assert that the
  Manager's instructions and the initial prompt carry the same mermaid
  workflow.
- Compliance: `harness/vibe/**`, `scripts/gen_container_config.py`, and the
  golden fixtures are in the original-content REUSE annotation; `uvx reuse
  lint` passes.
- Implications: Step 5 imports the run-dir layout (`{checkout_root}.run/vibe`,
  `env.txt`) and the env-var names; Step 6's `run_manager.py` consumes
  `PDD_RO_PATHS` for `--add-dir` and starts the session with the generated
  prompt; the E2E suite (Step 8) verifies the model IDs and the Vibe config
  schema against the pinned CLI.
- Review round 1 (`step-4-review-v1.md`): Ship with five Nice-to-haves, all
  adopted. The Working agreements now scope the commit grammar to the
  runtime; the network-egress posture and the empty-`PDD_RO_PATHS` rule are
  recorded here; every agent denylist gained the precedent's `git -C`,
  `git --git-dir`, `git --work-tree`, `cd`, and `pushd` entries; and the
  Manager template now uses the `{{verdict_script}}` placeholder instead of
  hardcoding the image path. The suite is 457 checks. See
  `step-4-review-v1-rebuttal.md`. Step 5 later extracted the shared R6
  run-directory/mount/env mapping into `scripts/run_config.py`; the generator
  imports it and its output is unchanged.

## Step 5: `launch_container.py`

**Objective:** SOP steps 3b–4 as a script (R5 + R3 step 4 + script
contract): verify the image, build and start the container, print the
operator report.

**Guidance:** Image check via `docker image inspect` → exit 3 with the
absolute-path `setup.py` command (invoked with `python3`) when missing. Container name: sanitize
the branch to `[a-zA-Z0-9][a-zA-Z0-9_.-]+` (invalid → `-`), suffix
`-1`, `-2`, … from `docker ps -a` when taken; never modify the branch
parameter itself. `docker run -d -it` with the mounts: workspace rw at
`/workspace`; each `read_only_mount_paths` entry ro at
`/ro/{basename}`; the fixed default tool configs ro, silently skipping
missing (`~/.npmrc`, `~/.gitconfig`, `~/.cargo/`, `~/.gradle/`) plus
`tools_mount_paths`; `~/.m2` rw (hardcoded exception); the run dir's
`vibe/` subtree rw at `/home/agent/.vibe`. Env: `--env-file
{run_dir}/env.txt` (exit 3 when `MISTRAL_API_KEY` is unset), `-e` the R6
env vars, and — via the Step 2 identity helper — `GIT_AUTHOR_*`/
`GIT_COMMITTER_*` when the clone lacks identity. Then print the report:
container name, `docker logs -f`, `docker exec -it … bash`, the PR
summary location, the live-mount caution, and the publish commands with
their three cases (`remote set-url` from the source repo's `origin` when
the clone's origin is a local path; no set-url when it is already a
remote; a hint when the source has no `origin`), then
`git -C {checkout_root} push -u origin {branch}`.

**Tests:** Stubbed `docker` binary capturing argv: image-missing →
exit 3 + hint; sanitization (`feature/login` → `feature-login`) and
suffixing; argument construction (rw/ro mount flags, `--env-file`,
env vars, conditional identity vars); unset key → exit 3; publish-command
printing for the three origin cases.

**Integration:** The mount of Step 4's run directory and the checkout
from Step 2; the only step that talks to Docker besides the build.

**Demo:** With the stub: show the constructed `docker run` invocation and
the operator report; if Docker is available, optionally run it against
the Step 6 image for real.

**Implementation notes:**

- Implemented `scripts/launch_container.py` (Python 3 stdlib) and extracted
  the shared R6 run-directory, `/ro` mapping, and env-var contract into
  `scripts/run_config.py`, imported by both the Step 4 generator and the
  launcher (bytecode writes disabled before the import). The generator's
  output is unchanged; its suite and golden files still pass.
- Interface: `--checkout-root`, `--project-git-branch`, `--project-git-repo`,
  `--harness` (vibe only), the three budgets, `--read-only-mount-paths`,
  `--tools-mount-paths`, `--git-user-name`/`--git-user-email`. stdout is only
  the operator report; docker output, hints and errors go to stderr. Exit
  codes: 0 success; 2 bad parameters, a missing or drifted generated run
  directory or parameter record, or a missing read-only mount; 3 missing
  docker/git/image/identity, an unset `MISTRAL_API_KEY`, or a failed docker
  invocation.
- Behavior:
  - `docker` and `git` are required up front (exit 3); the image check
    follows them and precedes the key, run-directory, and identity checks.
  - The image check: `docker image inspect autonomous-pdd:latest`; on
    failure, exit 3 with `python3 <absolute>/scripts/setup.py`.
  - Container name: invalid characters become `-`; the branch parameter is
    never modified. Docker's rule needs an alphanumeric first character and
    at least two characters, so such names get a `pdd-` prefix; `docker ps -a
    --format '{{.Names}}'` then drives `-1`, `-2`, … suffixes.
  - Mounts: workspace rw at `/workspace`; read-only references at
    `/ro/{basename}` with the generator's `_2`/`_3` mapping (a missing path
    exits 2 naming it); `~/.npmrc`, `~/.gitconfig`, `~/.cargo`, `~/.gradle`
    ro when present; `tools_mount_paths` ro (home-relative paths map under
    `/home/agent`, other paths at the same absolute path; missing entries are
    skipped silently); `~/.m2` rw when present, skipped when missing so
    Docker does not create a root-owned host directory; the run directory's
    `vibe/` rw at `/home/agent/.vibe`.
  - Env: `--env-file <run>/env.txt` for `MISTRAL_API_KEY` (unset → exit 3);
    `-e` the R6 env vars (`PDD_RO_PATHS` is an empty value, never a
    placeholder, without reference mounts); all four resolved
    `GIT_AUTHOR_*`/`GIT_COMMITTER_*` values whenever the identity is resolved
    (clone or parameter), not only parameter-sourced fields: the clone may
    have resolved them from `~/.config/git/config`, the system config, or a
    redirected `GIT_CONFIG_GLOBAL`, none of which the container can see, so
    the env vars are the fallback R3 requires regardless of `~/.gitconfig`;
    no identity → exit 3.
  - Drift guard: the generator writes the host-only `params.json` (branch,
    the three budgets, and the read-only paths) beside `env.txt`, outside the
    mounted `vibe/` subtree. The launcher compares the fields it also holds
    and exits 2 on any mismatch, so a copy-paste slip between SOP steps 3a
    and 3b cannot produce an unattended run with two budget sets. A missing
    or unreadable record exits 2 with the generator hint.
  - Report: container name, image, logs/shell commands, PR summary path, the
    live-mount caution, and the publish commands with the three origin cases
    (local clone + source origin → `remote set-url` then push; remote clone →
    push only; source without origin → hint then push). A clone without an
    origin gets a hint to add one.
- Interpretations:
  - A failed `docker ps`/`docker run` exits 3 (an environment failure);
    parameter and mount problems exit 2. The image-missing hint is printed
    even when the daemon is down; the suggested build then shows the real
    error.
  - The design does not specify the container path for `tools_mount_paths`;
    home-relative paths are placed at the same `~/...` path inside the
    container, and other paths at the same absolute path.
  - The `pdd-` prefix and two-character minimum enforce Docker's name rule for
    branches such as `a` or `_feature`; the plan's `feature/login` case is
    unchanged.
- Tests: the suite is now 588 checks. A docker stub records argv and
  simulates `image inspect`, `ps`, and `run`; the cases cover image-missing,
  the full invocation (mounts, env file, env vars, defaults, tool mounts,
  skip semantics), name sanitization/suffixing/padding, the unset key, a
  missing run directory, a missing read-only mount, a missing or unreadable
  `params.json`, parameter drift (branch, budget, read-only paths),
  docker-run failure, missing docker/git, the identity cases (clone via
  `GIT_CONFIG_GLOBAL`, parameters, per-field mix, an XDG-only identity,
  neither), and the three publish cases.
- Compliance: `launch_container.py` and `run_config.py` are in the
  original-content REUSE annotation; `uvx reuse lint` passes.
- Implications: Step 6 bakes `run_manager.py` and consumes this env contract;
  Step 7's setup script calls the launcher; Step 8 verifies the real docker
  run and the entrypoint flags end to end.
- Review round 1 (`step-5-review-v1.md`): verdict `fix 1 first`. All three
  findings addressed: identity env vars are now passed for every resolved
  field (the XDG/system/redirected-global case is tested), the missing-`git`
  guard exits 3 instead of crashing, and the new `params.json` record plus
  the launcher's comparison closes the generator/launcher parameter drift.
  See `step-5-review-v1-rebuttal.md`.

## Step 6: Docker image — `assets/Dockerfile`, `build_image.py`, `run_manager.py`

**Objective:** The reproducible image (R5): recipe, build script, and the
baked entrypoint that starts the Manager session.

**Guidance:** `assets/Dockerfile`: `FROM debian:bookworm-slim`; apt-install
`ca-certificates curl bash git unzip zip procps ripgrep python3` (root); create
non-root user `agent` (home `/home/agent`) and switch `USER agent`
before the per-user installs: `uv` → sdkman → nvm + LTS Node →
opencode; `COPY` the three base
skills (`pdd`, `ponytail-review`, `codebase-summary` — **not**
`ponytail-review-pdd`) to `/opt/skills/`, and the skill's `verdict.py`
next to them; `COPY` `run_manager.py` to `/opt/skills/`; then, **as the last layers** —
so a `VIBE_VERSION` bump rebuilds only them and reuses the cached
layers below (warm BuildKit cache): `ARG VIBE_VERSION=<current>` +
`RUN uv tool install --python 3.14 mistral-vibe==${VIBE_VERSION}`,
followed by the versions stamp `RUN` (`vibe --version`,
`opencode --version`, `node --version` > `/opt/harness-versions.txt`);
finally the metadata: `ENTRYPOINT ["python3", "/opt/skills/run_manager.py"]`, consistent `HOME`,
`WORKDIR /workspace`. The Dockerfile `ARG` is the single source of truth
for the pin — no duplicate flag on `build_image.py` (Docker's native
`--build-arg` covers one-offs). `scripts/build_image.py`:
`docker build` with context `skills/` and
`-f skills/autonomous-pdd/assets/Dockerfile` (the context must include
the sibling skill trees), tags `autonomous-pdd:v{VERSION}` + `:latest`
with a `VERSION` constant. `scripts/run_manager.py`: `cd /workspace`;
split `PDD_RO_PATHS` into repeated `--add-dir` flags; exec
`vibe --agent pdd-manager --trust --output streaming
--output-dir /home/agent/.vibe
--prompt-file /home/agent/.vibe/manager-prompt.md --max-turns {N}` —
stdout is what `docker logs` shows.

**Tests:** Hermetic, with the stubbed docker: `build_image.py` invocation
construction (context, `-f`, both tags); Dockerfile content assertions
(required COPY targets present including the three skills plus
`verdict.py`/`run_manager.py` and **not**
`ponytail-review-pdd`, `python3` apt-installed, `ENTRYPOINT` uses
`python3` and `run_manager.py`, `USER agent`, no
`USER root` after the switch, `ARG VIBE_VERSION` present and used as
`mistral-vibe==${VIBE_VERSION}`, the versions-stamp `RUN` present, and
the Vibe install ordered after the other tool installs — install-last);
`run_manager.py` flag construction from a
fixed env contract (multiple `--add-dir`, `--prompt-file`, `--output-dir`
directory).

**Integration:** The entrypoint consumes Step 4's generated prompt and
config and Step 5's env contract; the real build + live run is the E2E
suite's territory (Step 8).

**Demo:** `python3 skills/autonomous-pdd/scripts/build_image.py` succeeds
locally (needs Docker); `docker run --rm autonomous-pdd:latest ls
/opt/skills` shows the three skills plus `verdict.py` and `run_manager.py`, and `cat /opt/harness-versions.txt`
shows the pinned Vibe version and the frozen tool versions.

**Implementation notes:**

- Implemented `assets/Dockerfile`, `scripts/build_image.py`, and
  `scripts/run_manager.py`. The Dockerfile follows R5: `debian:bookworm-slim`,
  a root apt layer, the fixed unprivileged `agent` user, the per-user
  uv → sdkman → nvm + LTS Node → opencode installs, the three base skills
  plus `verdict.py`/`run_manager.py` copied into `/opt/skills`, then the
  pinned Vibe install (`ARG VIBE_VERSION=3.1.5`) and the versions stamp as
  the final layers. `ENTRYPOINT ["python3", "/opt/skills/run_manager.py"]`,
  `WORKDIR /workspace`, `HOME=/home/agent`.
- `build_image.py` builds with `skills/` as the context and the skill's
  Dockerfile, tags `autonomous-pdd:v0.1.0` and `autonomous-pdd:latest`,
  forwards Docker's build progress to stderr, and prints the two tags on
  stdout. It passes no `--build-arg`, so the Dockerfile ARG remains the single
  source of the pin. Exit codes: 0 success, 2 usage, 3 missing docker,
  incomplete installation, or failed build.
- `run_manager.py` reads `PDD_CHECKOUT` (default `/workspace`) and
  `PDD_RO_PATHS`, maps each path to one `--add-dir`, and execs
  `vibe --agent pdd-manager --trust --output streaming … --output-dir
  /home/agent/.vibe --prompt-file /home/agent/.vibe/manager-prompt.md
  --max-turns 400`. It stays standalone (the image copies only it and
  `verdict.py`) and inherits stdio so `docker logs` streams.
- Interpretations and deviations:
  - `VIBE_VERSION = 3.1.5`: the version this repository already runs (the
    rough idea names it) and the local CLI reports.
  - `VERSION = "0.1.0"` in `build_image.py`; Step 7's `SKILL.md` metadata
    version must match it.
  - `MAX_TURNS = 400` is the fixed turn bound — the design names the flag but
    not its value. Review loops stay bounded by the `max_*_review_rounds`
    parameters; a run that exhausts the turn bound stops cleanly and is
    resumed by re-running the launcher.
  - The working directory comes from `PDD_CHECKOUT` (default `/workspace`)
    instead of a hardcoded `chdir("/workspace")`. In the container the two
    coincide; the env indirection keeps R6 as the single contract and makes
    the entrypoint hermetically testable.
  - The real build exposed two additions to the plan's package list:
    `~/.local/bin` and `~/.opencode/bin` are added to `PATH` (uv and opencode
    install there; without it the Vibe layer failed with `uv: not found`),
    and `libatomic1` is apt-installed (the LTS Node binary cannot load
    `libatomic.so.1` without it). `libatomic1` is the only package beyond the
    plan's list.
- Tests: extended the suite to 648 checks — build invocation (context,
  Dockerfile, both tags), failed build, missing docker, usage; Dockerfile
  content and layer order (base, user, apt packages, baked skills, Vibe pin
  and install-last); and the entrypoint's flag composition, empty
  `PDD_RO_PATHS`, missing vibe, unusable checkout, and exit-code propagation.
  The stubbed docker gained a `build` branch.
- Demo/validation: `build_image.py` built `autonomous-pdd:v0.1.0` and
  `:latest`; `/opt/skills` holds exactly `pdd`, `ponytail-review`,
  `codebase-summary`, `verdict.py`, and `run_manager.py`; the versions stamp
  reads `vibe 3.1.5`, `1.19.6` (opencode), `v26.13.1` (node); the container
  runs as uid 1000 `agent`. The inspection commands use `--entrypoint ls` /
  `--entrypoint cat`, because the image's own ENTRYPOINT would otherwise
  receive them as arguments to `run_manager.py`. `make test` and
  `uvx reuse lint` pass.
- Compliance: the Dockerfile and both scripts are in the original-content
  REUSE annotation.
- Implications: Step 7's setup script calls `build_image.py` and must keep
  the skill metadata version equal to `VERSION`; Step 8's E2E suite uses the
  built image and validates `--prompt-file` and `--add-dir` against Vibe
  3.1.5; a `VIBE_VERSION` bump rebuilds only the last install layer and the
  versions stamp.
- Review round 1 (`step-6-review-v1.md`): verdict `fix 1 first`.
  - Finding 1 (Should fix, record only): the design's `--env-file` security
    claims overstate the boundary, and one is false. Docker passes
    `--env-file` entries into the container environment, so
    `MISTRAL_API_KEY` is a process environment variable inside the container
    (Vibe cannot call the API otherwise) and appears in
    `docker inspect .Config.Env` to anyone with Docker access — who could
    also read it with `docker exec env`. What the unmounted `env.txt`
    actually guarantees is that the key is never a **file** inside the
    container (and never appears in the mounted run directory). Agents are
    kept from copying it into commits by the tool allowlists and the agent
    instructions, not by cryptography: `rg` is allowlisted and a shell
    command can read `/proc/self/environ`. The mechanism follows R5/R6 and
    needed no logic change; the generator's docstring now states the real
    boundary. Step 7's README MUST describe it in these terms and MUST NOT
    repeat "never exists inside the container" or "stays out of
    `docker inspect` metadata". The earlier Step 4 note's shorthand ("the
    API key never enters the container") is superseded by this paragraph.
  - Finding 2 (Nice to have): added the `check_installation` fixture — a
    copied `skills/` tree with `pdd` removed exits 3, names the missing
    path, and invokes no docker build. The suite is now 652 checks.
- Review round 2 (`step-6-review-v2.md`): Ship with no findings. The
  round-1 record, the corrected generator docstring, and the Step 7 README
  binding were confirmed; the suite stays at 652 checks. Step 6 is complete.

## Step 7: `setup.py`, `SKILL.md`, `README.md`, and repo wiring

**Objective:** The user-facing surface and install wiring (R1, R4): the SOP
itself, the manual, the references, the installer, the Makefile entry, and
the compliance artifacts.

**Guidance:** `SKILL.md` per the `agent-sop-author` SOP structure: the R2
parameter table, the four numbered R3 steps with RFC 2119 constraints, a
pitfalls section (dirty source, name sanitization, resume =
launcher-only, parameters govern round budgets), all under 500 lines —
deterministic logic stays in `scripts/` as Python 3 standard-library
scripts (the `agent-sop-author` rule), never prose. `README.md`: what
it is, how to use it (setup, parameters, run), how it works (image,
agents, loops), "parameters govern", manual resume, and a **How-to**
section whose "Updating the Vibe CLI" subsection spells out the
procedure: bump `VIBE_VERSION` in `assets/Dockerfile`, run
`build_image.py` (cached, fast rebuild), run the E2E smoke suite
against the new image before trusting it, and commit the bump. The
"how it works" section MUST state the real API-key boundary recorded in
Step 6's review-round note (never a file inside the container; still a
container process environment variable, visible in `docker inspect` and
readable from `/proc/self/environ`), not the design's overstatement.
`references/references.md`: the Docker CLI and Vibe doc links
(R1). `scripts/setup.py`: `-g` → `~/.agents/skills/` + `~/.vibe/`,
else `TARGET_DIR/.agents/skills/` + `TARGET_DIR/.vibe/`; `-harness` —
only `vibe` accepted, anything else exits with an explicit error; then
call `build_image.py`. Repo wiring: add `autonomous-pdd` to the root
`Makefile` `SKILLS` variable; add the skill's `LICENSE` sidecar (MIT,
matching the sibling skills) and the REUSE.toml entries for every file
created in Steps 1–7 (if not already added per step).

**Tests:** `validate-skill.py skills/autonomous-pdd` exits 0 with no
errors; `SKILL.md` under 500 lines; `setup.py` against a temp TARGET
installs the skill and vibe config in the right places, `-g` variant with
an overridden `HOME`, unknown `-harness` errors; `make install
TARGET_DIR=<tmp>` copies the skill (the guarded install list now includes
it); `uvx reuse lint` passes.

**Integration:** Wires everything from Steps 1–6 into the distributable
skill; `make install` picking it up is the repo's distribution gate.

**Demo:** `setup.py` into a temp project shows the installed tree;
validator, `make test`, and `uvx reuse lint` all green in one pass.

**Implementation notes:**

- Implemented `scripts/setup.py`, the full `SKILL.md` (353 lines), `README.md`,
  `references/references.md`, and the MIT `LICENSE` sidecar. The Makefile
  `SKILLS` entry and the `test-install.sh` mirror were already in place from
  Step 1; the REUSE annotation now covers the new files.
- `setup.py` behavior: local mode installs to
  `TARGET_DIR/.agents/skills/autonomous-pdd/` and
  `TARGET_DIR/.vibe/autonomous-pdd/`; `-g` installs to
  `~/.agents/skills/autonomous-pdd/` and `~/.vibe/autonomous-pdd/`. It copies
  the whole skill (ignoring `__pycache__`/bytecode), copies the selected
  harness templates, prints both destinations, then calls `build_image.py`.
  It rejects an unsupported harness, `-g` combined with `TARGET_DIR`, a
  missing target directory, the skill's own repository as target, and a
  source/destination overlap. Exit codes: 0 success, 2 bad parameters, 3 an
  incomplete installation or failed build. After a failed build the files
  remain installed and the error says so.
- Interpretations and deviations:
  - `TARGET_DIR` defaults to the current directory and must already exist;
    creating a missing project directory is left to the user, matching the
    Makefile's install guard.
  - R4's "harness-specific agent configuration" is the `harness/vibe/`
    template tree. It is installed under `.vibe/autonomous-pdd/` rather than
    directly into `.vibe/`, because the files are `.toml.tpl` templates with
    run-time placeholders: installing them as active `config.toml`/`agents/`
    files would be ignored at best and would collide with a user's real Vibe
    configuration. The per-run generator still writes the active config into
    `{checkout_root}.run/vibe/`; the installed templates are the sources.
  - `setup.py` calls the source `build_image.py`, so it must run from the
    epinoia repository checkout (the build context needs the sibling `pdd`,
    `ponytail-review`, and `codebase-summary` trees). The README states this;
    an incomplete sibling set produces `build_image.py`'s explicit exit-3
    message.
  - `SKILL.md` metadata version `0.1.0` matches `build_image.py`'s `VERSION`;
    the suite pins the equality.
- `SKILL.md`: the `agent-sop-author` structure with the R2 parameter table,
  the four acquisition directives, four numbered R3 steps, pitfalls
  (dirty source, slash branches, parameters govern, launcher-only resume,
  the API-key boundary, live mount), examples (full run and resume), and
  troubleshooting. It is 353 lines, under the 500-line limit. The key
  acquisition is documented where the operator needs it:
  <https://chat.mistral.ai/code/extensions> → **Advanced** → copy the Mistral
  key → export `MISTRAL_API_KEY`.
- `README.md` carries the user manual: requirements and the key page, setup,
  the parameter table with "parameters govern", a manual run, how it works
  (image, agents, review loops, resume, the correct API-key boundary, the run
  directory), the How-to section (get a key, update the Vibe CLI, global
  install, read-only references, inspect the image), scripts, and
  troubleshooting. The "Updating the Vibe CLI" procedure is
  bump `VIBE_VERSION` → `build_image.py` → E2E suite (`make test-e2e`) →
  commit the bump. The README deliberately states the corrected key
  boundary (never a file in the container; still a process env var visible in
  `docker inspect` and `/proc/self/environ`) and the suite guards against
  the old "never exists inside the container" wording returning.
- Tests: extended the suite to 703 checks. New groups cover the shipped
  documents, `SKILL.md` under 500 lines, the real `validate-skill.py` run
  (0 errors, 0 warnings), the metadata/`VERSION` equality, the key page and
  the corrected key wording, `setup.py` local and global installs, the
  installed skill and template paths, the build-context invocation, the
  harness/`-g`/missing-target guards, `--help`, and the failed-build path.
- Demo/validation: `setup.py .local/setup-demo` installed the complete skill
  and `.vibe/autonomous-pdd/{config.toml.tpl,agents/*.toml.tpl,
  manager-prompt.md.tpl}`, then rebuilt `autonomous-pdd:v0.1.0` and
  `:latest`. `make test` (five suites), the validator, and
  `uvx reuse lint` (235 files) pass.
- Compliance: `LICENSE`, `README.md`, `references/**`, and `scripts/setup.py`
  joined the original-content REUSE annotation.
- Implications: Step 8's E2E suite drives the installed scripts and the real
  image; `make install` ships the complete skill; the README's Vibe update
  procedure is the documented bump path.
- Review round 1 (`step-7-review-v1.md`): verdict `fix 1 first`.
  - Finding 1 (Should fix): fixed the unguarded `env.txt` placement.
    `gen_container_config.py` now checks whether the run directory is inside
    a git work tree and whether `env.txt` is ignored there; an unsafe,
    unignored placement exits 2 with the `.gitignore`/move remedy and
    removes any existing `env.txt`, so a live key cannot sit one
    `git add -A` from a commit. The deliberate gitignored case still runs.
    New fixtures cover the wrapper-repo failure, the stale-key removal, and
    the ignored success; the README "Run directory" section and the SKILL.md
    troubleshooting name the error.
  - Finding 2 (Nice to have): the README's "API key boundary" now documents
    removing `env.txt` after a run and rotating it by regenerating with the
    new key (or with the key unset).
  - Finding 3 (Nice to have): `setup.py` now replaces the installer-owned
    skill and harness directories instead of merging into them, so an
    upgrade cannot leave stale removed files; a reinstall fixture covers
    the stale-script and stale-template cases.
  The suite is now 719 checks; see `step-7-review-v1-rebuttal.md`.
- Review round 2 (`step-7-review-v2.md`): Ship with no findings. The
  `env.txt` placement guard, the key cleanup/rotation documentation, and
  the reinstall replacement semantics were confirmed; the suite stays at
  719 checks. Step 7 is complete.

## Step 8: End-to-end suite and full validation

**Objective:** The E2E suite deliverable (design, Testing Strategy) — the
only place the container-internal integration can be verified for real —
plus the final full-repo validation pass.

**Guidance:** `tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh`
(discovered only with `--e2e`; spends tokens; needs Docker + auth; assert
prerequisites loudly, no silent skip): build the image, prepare a tiny
fixture repo with `max_*_review_rounds = 1`, run the real SOP scripts,
launch the real container, and assert: the Manager session started from
the entrypoint (logs show streaming output from the first message); the
PDD artifact tree exists under `{project_dir}`; commit messages follow
the R9 grammar; a review round ran and `verdict.py` approved it; the run
export landed at `/home/agent/.vibe/export.json`; and the entrypoint flag
smoke checks both reviews flagged as "Not checked" — `--prompt-file` +
`--agent` in programmatic mode and multi-`--add-dir` composition with the
generated config. Finish with the full gate: `make test`,
`uvx reuse lint`, `validate-skill.py`, and a `make install` smoke into a
temp dir.

**Tests:** The suite is this step's deliverable; its fixture helpers reuse
the hermetic suite's where possible. The final gate is the test.

**Integration:** Verifies Steps 1–7 as one system, closes the design's
testing strategy, and produces the evidence for the final review.

**Demo:** `tests/run.sh --e2e-only` passes end to end against the built
image; all hermetic gates green in the same run.

**Implementation notes:**

- Implemented `tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh` and
  registered it in `tests/README.md` and the REUSE annotation. It is
  discovered only with `--e2e`, and its prerequisites fail loudly with the
  fix: `python3`, `git`, `docker`, `rg`, `timeout`, a reachable Docker daemon,
  and a non-empty `MISTRAL_API_KEY` (with the
  <https://chat.mistral.ai/code/extensions> → Advanced pointer).
- The suite builds the image with the real `build_image.py`, then creates a
  tiny fixture repo (`tracked.txt` plus a two-file `hello.py`/unittest rough
  idea) on branch `e2e/tiny`, with two read-only reference directories. It
  runs the real SOP scripts: `create_project.py`, `scaffold_pdd.py` plus the
  host commit, `gen_container_config.py` with budgets 1/1/1, and
  `launch_container.py`. It extracts the container name from the launcher
  report and waits for the session with a wall-clock bound
  (`E2E_TIMEOUT_SECS`, default 3600).
- Assertions: the image build; the checkout path; the scaffold commit
  message; the run directory and mode-600 `env.txt`; the printed read-only
  paths; the launcher report; the container exit code 0; the entrypoint
  banner (`starting pdd-manager in /workspace`, `2 read-only dirs`); at
  least one streaming JSON line; no CLI parse errors; the container env
  `PDD_RO_PATHS=/ro/dep-one,/ro/dep-two`; both `/ro/*` mounts; the PDD
  artifact tree and the requested code files; design, step, and final review
  files; `verdict.py` parsing every review and shipping at least one; the
  R9 commit grammar (`PDD project setup`, design, design review round 1,
  implementation plan, implementation step 1, code review step 1 round 1,
  final review round 1, summary update); `summary.md`'s `## PR summary`; and
  a valid `{checkout_root}.run/vibe/export.json` recording the Vibe version.
- Secret hygiene: the container's environment dump is filtered to `PDD_*`
  before touching disk, the `env.txt` is removed on exit, and the container
  is kept for inspection by default (`E2E_KEEP_CONTAINER=0` removes it), so
  the test also honors the rough idea's no-`--rm` inspection property. The
  logs, inspect dumps, and checkout stay under
  `.local/autonomous-pdd-e2e/e2e.*/` for inspection; the e2e suite uses its
  own parent because the hermetic suite rebuilds `.local/autonomous-pdd-tests`
  on every run, and a concurrent `make test` must not delete a live session's
  mounts.
- Live-run finding after the tool-policy fix (design-round commit): the e2e
  workflow reached the end and committed every phase, but the fixture's
  single design review was a `fix`, the Manager's design-loop prompt skipped
  the round commit on budget exhaustion, so `PDD design review round 1` was
  never committed and the grammar check failed. The manager prompt and the
  manager agent's SOP now require every design round to commit its review
  file, including one whose budget is exhausted; the open findings still land
  in `summary.md` under `PDD summary update`. This mirrors the per-step
  loops, which already commit `PDD code review step {m} round {n}` after
  every round. The README's review-loop paragraph states the rule; the golden
  files were regenerated. Another supervised live run follows.
- Live-run status: the supervised live run was attempted. The first attempt
  exposed the launcher mount/uid problem fixed under review round 3 below.
  The second attempt got past file access — the prompt was read, the session
  streamed, and the export was written — but the Manager stopped with
  `invalid_model` for `deepseek-v4.1-flash`. A read-only `/v1/models` query
  showed the account's exact ID is `deepseek-v4-1-flash-1017`; the operator
  approved using it with `max`, and the manager/coder presets, the golden
  config, and the preset test were updated. Step 8 remains open until the
  live run passes and the final review completes. The live command is
  `MISTRAL_API_KEY=... make test-e2e` (or `tests/run.sh --e2e-only`); it
  spends model tokens and may use the full timeout.
- Final gate (hermetic): `make test` passes (five suites; the autonomous-pdd
  hermetic suite is 643 checks after the agent-policy assertions replaced the
  per-agent allowlist checks, and the e2e suite is skipped without `--e2e`),
  `validate-skill.py` reports 0 errors and 0 warnings, `uvx reuse lint`
  passes, and a `make install` smoke into
  `/tmp/autonomous-pdd-final-install` ships the complete skill.
- Live-run pass: the supervised e2e run completed with **49 checks, 0
  failures** after the tool-policy and design-round-commit fixes. The Manager
  exited 0, streamed JSON from the entrypoint, produced the design, design
  review round 1, plan, step 1, step review round 1, final review round 1,
  and the closing summary update, and wrote a valid run export with
  `vibe_version`. The commits include `PDD design review round 1` even though
  that round's review was a `fix` with its one-round budget spent, which is
  the behavior the prompt now requires. The run's workspace and container
  stay under `.local/autonomous-pdd-e2e/e2e.*/` and
  `docker ps -a` for inspection. The full gate passed in the same session.
- The design's two "Not checked" entrypoint-flag items are covered by the
  live assertions: the session starts from `--prompt-file` + `--agent` with
  no CLI parse errors, and `PDD_RO_PATHS` composition is checked through the
  banner, the container env, and both `/ro/*` mounts.
- Implications: the next action is the supervised live run; after it passes,
  the Step 8 review can close the implementation and the `## PR summary` is
  available for the final PR.
- Review round 1 (`step-8-review-v1.md`): verdict `fix 1 first`.
  - Finding 1 (Should fix): `docker wait` prints the container's exit code
    and exits 0 itself, so the original `assert_rc 0` only proved the wait
    succeeded. The suite now keeps that assertion for the wait/timeout and
    adds `assert_out_is "0"` for the session's printed exit code, so a
    Manager that dies with exit 2/3 or a timed-out wait fails. The live run
    remains the open condition. See `step-8-review-v1-rebuttal.md`.
- Review round 2 (`step-8-review-v2.md`): Ship for the suite's code; the
  exit-code assertion fix was confirmed, and Step 8 remained open pending
  the live run.
- Review round 3 (`step-8-review-v3.md`): the first supervised live run
  exposed the launcher's mount/uid contract on this host. Must fix applied:
  every bind mount now carries Docker's `:z` option (SELinux relabels the
  sources `container_file_t`; a no-op elsewhere), and `docker run` passes
  `--user <host uid>:<host gid>` so the session can read and write the
  host-owned checkout and run directory and the agents' files stay
  operator-owned. The launcher stub tests now pin `:z` on every mount and
  the `--user` flag; the README documents the host-uid/relabel tradeoff.
  The round-3 fix was **confirmed by the next live run**: the prompt was
  read, the session streamed, and the export was written. That run then
  stopped at the Manager's first model call: the API answered
  `invalid_model` for `deepseek-v4.1-flash`. A read-only `/v1/models` query
  showed the account's exact ID is `deepseek-v4-1-flash-1017`; the operator
  approved using it with `max`, and the manager/coder presets, the golden
  config, and the preset test were updated. Another supervised live run is
  the confirmation for both the launcher fix and the model ID.
- Live-run finding after the model fix (tool approvals): the first fully
  running session wrote the PDD artifacts with the file tools but had many
  `bash` calls denied; `git log`, `ls`, and `cat` ran, while `git show`,
  `git add`, `git commit`, and `python3` asked and were denied headless. The
  generated `config.toml` already carried the global policy
  (`read_file`/`write_file`/`edit` always within the workdir with
  `outside_workdir = "deny"`; `bash` always with the design's denylist;
  `agents_spawn` always), so the denials had another cause. Controlled
  probes against the built image isolated it: Vibe 3.1.5 ignores agent-file
  allow/deny lists, but an agent-level `permission` **is** honored as a
  narrowing override. The agent files set `bash = "ask"` (and the reviewer
  `write_file = "ask"`), which silently disabled those tools in programmatic
  mode; removing the blocks or setting them to `always` made every critical
  command run. The fix: all four agent templates now drop `safety` and every
  `[tools.*]` block, so the generated global `config.toml` is the single
  effective policy and its blame is obvious; each agent's intended shell
  surface stays in its instructions. The probes also confirmed the global
  denylist still denies `rm`, `git push`, and `git commit --amend` while
  allowing `ls`. This narrows the recorded design deviation: the per-agent
  git-commit restriction and the reviewer write allowlist are instructions
  only, because the pinned Vibe cannot enforce per-agent allow/deny lists;
  the container, the global denylist, and the agent instructions are the
  boundary. The hermetic suite now asserts that agent files carry no
  `[tools.*]`/`safety` and parses the generated policy; the golden files
  were regenerated. The E2E export assertion checks `vibe_version` (the
  export's actual key). Another supervised live run follows.

## Post-implementation correction: headless shell expansions

The performance analysis in
[`../performance_analysis.md`](../performance_analysis.md) found one
avoidable headless denial in the live E2E session: the Manager ran the
verdict script as part of a compound command that appended
`echo "exit=$?"`. Vibe cannot determine which files a command containing a
shell variable expansion reads, so it asks for approval; a headless run
denies the whole command. The Manager lost a turn and retried the script
alone.

The fix is prompt-level, not a harness change:

- `harness/vibe/agents/pdd-manager.toml.tpl` — the Shell Rules section now
  forbids shell variable expansions (`$?`, `$VAR`, `$(...)`) and tells the
  Manager to run the verdict script alone and read its exit status from the
  tool result.
- `harness/vibe/manager-prompt.md.tpl` — a new "Shell rules" section carries
  the same constraint in the initial task message.
- The golden files under `tests/skills/autonomous-pdd/fixtures/golden-run/`
  were updated, and the hermetic suite asserts both constraints (646
  checks).

The rest of the performance report is expected behavior, not a defect. The
skill is designed for complex changes: a full design, bounded review loops,
and a final review are the point, and the advanced reviewer's
`thinking = "max"` generations dominate the wall clock. The E2E fixture is a
one-function program, so it pays the fixed ceremony cost without the benefit
of a large change. The Manager's own orchestration turns and the occasional
API 503 retry are likewise accepted costs; the report records them so a
future optimization has a baseline, not because they need fixing.

## Post-implementation correction: DEBUG logging

The performance analysis added `log_level = "DEBUG"` to
`harness/vibe/config.toml.tpl` (the generated `config.toml`) so the session
log captures retries and warnings. The key was validated against the pinned
CLI: `vibe config schema` (Vibe 3.1.5) lists `log_level` as a top-level
string property (`anyOf: string/null`, default `null`), so the key is
recognized and `DEBUG` is schema-valid. The hermetic suite pins the rendered
line; a live session with the new key remains the E2E confirmation.
