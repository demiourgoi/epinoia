# Detailed Design — `autonomous-pdd` agent skill

<!-- Standalone document: readable without the other PDD project files.
     Consolidates rough-idea.md and idea-honing.md (Questions 1–9), informed
     by research/*.md. -->

## Overview

`autonomous-pdd` is a distributable agent skill (installed at
`skills/autonomous-pdd/` in this repo) that runs the Prompt-Driven
Development (PDD) process **fully unattended** on a target repository and
branch. A human-facing top-level agent (Zed, opencode, vibe, or any agent
with shell + file tools) loads the skill and executes a short, **supervised**
SOP: it clones the target repo, scaffolds the PDD project, verifies the
Docker image, and launches a Docker container. Inside the container, a
**Manager** agent session (Mistral Vibe CLI, programmatic mode, no human
present) orchestrates **Architect**, **Reviewer**, and **Coder** subagents
through the PDD phases with bounded review loops, committing artifacts and
code as it goes, and ends by writing a PR summary. A human then pushes the
branch and opens the PR.

Key properties:

- **Trust boundary**: remote git access, credentials, and the clone happen
  on the host under human supervision; inside the container git is
  local-only (`push`, branch creation, and remote operations denylisted).
- **Reproducible toolkit**: the Docker image bakes the three base skills and
  pinned harness CLIs; only per-run configuration and the project checkout
  are mounted.
- **Host-agnostic SOP**: deterministic logic lives in `scripts/`; the
  harness-specific surface is isolated in `harness/vibe/` templates and the
  generated container config.
- **Artifact integrity**: all PDD artifacts use worktree-relative paths, so
  they read identically inside the container and on the host.

## Detailed Requirements

Consolidated from `idea-honing.md` (question numbers in brackets).

### R1 — Scope and deliverables

- A new distributable skill at `skills/autonomous-pdd/`, authored per the
  `agent-sop-author` conventions (SOP prompt structure: parameters,
  numbered steps, RFC 2119 constraints; SKILL.md under 500 lines;
  deterministic logic in `scripts/`).
- It reproduces the process of `skills/pdd` but **unattended**: every "ask
  the user" step of the base skill is replaced by agent judgment and
  research, per the unattended prompt template in the rough idea.
- Deliverables inside the skill directory:
  - `SKILL.md` — the SOP.
  - `README.md` — terse user manual: what it is, how to use it, how it works
    (Q6).
  - `scripts/` — `setup.sh`, `build-image.sh`, and SOP helper scripts (R4).
  - `assets/Dockerfile` — the image recipe (R5).
  - `harness/vibe/` — harness-specific templates (agent files, config,
    Manager prompt) (R7).
  - `references/references.md` — links to the Docker CLI reference
    (https://docs.docker.com/reference/cli/docker.md) and the Vibe docs
    (https://docs.mistral.ai/llms/vibe/code/llms.txt).
- No `assets/Makefile` (Q6). New files carry REUSE annotations; the skill
  is listed in the root `Makefile` `SKILLS` variable; a hermetic test suite
  is added under `tests/`.

### R2 — SOP parameters

| Parameter | Default | Meaning |
| --- | --- | --- |
| `project_git_repo` | git repo containing the current directory | Local path to the target repository |
| `rough_idea_path` | (required) | Path to the rough idea markdown file |
| `project_git_branch` | (required in practice; new or existing branch name) | Branch to check out; also used as the PDD `project_name` |
| `harness` | `"vibe"` | Target agent CLI harness; only `"vibe"` supported, extensible by design |
| `max_design_review_rounds` | `5` | Max design review rounds |
| `max_impl_step_review_rounds` | `5` | Max code review rounds per implementation step |
| `max_final_review_rounds` | `3` | Max final review rounds |
| `worktree_root` | `../{repo}-worktrees/{branch}` (sibling of the repo) | Root directory for the project checkout (Q2) |
| `untracked_include` | empty | Comma-separated gitignored paths to also copy from the repo working copy (e.g. `.local/`) (Q2) |
| `untracked_exclude` | empty | Comma-separated untracked paths to exclude from copying (Q2) |
| `read_only_mount_paths` | empty | Comma-separated host paths to mount read-only in the container (e.g. dependency repos) |
| `tools_mount_paths` | empty | Comma-separated extra tool-config host paths to mount read-only (Q5) |
| `git_user_name`, `git_user_email` | empty | Git identity fallback when `~/.gitconfig` is absent (Q5) |

### R3 — SOP steps (host-side, supervised)

1. **Project checkout (not a git worktree)** (Q8): create the local clone
   `{worktree_root}` from `project_git_repo` if it does not exist, with
   `project_git_branch` checked out (`git clone --local <repo> <root>` +
   `git checkout -b` if the branch is new). `git clone` / `gh repo clone`
   runs on the host under human approval; if the parameter is a remote URL,
   credentials are handled by the supervised host session. Submodules via
   `--recurse-submodules` in the same step.
   - **Fail fast** if tracked files in the source working copy have
     uncommitted modifications: abort and ask the operator to commit or
     stash first (Q3).
   - Copy untracked-but-not-gitignored files from the repo working copy
     into the checkout (`git ls-files --others --exclude-standard`),
     honoring `untracked_include` (add to the copy set) and
     `untracked_exclude` (remove) (Q2).
2. **PDD project scaffold**: as specified by `skills/pdd/SKILL.md` step 1,
   extended with:
   - create `{project_dir}/summary.md` containing a `## Project parameters`
     section listing all SOP parameters and their values at the start;
   - `{project_dir}` = `/workspace/.agents/planning/{project_git_branch}`
     inside the container, i.e. `.agents/planning/{branch}` relative to
     the checkout root (the PDD `project_dir` default with
     `project_name = {branch}`).
   - Commit everything with message
     `PDD project setup for {project_git_branch}`. This initial commit is
     made on the host by the top-level agent (supervised).
3. **Container launch**: verify the image exists (`docker image inspect`);
   **fail fast** if missing with the exact command to run
   (`setup.sh` at its absolute path) (Q6). Then generate the per-run
   container config and agent files (R6), and launch the container (R5).
4. **Report**: print the container name and the commands to follow logs
   (`docker logs -f <name>`) and open a shell (`docker exec -it <name>
   bash`), and where the PR summary will appear.

### R4 — Setup and image build scripts

- `scripts/setup.sh [-g] [-harness <harness>] [TARGET_DIR]` — installs all
  required files: the skill into the project's `.agents/skills/`
  (or `~/.agents/skills/` with `-g`), and the harness-specific agent
  configuration (for `vibe`: project `.vibe/` or user-level `~/.vibe/`).
  `-harness vibe` is the only supported value today; any other value fails
  with an explicit error. The script calls `build-image.sh`.
- `scripts/build-image.sh` — builds the Docker image (separate script so
  the image can be rebuilt/updated quickly without a full setup run) (Q6).
  Build context `skills/`, dockerfile
  `-f skills/autonomous-pdd/assets/Dockerfile` (the context must include
  the sibling skill trees, which the Dockerfile `COPY`s) (Q6).

### R5 — Docker image and container

- Base image: `debian:bookworm-slim` (glibc; alpine/musl breaks sdkman/Java
  and Node tooling). Fixed non-root user `agent` (home `/home/agent`).
- Preinstalled in the image: `uv`, Mistral Vibe CLI (pinned version), `opencode`,
  `sdkman`, `nvm` + LTS Node, plus `git`, `curl`, `bash`, `ca-certificates`,
  `unzip`, `zip`, `procps`, `ripgrep`.
- The image bakes the **three base skills** — `pdd`, `ponytail-review`,
  `codebase-summary` — at `/opt/skills/` (read-only). `ponytail-review-pdd`
  is deliberately **not** baked (agents must not have it).
- Container launch:
  - Name `{project_git_branch}`, suffix `-1`, `-2`, … if taken.
  - `docker run -d -it` (no `--rm`; optionally `--init`).
  - The Manager session runs in **programmatic mode** with
    `--output streaming` so `docker logs` is readable progress (not TUI
    escape codes).
  - Env: `-e MISTRAL_API_KEY` forwarded from the host (**fail fast** when
    unset), plus the R6 env vars.
- Mounts (fixed internal paths; the variable external side binds at run
  time) (Q7):
  - `{worktree_root}` → `/workspace` (**read-write**).
  - Each `read_only_mount_paths` entry → `/ro/{basename}` (**read-only**;
    basename collisions get `_2`, `_3`, … suffixes).
  - Default tool configs (**read-only**, missing paths silently skipped):
    `~/.npmrc`, `~/.gitconfig`, `~/.cargo/`, `~/.sdkmanrc`-style dotfiles
    as applicable; plus `tools_mount_paths` entries (Q5).
  - **Read-write exception list (hardcoded in the skill)**: `~/.m2` →
    `/home/agent/.m2` — Maven writes its dependency cache there; a
    read-only mount would break builds (Q5).
  - Generated per-run vibe home → `/home/agent/.vibe` (**read-write**: the
    session needs to write session logs and trusted-folder state).
- `~/.gitconfig` mounted read-only when present; otherwise
  `git_user_name`/`git_user_email` parameters set via `-e GIT_AUTHOR_NAME`,
  `-e GIT_AUTHOR_EMAIL`, `-e GIT_COMMITTER_*` (Q5).

### R6 — Generated per-run container configuration

- A generated `config.toml` mounted at `/home/agent/.vibe/config.toml`:
  - `[[models]]` presets on the `mistral` provider with aliases
    `architect`, `reviewer-advanced`, `reviewer-basic`, `coder`, `manager`
    (GLM 5.3 = `zai-glm-5-3` precedent; Mistral Large 4; DeepSeek v4.1
    Flash), each with its thinking level (R8).
  - `skill_paths = ["/opt/skills"]` (baked skills).
  - `max_subagents` / `max_concurrent_subagents` sized for the topology.
- Generated agent files (`.vibe/agents/*.toml`), one per role (R8), with
  **explicit allow/deny lists** — never `--yolo`/auto-approve (Q6):
  - denylisted for everyone: `git push`, branch creation, and remote
    operations (`git fetch`, `git pull`, `git remote`, `git clone`), plus
    destructive shell commands;
  - read-only git (`status`, `log`, `diff`, `show`, `blame`, `ls-files`,
    `rev-parse`) allowed for all; only the **Manager** allows `git commit`
    and `git add`;
  - file tools (`read_file`, `write_file`, `edit`) allowed within
    `/workspace` (`outside_workdir = "deny"` for the read-only mounts);
  - the no-grep-tool workaround from `.vibe/agents/ponytail-reviewer.toml`
    is copied into every agent's instructions: `rg` via bash for content
    search, `read_file` with offset/limit for line ranges, `sed`/`awk`
    denylisted.
- Env var contract (set via `docker run -e`, referenced by all agent
  prompts) (Q7):

| Env var | Fixed value | Meaning |
| --- | --- | --- |
| `PDD_PROJECT_DIR` | `/workspace/.agents/planning/{branch}` | PDD project directory |
| `PDD_WORKTREE` | `/workspace` | Project checkout root (cwd of the session) |
| `PDD_BRANCH` | `{branch}` | Branch name |
| `PDD_RO_PATHS` | `/ro/{name},…` | Read-only reference mounts |
| `PDD_MAX_*_ROUNDS` | values of the three round parameters | Review budgets |

### R7 — Agents and their tasks (inside the container)

All agents: instructions begin with the basic context (read
`$PDD_PROJECT_DIR/summary.md` and the PDD skill; mount list with
read-only/read-write flags) and the unattended clause ("You must complete
this task fully unattended… research to figure out the answer, use your
best judgement"). Inter-agent communication is via **artifacts on disk**;
subagents return minimal text. Agent instructions stay harness-specific
templates in `harness/vibe/` (not abstracted into skills) (rough idea).

| Agent | `agent_type` | Model (alias) | Thinking | Tasks |
| --- | --- | --- | --- | --- |
| Manager | `agent` | DeepSeek v4.1 Flash (`manager`) | max | Orchestrate the whole workflow (below); the only agent with `git commit`; commits every phase/round/step |
| Architect | `subagent` | Mistral Large 4 (`architect`) | high | Codebase summary (create/refresh via `codebase-summary` skill; monorepos: read the right ones); interleave requirements clarification and research autonomously; produce the design; address design reviews with rebuttals; write implementation plan + summary phases after design approval |
| Reviewer | `subagent` | GLM 5.3 (`reviewer-advanced`) — Mistral Large 4 (`reviewer-basic`) for basic code-review rounds | max | Review design (design + rough-idea compliance + idea-honing consistency), implementation steps (plan compliance), and final review, via the `ponytail-review` skill; take rebuttals into account |
| Coder | `subagent` | DeepSeek v4.1 Flash (`coder`) | max | Implement plan steps; address code reviews with fixes + rebuttals; address final reviews |

Reviewer instance variants (basic vs advanced) are two generated agent
files from the same template with different `active_model` and description
(naming: `pdd-reviewer-basic`, `pdd-reviewer-advanced`).

### R8 — Manager workflow (review loops)

```mermaid
flowchart TD
    S([Start]) --> A1[Architect:<br>codebase summary, idea honing,<br>research, detailed design]
    A1 --> DR1[Reviewer advanced:<br>design review round 1]
    DR1 --> DA{Verdict: Ship?}
    DA -- no --> AR[Architect: rebuttal + revise design]
    AR -- round < max_design_review_rounds --> DR1
    AR -- budget exhausted --> IP
    DA -- yes --> IP[Architect: implementation plan<br>+ append summary phases]
    IP --> ST1[For each implementation step m]
    ST1 --> C1[Coder: implement step m]
    C1 --> BR[Reviewer basic:<br>code review round]
    BR --> BAV{Ship?}
    BAV -- no, budget left --> CF[Coder: fixes + rebuttal]
    CF --> BR
    BAV -- ship or budget exhausted --> AR2[Reviewer advanced:<br>code review round]
    AR2 --> AAV{Ship?}
    AAV -- no, budget left --> CF2[Coder: fixes + rebuttal]
    CF2 --> AR2
    AAV -- ship or budget exhausted --> NXT{More steps?}
    NXT -- yes --> ST1
    NXT -- no --> FR[Final review rounds:<br>advanced reviewer vs Coder]
    FR --> FRD{Ship?}
    FRD -- no, rounds < max_final_review_rounds --> CFX[Coder: fixes + rebuttal]
    CFX --> FR
    FRD -- ship or budget exhausted --> CS[Manager: update codebase summary<br>via codebase-summary skill]
    CS --> PRS[Manager: append '## PR summary'<br>to summary.md, per repo PR conventions]
    PRS --> E([End: human pushes branch,<br>opens PR])
```

Loop semantics (Q4):

- A **round** = one review plus the corresponding rebuttal/fixes.
- **Early stop**: each loop ends as soon as the Reviewer's verdict is an
  approval ("ship it"); otherwise it runs at most the configured rounds.
- **Per-step code reviews are sequential**: the basic reviewer completes
  all of its rounds (ship it or budget exhausted) before the advanced
  reviewer starts; the step's loop ends when **both** have approved or
  exhausted their budgets. Budget split: `floor(n/2)` basic rounds,
  `n - floor(n/2)` advanced rounds (n = `max_impl_step_review_rounds`).
- Approval detection is **deterministic**: a baked helper script
  (`/opt/skills/...` sibling `bin/verdict.sh`, part of the skill's
  `scripts/` copied into the image) parses the review file for the
  `ponytail-review` verdict line (`Verdict: Ship.` and variants without
  numbered fixes). The Manager must use it rather than eyeballing prose.
- When a budget is exhausted without approval, the Manager proceeds to the
  next phase and records the open findings in `summary.md` (never blocks
  forever; never silently drops findings).

### R9 — Artifact conventions

- PDD artifacts follow the base skill's layout under `{project_dir}`
  (`rough-idea.md`, `idea-honing.md`, `research/`, `design/`,
  `implementation/`, plus `summary.md` created at scaffold time).
- **The latest version of every artifact has the canonical name**; older
  versions carry a version qualifier. When an artifact is revised, the
  current file is first moved to its `-v{J}` name (J = 1, 2, … in revision
  order): `design/detailed-design.md` → `design/detailed-design-v1.md`, etc.
- Reviews (written by the Reviewer) and rebuttals (written by the reviewed
  agent) are named per round, never overwritten:
  - Design: `design/detailed-design-review-v{n}.md`,
    `design/detailed-design-review-v{n}-rebuttal.md`
  - Code, step m: `implementation/step-{m}-review-v{n}.md`,
    `implementation/step-{m}-review-v{n}-rebuttal.md`
  - Final: `summary-review-v{n}.md`, `summary-review-v{n}-rebuttal.md`
- **Artifact-path rule** (Q7): all artifacts use worktree-relative paths;
  absolute paths appear only in runtime config and env vars.
- Commits: the Manager commits every new or modified file at each phase,
  review round, and implementation step — **irrespective of repo
  `.gitignore` files** (PDD artifacts are always committed, e.g. with
  `git add -f` for ignored paths). Commit messages map 1:1 to phases:
  `PDD project setup for {branch}` (host), `PDD design for {branch}`,
  `PDD design review round {n}`, `PDD implementation plan for {branch}`,
  `PDD implementation step {m}`, `PDD code review step {m} round {n}`,
  `PDD final review round {n}`, `PDD summary update`.
- The flow ends with a `## PR summary` section appended to `summary.md`
  (following any repo PR template); **a human pushes the branch and opens
  the PR** (Q1).

## Architecture Overview

```mermaid
graph TB
    subgraph HOST[Host — supervised]
        HU[Human operator]
        ZA[Top-level agent<br>Zed / opencode / vibe]
        SOP[autonomous-pdd SOP<br>SKILL.md + scripts/]
        GR[(project_git_repo<br>local clone source)]
    end
    subgraph DOCKER[Docker container — unattended]
        subgraph VIBE[vibe CLI programmatic mode]
            M[Manager agent<br>only git commit access]
            M -->|delegates| AR[Architect subagent]
            M -->|delegates| RV[Reviewer subagents<br>basic + advanced]
            M -->|delegates| CO[Coder subagent]
        end
        OPT[(/opt/skills<br>baked: pdd, ponytail-review,<br>codebase-summary)]
        CFG[(/home/agent/.vibe<br>generated config + agents)]
    end
    WT[(/workspace<br>clone of project_git_repo<br>rw mount = worktree_root)]
    RO[(/ro/*<br>read-only reference mounts)]
    HU -->|approves shell| ZA
    ZA --- SOP
    SOP -->|git clone| GR
    GR --> WT
    SOP -->|docker run| DOCKER
    WT --> DOCKER
    RO --> DOCKER
    OPT --> VIBE
    CFG --> VIBE
    M -->|artifacts + commits| WT
    WT -->|PR summary| HU
```

**Data flow**: all durable state lives in `/workspace` (the PDD project
directory, code, reviews, rebuttals, commits). Subagents communicate through
these on-disk artifacts and return only minimal text to the Manager, so the
Manager's context stays small and every intermediate result is inspectable
by the human after the run.

## Components and Interfaces

### Skill directory layout

```
skills/autonomous-pdd/
├── SKILL.md                    # SOP: parameters, steps, RFC 2119 constraints
├── README.md                   # user manual (Q6)
├── scripts/
│   ├── setup.sh                # -g / -harness vibe; installs files; calls build-image.sh
│   ├── build-image.sh          # docker build -f assets/Dockerfile (context: skills/)
│   ├── create-project.sh       # SOP step 1: clone + untracked copy + fail-fast checks
│   ├── scaffold-pdd.sh         # SOP step 2: PDD dirs + summary.md + parameters section
│   ├── gen-container-config.sh # SOP step 3a: vibe config + agent files from harness/vibe templates
│   ├── launch-container.sh    # SOP step 3b: image check (fail fast) + docker run + report
│   └── verdict.sh              # deterministic 'Verdict: Ship' parser (also baked into image)
├── assets/
│   └── Dockerfile              # debian:bookworm-slim base, pinned tools, baked skills
├── harness/
│   └── vibe/
│       ├── agents/             # .toml templates: manager, architect, reviewer-*, coder
│       ├── config.toml.tpl     # models, skill_paths, subagent limits
│       └── manager-prompt.md.tpl  # workflow prompt incl. the mermaid diagram
└── references/
    └── references.md           # docker + vibe doc links
```

Extensibility: a future harness adds `harness/<name>/` with equivalent
templates; `setup.sh -harness` validates and selects; SOP scripts branch on
`harness` only in `gen-container-config.sh` and `launch-container.sh`.

### Script contracts

All scripts: bash, `set -euo pipefail`, stdout carries the result, errors
and hints go to stderr, non-zero exit on failure (mirrors the repo's
stdout/stderr discipline from `run-review.sh`).

| Script | Inputs | Outputs / effects |
| --- | --- | --- |
| `create-project.sh` | params R2 | creates `{worktree_root}` clone + branch; copies untracked files; exits 2 with a stash/commit hint on dirty tracked files |
| `scaffold-pdd.sh` | `{worktree_root}`, `branch`, `rough_idea_path` | creates `{project_dir}` tree, copies rough idea, writes `summary.md` with `## Project parameters`; prints the initial commit message (commit performed by host agent) |
| `gen-container-config.sh` | params R2 | writes the generated config + agent files to a run directory; prints the env-var table for `docker run` |
| `launch-container.sh` | params R2 | verifies image (exit 3 with setup instructions if missing), computes container name with `-1`/`-2` suffix, builds the `docker run` invocation, starts it detached, prints follow-along commands |
| `verdict.sh` | path to a review file | exit 0 + `ship` on approval, exit 0 + `fix` otherwise; exit 1 on missing/unparseable verdict |
| `setup.sh` / `build-image.sh` | `-g`, `-harness`, TARGET | install files; build + tag the image (`autonomous-pdd:v{version}`, plus `:latest`) |

## Data Models

### PDD project directory (inside `/workspace/.agents/planning/{branch}`)

```
summary.md                      # parameters section; appended by Architect, Manager
rough-idea.md                   # copy of rough_idea_path content
idea-honing.md                  # Architect's autonomous clarification log
research/*.md
design/detailed-design.md       # latest; -v{J} for older revisions
design/detailed-design-review-v{n}.md[-rebuttal]
implementation/plan.md          # latest; -v{J} for older revisions
implementation/step-{m}-review-v{n}.md[-rebuttal]
summary-review-v{n}.md[-rebuttal]
```

### Env-var contract — see R6 table.

### Verdict grammar (parsed by `verdict.sh`)

- Approval: final verdict line starting `Verdict: Ship` (case-insensitive,
  no trailing numbered fixes).
- Otherwise: `fix` (the Manager records open findings).

### Commit message grammar

`PDD {phase}[ {detail}] for {branch}` — enumerated in R9.

## Error Handling

| Condition | Behavior |
| --- | --- |
| Dirty tracked files in source repo (Q3) | Exit 2, tell operator to commit or stash |
| Rough idea path missing / not a file | Exit 2 before any side effect |
| Image missing (Q6) | Exit 3, print absolute-path `setup.sh` command |
| `docker` or `rg` missing | Exit 3 at SOP start |
| `MISTRAL_API_KEY` unset on host | Exit 3 before `docker run` |
| Container name taken | Suffix `-1`, `-2`, … |
| Mount path in `read_only_mount_paths` missing | Fail fast with the offending path (explicit beats silent for data the agents need); `tools_mount_paths` and defaults skip missing paths silently |
| Review budget exhausted without approval | Proceed; record open findings in `summary.md` |
| Manager session exit code 2/3 (API/runtime failure, limit reached) | Container persists; SOP report tells the operator how to inspect (`docker exec`), and the README documents manual resume |
| Subagent returns nothing usable | Manager retries once, then records the failure in `summary.md` and proceeds if the phase allows, otherwise stops cleanly |

## Testing Strategy

- **Skill validation**: `.agents/skills/agent-sop-author/validate-skill.py
  skills/autonomous-pdd` must pass after every change (repo convention).
- **Hermetic suite** `tests/test-autonomous-pdd.sh` (discovered by
  `make test`), using fixture git repos under a temp dir and a stubbed
  `docker` binary:
  - `create-project.sh`: clean clone; new branch; dirty tracked files
    (exit 2); untracked copy with include/exclude.
  - `scaffold-pdd.sh`: tree layout; `## Project parameters` content.
  - `gen-container-config.sh`: golden-file check of generated `config.toml`
    and agent files; denylists present for every agent; only Manager has
    `git commit`.
  - `launch-container.sh`: image-missing fail fast (exit 3 + hint);
    name suffixing; `docker run` argument construction (mounts rw/ro flags,
    env vars).
  - `verdict.sh`: ship/fix/missing-verdict cases.
  - `setup.sh`: local/global targets with a temp TARGET; `-harness` unknown
    value error.
- **E2E suite** `tests/test-e2e-autonomous-pdd.sh` (runs only with
  `--e2e`, spends tokens, needs docker + auth): builds the image, runs a
  minimal Manager session against a tiny fixture repo with
  `max_*_review_rounds = 1`, and asserts the artifact tree + verdict flow.
- **Compliance**: REUSE annotations for all new files; `uvx reuse lint`
  passes; the skill is added to the root `Makefile` `SKILLS` list (install
  fails loudly otherwise).

## Appendices

### A. Technology choices

| Choice | Alternatives | Rationale |
| --- | --- | --- |
| `debian:bookworm-slim` base | alpine, ubuntu | glibc required by sdkman/Java/Node tooling; small and boring (research/docker.md) |
| Manager in programmatic mode, `--output streaming` | interactive TUI in container, `--output text` | no approval prompts possible; readable `docker logs` progress (research/vibe-cli.md) |
| Explicit allow/deny lists (Q6) | `--yolo`/auto-approve | repo convention; keeps `git push`/branch-creation denylisted; least privilege |
| Plain local clone (Q8) | git worktree with mirrored layout (a) / same host paths (c) | trivial git plumbing inside the container, fixed `/workspace` mount; branch only exists in the clone until the human pushes — acceptable since agents never push |
| Baked skills + pinned harness in image (Q6) | runtime mounts of host skills | reproducibility and host independence; image rebuild is a deliberate, supervised step |
| `env`-driven fixed paths (Q7) | per-run host-path mirroring | generated config stays nearly templatable; artifacts protected by the worktree-relative-path rule |
| One skill, `harness/<name>/` subtree (R1) | separate per-harness skills | the rough idea forbids abstracting agent instructions (harness-dependent); a directory boundary is the smallest extension point |

### B. Research findings summary

- Vibe subagents are delegation-only, text-returning, never wider than the
  parent session's permissions → the Manager session carries the union of
  permissions; subagent files narrow them (research/vibe-cli.md).
- `ponytail-review` ends with a machine-parseable `Verdict:` line → the
  approval signal (research/existing-skills.md).
- Vibe has no `grep` tool; the `rg` + `read_file` offset/limit workaround
  from `.vibe/agents/ponytail-reviewer.toml` is reused in all agent
  templates (research/vibe-cli.md, research/existing-skills.md).
- `MISTRAL_API_KEY` must be forwarded into the container (no keyring/wizard
  there) (research/vibe-cli.md).
- Git worktree pointers are absolute and commits write into the main
  repo's `.git` → worktrees don't survive fixed-path container mounts;
  clone chosen (research/docker.md, Q8).

### C. Alternative approaches considered

- **Mount host harness dirs read-only at run time** (original rough idea):
  rejected in favor of baking into the image (Q6) — reproducibility,
  fewer launch-time failure modes.
- **`assets/Makefile` install target** (proposed mid-honing): dropped — the
  setup script plus separate `build-image.sh` is one implementation and
  one entry point (Q6).
- **Manager opens the PR via `gh`** — rejected: agents never push; the flow
  ends at the PR summary (Q1).
- **`git worktree`** — replaced by a local clone for container
  compatibility (Q8).
- **Shared/rehardlinked clones** to save disk: `--shared` uses absolute
  alternates paths (same container-mount breakage) and `--local` hardlinks
  don't cross the mount boundary sanely; a full clone is the robust choice.

### D. Constraints and limitations

- Only the `vibe` harness is implemented; the harness parameter and
  `harness/` subtree are the extension points.
- Model aliases assume the Mistral provider serves GLM 5.3 and
  DeepSeek v4.1 Flash (repo precedent: `zai-glm-5-3`); other providers
  require editing the `config.toml.tpl`.
- The container needs the Docker daemon socket access implied by
  `docker run` from the host (standard local Docker; no remote/podman
  support claimed).
- Human cost: one supervised SOP run (approvals for clone + docker), then
  an unattended session; token spend is bounded by `--max-turns` on the
  Manager session and the review round budgets.
