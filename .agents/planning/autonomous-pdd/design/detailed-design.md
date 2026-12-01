# Detailed Design — `autonomous-pdd` agent skill

<!-- Standalone document: readable without the other PDD project files. -->

## Post-approval corrections

<!-- Added after approval; the reviewed text below is preserved unchanged
     (the no-in-place-revision rule). Where it contradicts this section,
     this section and the shipped artifacts win. -->

- **API-key boundary (R5, Appendix A).** The mode-600 `--env-file` is
  unmounted, so `MISTRAL_API_KEY` is never a *file* inside the container and
  never appears in the live-mounted checkout. It is still a container
  process environment variable (Vibe must read it to call the API): it is
  visible in `docker inspect .Config.Env` to anyone with Docker access and
  readable from `/proc/self/environ` by a shell command inside the
  container. Agent instructions keep it out of commits; they are not a
  cryptographic boundary. The R5 bullet and the Appendix A `--env-file` row
  below overstate this; the README's "API key boundary" section and the
  plan's Step 6 notes carry the corrected wording.
- **Permission model (R6).** The effective tool policy is the single global
  `[tools.*]` block in the generated `config.toml`. Vibe 3.1.5 ignores
  agent-file allow/deny lists, and an agent-level `permission` can only
  narrow the session's (a narrowing such as `bash = "ask"` is silently
  denied in programmatic mode). The shipped agent templates therefore carry
  no per-agent tool blocks: "only the Manager commits" and the reviewer
  write constraint are instructions, enforced by the global denylist, the
  container boundary, and the prompts — not by per-agent allowlists. The R6
  "Generated agent files" and "Union rule" bullets below describe the
  pre-implementation model; the README's "Agents" section and the plan's
  Step 8 notes carry the corrected model.
- **Script language (R1, R4–R6, "Script contracts").** The deterministic
  scripts are Python 3 (standard library only), not bash; the `.sh` names in
  the layout and requirement sections are historical. The plan's "Language
  correction" section carries the name mapping and rationale.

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
- **Reproducible toolkit**: the Docker image bakes the three base skills
  and the harness CLIs — Vibe pinned via a Dockerfile `ARG`, the rest
  frozen per image by immutability; only per-run configuration and the
  project checkout are mounted.
- **Host-agnostic SOP**: deterministic logic lives in `scripts/`; the
  harness-specific surface is isolated in `harness/vibe/` templates and the
  generated container config.
- **Artifact integrity**: all PDD artifacts use checkout-relative paths, so
  they read identically inside the container and on the host.
- **Live host access**: the project checkout is a plain host directory
  bind-mounted read-write into the container, so the operator can read (and,
  once the run ends, edit) all agent work from outside the container at any
  time; the branch is pushed from the host.

## Detailed Requirements

Consolidated from the rough idea and the nine clarification rounds.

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
    (image, agents, review loops, the two scripts). It states that the
    `max_*_review_rounds` parameters govern every loop (the prompt
    template's "at most 3 review rounds" is an example, not a default),
    documents manual resume (re-run `launch-container.sh` only — SOP
    steps 3–4 — with the same parameters), and carries a **How-to**
    section whose "Updating the Vibe CLI" subsection spells out the
    procedure: bump `VIBE_VERSION` in `assets/Dockerfile`, run
    `build-image.sh` (cached, fast rebuild), run the E2E smoke suite
    against the new image before trusting it, and commit the bump.
  - `scripts/` — `setup.sh`, `build-image.sh`, and SOP helper scripts (R4).
  - `assets/Dockerfile` — the image recipe (R5).
  - `harness/vibe/` — harness-specific templates (agent files, config,
    Manager prompt) (R7).
  - `references/references.md` — links to the Docker CLI reference
    (https://docs.docker.com/reference/cli/docker.md) and the Vibe docs
    (https://docs.mistral.ai/llms/vibe/code/llms.txt).
- No `assets/Makefile`. New files carry REUSE annotations; the skill is
  listed in the root `Makefile` `SKILLS` variable; a hermetic test suite is
  added under `tests/`.

### R2 — SOP parameters

| Parameter | Default | Meaning |
| --- | --- | --- |
| `project_git_repo` | git repo containing the current directory | Local path to the target repository |
| `rough_idea_path` | — | Path to the rough idea markdown file (required) |
| `project_git_branch` | — | Branch to check out; also used as the PDD `project_name` (required in practice; new or existing branch name) |
| `harness` | `"vibe"` | Target agent CLI harness; only `"vibe"` supported, extensible by design |
| `max_design_review_rounds` | `5` | Max design review rounds |
| `max_impl_step_review_rounds` | `5` | Max code review rounds per implementation step |
| `max_final_review_rounds` | `3` | Max final review rounds |
| `checkout_root` | `../{repo}-checkouts/{branch}` (sibling of the repo) | Root directory for the project checkout (the local clone) |
| `untracked_include` | empty | Comma-separated gitignored paths to also copy from the repo working copy (e.g. `.local/`) |
| `untracked_exclude` | empty | Comma-separated untracked paths to exclude from copying |
| `read_only_mount_paths` | empty | Comma-separated host paths to mount read-only in the container (e.g. dependency repos) |
| `tools_mount_paths` | empty | Comma-separated extra tool-config host paths to mount read-only |
| `git_user_name`, `git_user_email` | empty | Git identity fallback when the clone has no resolvable identity (R3 step 1) |

The three `max_*_review_rounds` parameters govern every review loop and
their values are passed to the agents via env vars (R6); the round counts
in the unattended prompt template are examples, not defaults.

### R3 — SOP steps (host-side, supervised)

1. **Project checkout (not a git worktree)**: create the local clone
   `{checkout_root}` from `project_git_repo` if it does not exist, with
   `project_git_branch` checked out (`git clone --no-local <repo> <root>` +
   `git checkout -b` if the branch is new). `--no-local` forces a real file
   copy; the default local clone's hardlinks do not cross the container
   mount boundary sanely. `git clone` / `gh repo clone` runs on the host
   under human approval; if the parameter is a remote URL, credentials are
   handled by the supervised host session. Submodules via
   `--recurse-submodules` in the same step.
   - **Existing `{checkout_root}`**: if the directory already exists, it
     MUST be a git repository on `{project_git_branch}` with a clean
     working tree — otherwise the step fails fast (exit 2) with a hint.
     This keeps parameter drift loud instead of silently committing to
     the wrong branch. The hint distinguishes the dirty case: when
     `{checkout_root}.run/` exists this is likely an **interrupted
     run** — resume by re-running `launch-container.sh` only (R8
     "Resume"), which does not re-run this step; otherwise commit or
     stash first.
   - **Fail fast** if tracked files in the source working copy have
     uncommitted modifications: abort and ask the operator to commit or
     stash first.
   - Copy untracked-but-not-gitignored files from the repo working copy
     into the checkout (`git ls-files --others --exclude-standard`),
     honoring `untracked_include` (add to the copy set) and
     `untracked_exclude` (remove).
   - **Git identity resolution**: after the clone, run
     `git config user.name` / `git config user.email` in `{checkout_root}`.
     If either is empty, the `git_user_name` / `git_user_email` parameters
     MUST be set; their values are passed into the container as
     `GIT_AUTHOR_*` / `GIT_COMMITTER_*` env vars — regardless of whether a
     `~/.gitconfig` exists (a present file may still lack identity). If
     neither the effective config nor the parameters yield an identity,
     fail fast (exit 3): the Manager's first `git commit` would otherwise
     die mid-run with nobody inside the container to fix it.
2. **PDD project scaffold**: as specified by `skills/pdd/SKILL.md` step 1,
   extended with:
   - create `{project_dir}/summary.md` containing a `## Project parameters`
     section listing all SOP parameters and their values at the start;
   - `{project_dir}` = `/workspace/.agents/planning/{project_git_branch}`
     inside the container, i.e. `.agents/planning/{branch}` relative to
     the checkout root (the PDD `project_dir` default with
     `project_name = {branch}`).
   - Note: a branch containing `/` (e.g. `feature/login`) yields a nested
     `{project_dir}` (`.agents/planning/feature/login`); parent
     directories are created recursively — harmless, and unrelated to
     container-name sanitization (R5).
   - Commit everything with message
     `PDD project setup for {project_git_branch}`. This initial commit is
     made on the host by the top-level agent (supervised).
3. **Container launch**: verify the image exists (`docker image inspect`);
   **fail fast** if missing with the exact command to run
   (`setup.sh` at its absolute path). Then generate the per-run container
   config and agent files (R6), and launch the container (R5). The
   container's baked entrypoint starts the Manager session automatically —
   there is no manual start step.
4. **Report**: print the container name, the commands to follow logs
   (`docker logs -f <name>`) and open a shell (`docker exec -it <name>
   bash`), where the PR summary will appear, and the exact host-side
   commands to publish the branch (pushing happens **from
   `{checkout_root}` on the host, never inside the container**):
   - if the clone's `origin` is a local path (the default
     `project_git_repo` case), print
     `git -C {checkout_root} remote set-url origin <url>` first, with
     `<url>` taken from the source repo's own `origin` (skipped when
     `project_git_repo` was a remote URL, and when the source repo has no
     `origin` — then a hint to add one);
   - then `git -C {checkout_root} push -u origin {project_git_branch}`.
   - The report also notes that `{checkout_root}` is live-mounted into the
     running container: inspect freely, but do not run git or edit files
     there while the run is active (races with the Manager's commits);
     after the run ends it is an ordinary git checkout on the host.

### R4 — Setup and image build scripts

- `scripts/setup.sh [-g] [-harness <harness>] [TARGET_DIR]` — installs all
  required files: the skill into the project's `.agents/skills/`
  (or `~/.agents/skills/` with `-g`), and the harness-specific agent
  configuration (for `vibe`: project `.vibe/` or user-level `~/.vibe/`).
  `-harness vibe` is the only supported value today; any other value fails
  with an explicit error. The script calls `build-image.sh`.
- `scripts/build-image.sh` — builds the Docker image (separate script so
  the image can be rebuilt/updated quickly without a full setup run).
  Build context `skills/`, dockerfile
  `-f skills/autonomous-pdd/assets/Dockerfile` (the context must include
  the sibling skill trees, which the Dockerfile `COPY`s). Updating the
  Vibe CLI is a one-line `VIBE_VERSION` bump in the Dockerfile plus a
  rebuild (R5 version policy).

### R5 — Docker image and container

- Base image: `debian:bookworm-slim` (glibc; alpine/musl breaks sdkman/Java
  and Node tooling). Fixed non-root user `agent` (home `/home/agent`).
- Preinstalled in the image: `uv`, Mistral Vibe CLI, `opencode`,
  `sdkman`, `nvm` + LTS Node, plus `git`, `curl`, `bash`,
  `ca-certificates`, `unzip`, `zip`, `procps`, `ripgrep`.
- **Vibe CLI pinning and updates**: the Vibe CLI version is pinned by
  `VIBE_VERSION` — an `ARG` default in `assets/Dockerfile`
  (`uv tool install mistral-vibe==${VIBE_VERSION}`) — so a version bump
  is a one-line, git-reviewable change; the Dockerfile is the single
  source of truth for the pin (no duplicate flag on `build-image.sh`;
  Docker's native `--build-arg` covers one-off overrides). The Vibe
  install is the **last** layer of the Dockerfile (only the versions
  stamp follows it): a bump rebuilds only the Vibe layer and reuses
  the cached layers below (warm BuildKit cache assumed; a cold cache
  is a full build). The versions stamp writes `vibe --version`,
  `opencode --version`, `node --version` to `/opt/harness-versions.txt`
  (validates the pin and records the unpinned-but-frozen tools), and
  each run's `export.json` records the actual Vibe version. Only Vibe
  gets an `ARG`; sdkman/nvm/Node/opencode are frozen per image by
  image immutability. The README documents the update procedure (R1).
- The image bakes the **three base skills** — `pdd`, `ponytail-review`,
  `codebase-summary` — at `/opt/skills/` (read-only). `ponytail-review-pdd`
  is deliberately **not** baked (agents must not have it).
- Container launch:
  - Name: `{project_git_branch}` **sanitized to Docker's container-name
    rule** (`[a-zA-Z0-9][a-zA-Z0-9_.-]+`; invalid characters become `-`,
    e.g. `feature/login` → `feature-login`; the branch parameter itself is
    never modified), suffix `-1`, `-2`, … if taken.
  - `docker run -d -it` (no `--rm`; optionally `--init`).
  - **Entrypoint**: the image's ENTRYPOINT is a baked `run-manager.sh`
    (from the skill's `scripts/`, copied into the image alongside the
    skills). It starts the Manager session in programmatic mode with
    cwd `/workspace`:
    `vibe --agent pdd-manager --trust --output streaming --add-dir {each
    PDD_RO_PATHS entry} --output-dir /home/agent/.vibe
    --prompt-file /home/agent/.vibe/manager-prompt.md`, plus run
    bounding flags (`--max-turns`). `--output-dir` takes the
    **directory** into which Vibe writes `export.json` (run export:
    token usage, cost, stop reason, subagent statuses), so the export
    lands at `/home/agent/.vibe/export.json`; `--prompt-file` avoids
    command-substitution quoting issues with the long generated prompt.
    `docker logs -f <name>` therefore streams progress from the first
    message; no manual start step exists.
  - Env: `MISTRAL_API_KEY` forwarded from the host via
    `--env-file {run_dir}/env.txt` (**fail fast** when unset on the
    host). The file is mode 600 and lives **outside the mounted
    subtree** (R6 run-directory layout): Docker reads it on the host at
    container start, so the key never exists inside the container — no
    agent can read or copy it into a commit — and it stays out of
    `docker inspect` metadata. Plus the R6 env vars and, when required
    by R3 step 1, `GIT_AUTHOR_*` / `GIT_COMMITTER_*`.
- Mounts (fixed internal paths; the variable external side binds at run
  time):
  - `{checkout_root}` → `/workspace` (**read-write**). This is a plain
    host directory bind-mounted live: every file the agents write is
    immediately visible on the host at `{checkout_root}`, and vice versa.
  - Each `read_only_mount_paths` entry → `/ro/{basename}` (**read-only**;
    basename collisions get `_2`, `_3`, … suffixes).
  - **Fixed default tool-config mounts** (**read-only**, missing paths
    silently skipped): `~/.npmrc`, `~/.gitconfig`, `~/.cargo/`,
    `~/.gradle/`; plus `tools_mount_paths` entries.
  - **Read-write exception list (hardcoded in the skill)**: `~/.m2` →
    `/home/agent/.m2` — Maven writes its dependency cache there; a
    read-only mount would break builds.
  - Generated per-run vibe home → `/home/agent/.vibe` (**read-write**: the
    session needs to write session logs, trusted-folder state, and the
    run export). Only the run directory's `vibe/` subdirectory is
    mounted (R6 layout); `env.txt` sits beside it **unmounted**, so the
    API key never exists inside the container. The run directory is a
    **sibling of the checkout** (`{checkout_root}.run/`), so none of the
    generated configuration can leak into the agents' commits.
- `~/.gitconfig` mounted read-only when present; identity resolution and
  the `GIT_AUTHOR_*`/`GIT_COMMITTER_*` fallback are specified in R3 step 1
  (the env vars are passed whenever the clone lacks a resolvable identity,
  even if a `~/.gitconfig` exists without one).

### R6 — Generated per-run container configuration

- Everything generated per run is written to a run directory
  `{checkout_root}.run/` (sibling of the checkout, never inside it).
  Only its `vibe/` subdirectory is mounted (at `/home/agent/.vibe`);
  `env.txt` is an unmounted, host-only sibling:

  ```
  {checkout_root}.run/
  ├── vibe/                # mounted rw at /home/agent/.vibe
  │   ├── config.toml
  │   ├── agents/          # generated agent files
  │   ├── manager-prompt.md
  │   └── export.json      # written by the session (--output-dir)
  └── env.txt              # mode 600; never mounted — Docker reads it on
                           # the host, so the API key never exists
                           # inside the container
  ```
- The generated `config.toml`:
  - `[[models]]` presets on the `mistral` provider with aliases
    `architect`, `reviewer-advanced`, `reviewer-basic`, `coder`, `manager`
    (GLM 5.3 = `zai-glm-5-3` precedent; Mistral Large 4; DeepSeek v4.1
    Flash), each with its thinking level (R8). Every preset runs at the
    model's full context window (`max_context_length = 1048576`, all three
    models) with `auto_compact_threshold` high enough to leave room for the
    largest output budget; the thinking level MUST be one the model's
    provider accepts (a level outside the catalog's per-model reasoning list
    is a hard 400 at runtime).
  - `skill_paths = ["/opt/skills"]` (baked skills).
  - `max_subagents = 4` (one per subagent role file),
    `max_concurrent_subagents = 1` (the workflow is strictly sequential).
- Generated agent files (`.vibe/agents/*.toml`), one per role (R8), with
  **explicit allow/deny lists** — never `--yolo`/auto-approve:
  - denylisted for everyone: `git push`, branch creation, and remote
    operations (`git fetch`, `git pull`, `git remote`, `git clone`), plus
    destructive shell commands;
  - read-only git (`status`, `log`, `diff`, `show`, `blame`, `ls-files`,
    `rev-parse`) allowed for all; only the **Manager** allows `git commit`
    and `git add`;
  - file tools (`read_file`, `write_file`, `edit`) allowed within
    `/workspace`; writes outside `/workspace` stay denied
    (`outside_workdir = "deny"` for the file tools), while read-only
    mounts are **readable**: the session is launched with `--add-dir` for
    every `PDD_RO_PATHS` entry (the repo's established
    `outside_workdir = "deny"` + `--add-dir` pattern), and the `:ro` docker
    mounts block writes at the kernel level regardless;
  - the no-grep-tool workaround from `.vibe/agents/ponytail-reviewer.toml`
    is copied into every agent's instructions: `rg` via bash for content
    search, `read_file` with offset/limit for line ranges, `sed`/`awk`
    denylisted.
- **Union rule (session permissions)**: Vibe subagent tool rules only
  **narrow** the parent session's permissions, never widen them. The
  Manager session therefore carries the union of everything its subagents
  need: file write tools within `/workspace`, `git add`/`git commit`, and
  read access to every read-only mount. Each subagent file then narrows
  from that union:
  - **Reviewer**: `write_file` allowlist matches only its review artifacts
    (`*-review-v{N}.md`), **never** rebuttal files (rebuttals belong to
    the reviewed agent);
  - **Architect** and **Coder**: file writes within `/workspace` (PDD
    artifacts, rebuttals, code); no git commit;
  - **Manager**: everything above plus `git add`/`git commit`; it is the
    only committer.
- Env var contract (set via `docker run -e` / the env file, referenced by
  all agent prompts):

| Env var | Fixed value | Meaning |
| --- | --- | --- |
| `PDD_PROJECT_DIR` | `/workspace/.agents/planning/{branch}` | PDD project directory |
| `PDD_CHECKOUT` | `/workspace` | Project checkout root (cwd of the session) |
| `PDD_BRANCH` | `{branch}` | Branch name |
| `PDD_RO_PATHS` | `/ro/{name},…` | Read-only reference mounts (drive the session's `--add-dir` grants) |
| `PDD_MAX_*_ROUNDS` | values of the three round parameters | Review budgets |
| `GIT_AUTHOR_*` / `GIT_COMMITTER_*` | values of `git_user_name`/`git_user_email` | Commit identity, passed only when R3 step 1 found no identity in the clone |

### R7 — Agents and their tasks (inside the container)

All agents: instructions begin with the basic context (read
`$PDD_PROJECT_DIR/summary.md` and the PDD skill; mount list with
read-only/read-write flags) and the unattended clause ("You must complete
this task fully unattended… research to figure out the answer, use your
best judgement"). Inter-agent communication is via **artifacts on disk**;
subagents return minimal text. Agent instructions stay harness-specific
templates in `harness/vibe/` (not abstracted into skills — a hard
requirement).

| Agent | `agent_type` | Model (alias) | Thinking | Tasks |
| --- | --- | --- | --- | --- |
| Manager | `agent` | DeepSeek v4.1 Flash (`manager`) | max | Orchestrate the whole workflow (below); the only agent with `git commit`; commits every phase/round/step; on session start, reconstruct the current phase from `git log` (commit messages map 1:1 to phases) plus `summary.md`, finish and commit any interrupted round/step, and continue from there (resume clause, R8) |
| Architect | `subagent` | Mistral Large 4 (`architect`) | high | Codebase summary (create/refresh via `codebase-summary` skill; monorepos: read the right ones); interleave requirements clarification and research autonomously; produce the design; address design reviews with rebuttals; write implementation plan + summary phases after design approval |
| Reviewer | `subagent` | GLM 5.3 (`reviewer-advanced`) — Mistral Large 4 (`reviewer-basic`) for basic code-review rounds | high | Review design (design + rough-idea compliance + clarification consistency), implementation steps (plan compliance), and final review, via the `ponytail-review` skill; take rebuttals into account |
| Coder | `subagent` | DeepSeek v4.1 Flash (`coder`) | max | Implement plan steps; address code reviews with fixes + rebuttals; address final reviews |

Thinking levels are the highest value each model's provider accepts (Vibe
model catalog reasoning lists): Mistral Large 4 supports `low`/`medium`/
`high` only and rejects `max` with a 400; GLM 5.3 runs at `high`;
DeepSeek v4.1 Flash supports `high`/`max` and runs at `max`. All three
models are pinned to their 1,048,576-token context window.

Reviewer instance variants (basic vs advanced) are two generated agent
files from the same template with different `active_model` and description
(naming: `pdd-reviewer-basic`, `pdd-reviewer-advanced`).

**Design-review scoping**: `ponytail-review` is a *code* review process;
design reviews reuse it on a document, and the Reviewer template states
the mapping explicitly — the reviewed "change" is
`design/detailed-design.md` (its delta against the previous `-r{J}`
revision, or the whole document in round 1), the "callers" are the rough
idea and the clarification record (compliance + consistency), and the
environment is the repo's conventions. Code reviews keep the ordinary
diff-based reading.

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

Loop semantics:

- A **round** = one review plus the corresponding rebuttal/fixes.
- **Early stop**: each loop ends as soon as the round's review is
  approved — `verdict.sh` first, the Manager judgment fallback (below)
  when it exits 1 — otherwise it runs at most the configured rounds.
- **Per-step code reviews are sequential**: the basic reviewer completes
  all of its rounds (approval or budget exhausted) before the advanced
  reviewer starts; the step's loop ends when **both** have approved or
  exhausted their budgets. Budget split: `floor(n/2)` basic rounds,
  `n - floor(n/2)` advanced rounds (n = `max_impl_step_review_rounds`).
- **Approval detection is deterministic first**: a baked helper script
  (`bin/verdict.sh`, part of the skill's `scripts/` copied into the
  image) parses the review file; the Manager MUST use it as the first
  check rather than eyeballing prose. Approval is either a
  `Verdict: Ship` line **or** the skill's no-findings ending
  `Looks good. Ship.` (markdown bold tolerated, case-insensitive) —
  `ponytail-review` omits the `Verdict:` line entirely when it finds
  nothing, so both forms are approvals. A `Verdict: fix …` line is a
  fix; as a fallback, any numbered finding under a `Must fix` heading
  counts as a fix even without a parseable verdict line. A review with
  no parseable signal exits 1 and triggers the **judgment fallback**:
  the Manager reads the review file itself and decides approval
  against the same grammar, **biased to safety** — only an unambiguous
  approval counts as ship; must-fix findings or genuine ambiguity
  count as a fix (the round is consumed, or its findings recorded per
  the budget rules). The judgment call, its basis, and the parser
  failure are recorded in `summary.md`.
- **Resume**: all durable state is in `/workspace` (artifacts plus git
  history). If a Manager session stops early (exit 2/3), resume re-runs
  **only SOP steps 3–4** — `launch-container.sh` — with the same
  parameters; steps 1–2 are not re-run, so a checkout left dirty by a
  mid-phase crash does not block it. The fresh container runs over the
  same checkout; the Manager's resume clause makes it reconstruct its
  phase from `git log` + `summary.md`, finish and commit the interrupted
  round/step, and continue without redoing completed phases.
- When a budget is exhausted without approval, the Manager proceeds to the
  next phase and records the open findings in `summary.md` (never blocks
  forever; never silently drops findings).

### R9 — Artifact conventions

- PDD artifacts follow the base skill's layout under `{project_dir}`
  (`rough-idea.md`, `idea-honing.md`, `research/`, `design/`,
  `implementation/`, plus `summary.md` created at scaffold time).
- **The latest version of every artifact has the canonical name**; older
  versions carry a **revision** qualifier `-r{J}` (J = 1, 2, … in revision
  order): `design/detailed-design.md` → `design/detailed-design-r1.md`,
  etc. The revision suffix is deliberately distinct from review-round
  numbering: `detailed-design-review-v{n}.md` is a review round, `-r{J}`
  an artifact revision.
- Reviews (written by the Reviewer) and rebuttals (written by the reviewed
  agent) are named per round, never overwritten:
  - Design: `design/detailed-design-review-v{n}.md`,
    `design/detailed-design-review-v{n}-rebuttal.md`
  - Code, step m: `implementation/step-{m}-review-v{n}.md`,
    `implementation/step-{m}-review-v{n}-rebuttal.md`
  - Final: `summary-review-v{n}.md`, `summary-review-v{n}-rebuttal.md`
- **Artifact-path rule**: all artifacts use checkout-relative paths;
  absolute paths appear only in runtime config and env vars.
- Commits: the Manager commits every new or modified file at each phase,
  review round, and implementation step. **`git add -f` only inside
  `{project_dir}`** (PDD artifacts are always committed, irrespective of
  repo `.gitignore` files); everywhere else a normal `git add` that
  respects `.gitignore` — otherwise a single build would commit its whole
  `dist/`/`.venv/` output. Commit messages map 1:1 to phases:
  `PDD project setup for {branch}` (host), `PDD design for {branch}`,
  `PDD design review round {n}`, `PDD implementation plan for {branch}`,
  `PDD implementation step {m}`, `PDD code review step {m} round {n}`,
  `PDD final review round {n}`, `PDD summary update`.
- The flow ends with a `## PR summary` section appended to `summary.md`
  (following any repo PR template); **a human pushes the branch from
  `{checkout_root}` on the host and opens the PR** (the exact commands are
  printed by SOP step 4; agents never push).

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
        EP[ENTRYPOINT run-manager.sh]
        subgraph VIBE[vibe CLI programmatic mode]
            M[Manager agent<br>only git commit access]
            M -->|delegates| AR[Architect subagent]
            M -->|delegates| RV[Reviewer subagents<br>basic + advanced]
            M -->|delegates| CO[Coder subagent]
        end
        OPT[(/opt/skills<br>baked: pdd, ponytail-review,<br>codebase-summary)]
        CFG[(/home/agent/.vibe<br>run dir mount: config + agents<br>+ env file + session logs)]
    end
    WT[(/workspace<br>clone of project_git_repo<br>rw bind mount = checkout_root)]
    RO[(/ro/*<br>read-only reference mounts)]
    HU -->|approves shell| ZA
    ZA --- SOP
    SOP -->|git clone --no-local| GR
    GR --> WT
    SOP -->|docker run| DOCKER
    EP -->|starts| VIBE
    WT --> DOCKER
    RO --> DOCKER
    OPT --> VIBE
    CFG --> VIBE
    M -->|artifacts + commits| WT
    WT -->|PR summary + host-side push| HU
```

**Data flow**: all durable state lives in `/workspace` (the PDD project
directory, code, reviews, rebuttals, commits). Subagents communicate through
these on-disk artifacts and return only minimal text to the Manager, so the
Manager's context stays small and every intermediate result is inspectable
by the human after the run — or during it, since `/workspace` is a live bind
mount of `{checkout_root}`. The entrypoint starts the Manager session at
launch, so its streaming output is on `docker logs` from the first message;
publishing the branch is a host-side push from `{checkout_root}`.

## Components and Interfaces

### Skill directory layout

```
skills/autonomous-pdd/
├── SKILL.md                    # SOP: parameters, steps, RFC 2119 constraints
├── README.md                   # user manual; parameters govern; manual resume
├── scripts/
│   ├── setup.sh                # -g / -harness vibe; installs files; calls build-image.sh
│   ├── build-image.sh          # docker build -f assets/Dockerfile (context: skills/)
│   ├── create-project.sh       # SOP step 1: clone + untracked copy + fail-fast checks + identity
│   ├── scaffold-pdd.sh         # SOP step 2: PDD dirs + summary.md + parameters section
│   ├── gen-container-config.sh # SOP step 3a: run dir with vibe config + agent files + env.txt
│   ├── launch-container.sh    # SOP step 3b: image check + name sanitization + docker run + report
│   ├── run-manager.sh          # baked ENTRYPOINT: starts the Manager session (streaming)
│   └── verdict.sh              # deterministic approval parser (also baked into image)
├── assets/
│   └── Dockerfile              # bookworm-slim base, Vibe pinned via ARG (install last), baked skills + entrypoint
├── harness/
│   └── vibe/
│       ├── agents/             # .toml templates: manager, architect, reviewer-*, coder
│       ├── config.toml.tpl     # models, skill_paths, subagent limits
│       └── manager-prompt.md.tpl  # workflow prompt incl. the mermaid diagram + resume clause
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
| `create-project.sh` | params R2 | creates `{checkout_root}` clone (`git clone --no-local`) + branch; verifies an existing `{checkout_root}` (git repo, clean, on `{project_git_branch}`) or exits 2; copies untracked files; resolves git identity (exit 3 when neither config nor parameters yield one); exits 2 with a stash/commit hint on dirty tracked source files |
| `scaffold-pdd.sh` | `{checkout_root}`, `branch`, `rough_idea_path` | creates `{project_dir}` tree, copies rough idea, writes `summary.md` with `## Project parameters`; prints the initial commit message (commit performed by host agent) |
| `gen-container-config.sh` | params R2 | writes the run directory `{checkout_root}.run/` — its `vibe/` subtree (config, agent files, manager prompt) plus unmounted `env.txt` (mode 600); prints the env-var table for `docker run` |
| `launch-container.sh` | params R2 | verifies image (exit 3 with setup instructions if missing), sanitizes the container name from the branch, builds the `docker run` invocation (bind mounts rw/ro, `--env-file`, env vars), starts it detached, prints follow-along and branch-publish commands |
| `run-manager.sh` (baked into the image) | env contract | execs the Manager session: programmatic mode, `--output streaming`, `--prompt-file` from the vibe home, `--add-dir` per `PDD_RO_PATHS`, `--output-dir /home/agent/.vibe` (Vibe writes `export.json` there); stdout is what `docker logs` shows |
| `verdict.sh` | path to a review file | exit 0 + `ship` on approval (`Verdict: Ship.` **or** `Looks good. Ship.`); exit 0 + `fix` on a `Verdict: fix …` line or any numbered `Must fix` finding; exit 1 on a file with no parseable signal |
| `setup.sh` / `build-image.sh` | `-g`, `-harness`, TARGET | install files; build + tag the image (`autonomous-pdd:v{version}`, plus `:latest`) |

## Data Models

### PDD project directory (inside `/workspace/.agents/planning/{branch}`)

```
summary.md                      # parameters section; appended by Architect, Manager
rough-idea.md                   # copy of rough_idea_path content
idea-honing.md                  # Architect's autonomous clarification log
research/*.md
design/detailed-design.md       # latest; -r{J} for older revisions
design/detailed-design-review-v{n}.md[-rebuttal]
implementation/plan.md           # latest; -r{J} for older revisions
implementation/step-{m}-review-v{n}.md[-rebuttal]
summary-review-v{n}.md[-rebuttal]
```

### Env-var contract — see R6 table.

### Verdict grammar (parsed by `verdict.sh`)

- Approval: a line matching `Verdict: Ship` **or** the no-findings ending
  `Looks good. Ship.` (case-insensitive, markdown bold tolerated).
- Fix: a `Verdict: fix …` line; fallback: any numbered finding under a
  `Must fix` heading.
- Anything else: no parseable signal (exit 1) → **judgment fallback**:
  the Manager reads the review and decides per this grammar, biased to
  not-ship on ambiguity; the call and its basis are recorded in
  `summary.md`.

### Commit message grammar

`PDD {phase}[ {detail}] for {branch}` — enumerated in R9.

## Error Handling

| Condition | Behavior |
| --- | --- |
| Dirty tracked files in source repo | Exit 2, tell operator to commit or stash |
| `{checkout_root}` exists but is not a git repo / not on `{project_git_branch}` / dirty | Exit 2 with a hint: not a repo or wrong branch → fix the parameter or remove the directory; dirty with `{checkout_root}.run/` present → interrupted run, resume via the launcher only (R8 "Resume"); dirty otherwise → commit or stash first |
| No resolvable git identity (clone config and parameters both empty) | Exit 3 before `docker run` — commits would fail mid-run unattended |
| Rough idea path missing / not a file | Exit 2 before any side effect |
| Image missing | Exit 3, print absolute-path `setup.sh` command |
| `docker` or `rg` missing | Exit 3 at SOP start |
| `MISTRAL_API_KEY` unset on host | Exit 3 before `docker run` |
| Container name taken | Suffix `-1`, `-2`, … (after sanitization) |
| Mount path in `read_only_mount_paths` missing | Fail fast with the offending path (explicit beats silent for data the agents need); `tools_mount_paths` and defaults skip missing paths silently |
| Review budget exhausted without approval | Proceed; record open findings in `summary.md` |
| Review file with no parseable verdict signal | `verdict.sh` exit 1 → judgment fallback: the Manager reads the review and decides per the verdict grammar, biased to not-ship on ambiguity; the call and its basis are recorded in `summary.md` |
| Manager session exit 2/3 (API/runtime failure, limit reached) | Container persists; **resume = re-run `launch-container.sh` only (SOP steps 3–4) with the same parameters** — a mid-phase-dirty checkout does not block it; the Manager reconstructs its phase from `git log` + `summary.md`, commits the interrupted work, and continues; the README documents this |
| Subagent returns nothing usable | Manager retries once, then records the failure in `summary.md` and proceeds if the phase allows, otherwise stops cleanly |

## Testing Strategy

- **Skill validation**: `.agents/skills/agent-sop-author/validate-skill.py
  skills/autonomous-pdd` must pass after every change (repo convention).
- **Hermetic suite** `tests/test-autonomous-pdd.sh` (discovered by
  `make test`), using fixture git repos under a temp dir and a stubbed
  `docker` binary:
  - `create-project.sh`: clean clone (`--no-local`); new branch; dirty
    tracked source files (exit 2); untracked copy with include/exclude;
    existing `{checkout_root}` on the wrong branch / dirty (exit 2);
    identity resolution (gitconfig; parameters; neither → exit 3).
  - `scaffold-pdd.sh`: tree layout; `## Project parameters` content.
  - `gen-container-config.sh`: golden-file check of the run directory
    (`config.toml` + agent files): denylists present for every agent; only
    Manager has `git commit`; union rule in the Manager file; `--add-dir`
    entries for every `PDD_RO_PATHS`; reviewer write-allowlist excludes
    rebuttal files; `env.txt` mode 600 as an unmounted sibling of `vibe/`
    (never inside the mounted subtree).
  - `launch-container.sh`: image-missing fail fast (exit 3 + hint);
    name sanitization (`feature/login` → `feature-login`) and suffixing;
    `docker run` argument construction (mounts rw/ro flags, `--env-file`,
    env vars); branch-publish command printing (set-url + push, with the
    remote-URL cases).
  - `verdict.sh`: `Verdict: Ship.`; `Looks good. Ship.`; `Verdict: fix …`;
    `Must fix` fallback; missing signal (exit 1).
  - `setup.sh`: local/global targets with a temp TARGET; `-harness` unknown
    value error.
- **E2E suite** `tests/test-e2e-autonomous-pdd.sh` (runs only with
  `--e2e`, spends tokens, needs docker + auth): builds the image, runs a
  minimal Manager session against a tiny fixture repo with
  `max_*_review_rounds = 1`, and asserts the artifact tree + verdict
  flow. It also smoke-checks the entrypoint's flags against the pinned
  CLI version: `--prompt-file`, the export landing at
  `/home/agent/.vibe/export.json`, and `--add-dir` composition with
  the generated config (the open caveat both rounds flagged).
- **Compliance**: REUSE annotations for all new files; `uvx reuse lint`
  passes; the skill is added to the root `Makefile` `SKILLS` list (install
  fails loudly otherwise).

## Appendices

### A. Technology choices

| Choice | Alternatives | Rationale |
| --- | --- | --- |
| `debian:bookworm-slim` base | alpine, ubuntu | glibc required by sdkman/Java/Node tooling; small and boring |
| Plain local clone, `git clone --no-local` | git worktree with mirrored layout (a) / same host paths (c) | trivial git plumbing inside the container; fixed `/workspace` mount. A worktree would force the main repo's `.git` into the container **read-write** (worktree commits write into the main repo), widening the blast radius of an unattended run; the clone confines damage to a disposable directory. The checkout stays a plain host directory bind-mounted rw, so the host retains live access to files and git at all times; the branch is pushed from the clone (printed commands) |
| Manager started by the baked image entrypoint | `docker exec` from the SOP after launch; manual start | the run starts at launch; logs stream from the first message; resume = re-run the launcher |
| Manager in programmatic mode, `--output streaming` | interactive TUI in container, `--output text` | no approval prompts possible; readable `docker logs` progress |
| Explicit allow/deny lists | `--yolo`/auto-approve | repo convention; keeps `git push`/branch-creation denylisted; least privilege |
| Union rule: Manager session carries the union of subagent permissions | per-subagent grants alone | Vibe subagent rules only narrow the parent's, never widen — without the union the Coder's first write is denied |
| `--add-dir` for read-only mounts | `outside_workdir = "deny"` alone | `deny` blocks reads too; `--add-dir` grants reads while `:ro` mounts and the deny rule keep writes blocked |
| `--env-file` (mode 600, unmounted in the run dir) for `MISTRAL_API_KEY` | `-e` | keeps the key out of `docker inspect` metadata; Docker reads the file on the host, so the key never exists inside the container — no agent can read or copy it into a commit |
| Baked skills + Vibe pinned via Dockerfile `ARG` (install last) | runtime mounts of host skills; unpinned harness; in-container runtime self-update | reproducibility and host independence; a bump is a one-line reviewable change and the install-last order makes the rebuild cheap via layer caching. Runtime self-update stays rejected: it mutates tooling on an unattended run at the exact moment nobody can fix a bad release, and in-container mutations are discarded anyway (resume starts a fresh container from the image) |
| `env`-driven fixed paths | per-run host-path mirroring | generated config stays nearly templatable; artifacts protected by the checkout-relative-path rule |
| One skill, `harness/<name>/` subtree (R1) | separate per-harness skills | agent instructions are harness-dependent by requirement; a directory boundary is the smallest extension point |

### B. Research findings summary

- Vibe subagents are delegation-only, text-returning, never wider than the
  parent session's permissions → the Manager session carries the union of
  permissions; subagent files narrow them.
- `ponytail-review` ends with a machine-parseable verdict line — but a
  findings-free review ends `Looks good. Ship.` with **no** `Verdict:` line
  at all, so the approval parser must accept both forms (and fall back to
  `Must fix` findings).
- Vibe has no `grep` tool; the `rg` + `read_file` offset/limit workaround
  from `.vibe/agents/ponytail-reviewer.toml` is reused in all agent
  templates.
- `MISTRAL_API_KEY` must be forwarded into the container (no keyring/wizard
  there).
- Git worktree pointers are absolute and commits write into the main
  repo's `.git` → worktrees don't survive fixed-path container mounts, and
  making them survive would mean a read-write mount of the main repo's
  `.git` inside the unattended container; clone chosen.
- Docker container names must match `[a-zA-Z0-9][a-zA-Z0-9_.-]+` — branch
  names with `/` must be sanitized before use as a container name (the
  branch parameter itself is never modified).

### C. Alternative approaches considered

- **Mount host harness dirs read-only at run time** (original rough idea):
  rejected in favor of baking into the image — reproducibility,
  fewer launch-time failure modes.
- **`assets/Makefile` install target** (proposed mid-honing): dropped — the
  setup script plus separate `build-image.sh` is one implementation and
  one entry point.
- **Manager opens the PR via `gh`** — rejected: agents never push; the flow
  ends at the PR summary.
- **`git worktree`** — replaced by a local clone for container
  compatibility: the worktree's `.git` pointer is host-absolute and its
  commits write into the main repo's `.git`, which would have to be
  mounted read-write into the unattended container (blast radius); the
  alternative of mirroring host paths inside the container would work but
  gives up fixed internal paths and per-run template-ability.
- **Parameter renamed `worktree_root` → `checkout_root`** — the rough idea
  and the clarification record name the parameter `worktree_root` with
  default `../{repo}-worktrees/{branch}`, from the worktree-based draft.
  After the clone decision that name was misleading (`git worktree` means
  a linked checkout sharing the main repo's object store — this is not
  that), so the design uses `checkout_root` with default
  `../{repo}-checkouts/{branch}`, and the env var `PDD_WORKTREE` becomes
  `PDD_CHECKOUT`. Historical artifacts keep the old name; this is a
  recorded deviation from the rough idea.
- **Shared/rehardlinked clones** to save disk: `--shared` uses absolute
  alternates paths (same container-mount breakage) and `--local` hardlinks
  don't cross the mount boundary sanely; `--no-local` (full copy) is the
  robust choice.

### D. Constraints and limitations

- Only the `vibe` harness is implemented; the harness parameter and
  `harness/` subtree are the extension points.
- Model aliases assume the Mistral provider serves GLM 5.3 and
  DeepSeek v4.1 Flash (repo precedent: `zai-glm-5-3`); other providers
  require editing the `config.toml.tpl`.
- The container needs the Docker daemon socket access implied by
  `docker run` from the host (standard local Docker; no remote/podman
  support claimed).
- The generated run directory (`{checkout_root}.run/`, including
  `env.txt` with the API key) is a host sibling of the checkout, outside
  the repo, and never committed; only its `vibe/` subtree is mounted
  into the container, so the key file is host-only.
- Publishing the branch is a host-side push from `{checkout_root}`; while
  a run is active the operator should treat `{checkout_root}` as read-only
  from the host (races with the Manager's commits).
- Human cost: one supervised SOP run (approvals for clone + docker), then
  an unattended session; token spend is bounded by `--max-turns` on the
  Manager session and the review round budgets.
