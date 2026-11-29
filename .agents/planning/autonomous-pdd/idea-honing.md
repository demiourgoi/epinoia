# Idea Honing — autonomous-pdd

This document records the interactive requirements clarification for the
`autonomous-pdd` agent skill. Questions and answers are appended one at a
time as the clarification process progresses.

Note: the rough idea is already detailed; clarification focuses on gaps,
ambiguities, and edge cases rather than restating what is specified.

## Question 1: How is the final PR delivered, given that `git push` is forbidden?

The unattended prompt template says "send a PR to the repo specified above",
yet the agent permissions explicitly forbid `git push` and branch creation,
and only the Manager commits locally. Also, the SOP parameters only include a
local `project_git_repo` path, not a remote URL.

How should the flow end?

- (a) The Manager writes the `## PR summary` section in
  `{project_dir}/summary.md` (following repo PR conventions), and a **human**
  pushes the branch and opens the PR — the flow ends there.
- (b) The Manager also uses a platform CLI (e.g. `gh`) inside the container to
  push and open the PR itself.
- (c) Something else.

### Answer

**Chosen: (a).** The flow ends with the Manager writing the `## PR summary`
section in `{project_dir}/summary.md`, following any repo PR conventions.
A human then pushes the branch and opens the PR. Agents never push.

Alternatives considered: (b) Manager opens the PR itself via a platform CLI
(e.g. `gh`) inside the container — rejected: `git push` and branch creation are
explicitly forbidden for agents, and no remote/credentials are in scope.

## Question 2: What are the exact semantics of SOP step 1 (worktree creation and copying uncommitted files)?

Step 1 says: ensure a git worktree for `{project_git_repo}` and
`{project_git_branch}` exists, creating it if needed, and "copy to the worktree
directory any file in the repo working copy that is not added to git".

Two sub-points need pinning down:

1. **Where does the worktree live?** e.g. (i) a sibling directory of the repo
   (e.g. `../<repo>-worktrees/<branch>`), (ii) inside the repo under a
   gitignored path, (iii) a new SOP parameter for the worktree root.
2. **What exactly gets copied?** "Not added to git" could mean:
   - (a) untracked-but-not-gitignored files only (i.e.
     `git ls-files --others --exclude-standard`) — skips `node_modules/`,
     `.local/`, build outputs, etc.
   - (b) everything uncommitted, including gitignored files (could be huge,
     e.g. `node_modules/`),
   - (c) (a) plus an optional SOP parameter to include specific ignored paths
     (e.g. `.local/` fixtures) or exclude paths.

### Answer

**1. Chosen: (iii)** — a new SOP parameter for the worktree root, defaulting
to `../<repo>-worktrees/<branch>` (sibling of the repo) when not specified.

**2. Chosen: (c)** — by default copy untracked-but-not-gitignored files only
(`git ls-files --others --exclude-standard`), with an optional SOP parameter
to include specific ignored paths (e.g. `.local/` fixtures) or exclude paths.

## Question 3: What happens with uncommitted modifications to already-tracked files?

Step 1's copy rule ("copy any file not added to git") covers untracked files,
but says nothing about **modified tracked files** — working copies often have
uncommitted edits to files git already tracks. Options:

- (a) Ignore them: the worktree starts from the committed state of
  `{project_git_branch}` only. Uncommitted tracked changes stay behind.
- (b) Carry them over: after copying untracked files, also copy the content of
  modified tracked files (i.e. apply the working copy's content onto the
  worktree), so the worktree matches the working copy state.
- (c) Fail fast: if tracked files have uncommitted modifications, abort and
  ask the operator (the top-level agent's user) to commit or stash first.

### Answer

**Chosen: (c).** If tracked files have uncommitted modifications, the SOP
aborts and asks the operator to commit or stash first. The worktree always
starts from a clean committed state of `{project_git_branch}`.

Alternatives considered: (a) silently ignore uncommitted tracked changes —
rejected: surprising loss of work context; (b) carry them over — rejected:
mixes committed and uncommitted state in a way that is hard to reason about
and would show up as unexpected diffs in reviews.

## Question 4: Do review loops stop early on an approval ("ship it") verdict, and what counts as one round?

The unattended prompt template says to stop "after 3 rounds or when you get
a 'ship it' verdict", and the Manager workflow says "make up to
{max_*_review_rounds} rounds alternating". For each loop (design, per-step
code, final) we need to define:

1. **Early stop:** does a loop stop as soon as the Reviewer approves (e.g. a
   "ship it" verdict from `ponytail-review`), or does it always run all
   configured rounds?
2. **Round definition:** is one round = one review plus the corresponding
   rebuttal/fixes?
3. **Split code reviews:** for implementation steps, the rounds are split
   between the "basic" reviewer (Mistral Large 4, `floor(n/2)` rounds) and
   the "advanced" reviewer (GLM 5.3, the rest). If the basic reviewer ships
   it early, do the remaining advanced rounds still run?

### Answer

**1. Yes** — every review loop (design, per-step code, final) stops as soon
as the Reviewer's verdict is an approval (e.g. "ship it"), otherwise it
runs at most the configured maximum rounds.

**2. Yes** — one round = one review plus the corresponding rebuttal/fixes
from the reviewed agent.

3. Yes — and clarified: **both** the basic and the advanced reviewer must
approve the change, or exhaust their review-round budgets, before the loop
ends. An early "ship it" from the basic reviewer ends only the basic
reviewer's loop; the advanced reviewer still runs its rounds (and vice
versa). The per-step loop ends when each reviewer has either approved or run
out of budget.

Further clarification (recorded after Q5): the basic and advanced reviewers
are **sequential** — the advanced reviewer only starts after the basic
reviewer has completed all of its review rounds (either by shipping it or by
exhausting its budget).

## Question 5: Docker host mounts — default list and git identity

The rough idea says to "mount as read-only any standard built tool
directory like `~/.mpmrc` or `~/.m2/settings.xml`", and to mount harness
and `read_only_mount_paths` directories read-only. Three sub-points:

1. **Is `~/.mpmrc` a typo for `~/.npmrc`?** (`mpmrc` does not appear to be a
   standard tool config.)
2. **Default mount list:** should there be a fixed default set of read-only
   host mounts (e.g. `~/.npmrc`, `~/.m2/`, `~/.cargo/`, `~/.sdkmanrc`?,
   `~/.gitconfig`…), with non-present paths silently skipped — plus a SOP
   parameter to add/remove entries? Or no defaults, parameter only?
3. **Git identity in the container:** the Manager must create commits, so
   `user.name`/`user.email` must be available inside the container. Options:
   (i) mount host `~/.gitconfig` read-only, (ii) pass SOP parameters and set
   them via `git config` / env vars (`GIT_AUTHOR_NAME`, …) inside the
   worktree, (iii) both: mount read-only if present, else parameters.

### Answer

**1. Yes** — `~/.mpmrc` is a typo for `~/.npmrc`.

**2. Fixed defaults + a new SOP parameter `tools_mount_paths`.** All
default and parameter-specified tool paths are mounted **read-only**, with
non-present paths silently skipped — except for a **specific list of paths
hardcoded in the skill that require read-write**. That read-write list
includes `~/.m2`.

Confirmed: `~/.m2` does need read-write. Maven writes its local dependency
cache to `~/.m2/repository` during builds, so a read-only mount would break
the build (or force a full re-download per build with no cache benefit).
The whole `~/.m2` directory is mounted read-write for simplicity (which also
makes `~/.m2/settings.xml` writable; mounting only `~/.m2/repository`
read-write and keeping `settings.xml` read-only was considered but rejected
as needless complexity).

**3. Chosen: (iii)** — mount host `~/.gitconfig` read-only when present;
otherwise SOP parameters provide `user.name`/`user.email`, set inside the
worktree (e.g. via `git config` or `GIT_AUTHOR_NAME`/`GIT_AUTHOR_EMAIL`
env vars).

## Question 6: Are the base skills and harness mounted into the container at runtime, or baked into the Docker image? And who builds the image?

### Answer

**Baked into the image.** The Docker image freezes the static toolkit: the
three base skills (`pdd`, `ponytail-review`, `codebase-summary`) and the
pinned harness CLIs (Mistral Vibe, and the other preinstalled tools). This
makes runs reproducible and independent of host-installed harness versions.
Only the per-run generated content (custom agent files, project config,
worktree, read-only mounts) is mounted at `docker run`.

**Build/run responsibility split (no `assets/Makefile`):**

- `skills/autonomous-pdd/scripts/setup.sh` — installs all required files
  (skill files and harness configuration; `-g` for global paths, local
  paths otherwise; `-harness vibe`, extensible to other harnesses).
- `skills/autonomous-pdd/scripts/build-image.sh` — builds the Docker image; a
  **separate script called by the setup script**, so the image can be
  rebuilt/updated quickly without a full setup run.
- The SOP's container-launch step no longer builds the image. It **fails
  fast if the image is missing**, with a message asking the user to run the
  setup script (absolute path).
- Build context must include the sibling skill trees (`COPY pdd`, `COPY
  ponytail-review`, `COPY codebase-summary`), so the docker build context is
  `skills/` (or the repo root) with `-f
  skills/autonomous-pdd/assets/Dockerfile`, not `assets/` alone.
- **New artifact:** `skills/autonomous-pdd/README.md` — terse but clear user
  manual: what this is, how to use it (setup, parameters, running), how it
  works (docker image, agents, review loops), the two scripts.

Also confirmed: agent permissions use **explicit allow/deny lists** (repo
convention; `git push` and branch creation stay denylisted), not
`--yolo`/auto-approve.

## Question 7: Can the per-run (dynamic) parts be made dynamic via env vars and fixed mount paths inside the container?

### Answer

**Yes, in principle.** The plan:

- Fixed, well-known mount paths inside the container (e.g. the worktree at a
  fixed internal location), with the variable external directory bound at
  `docker run` time.
- Env vars carry the runtime values into the agent session, e.g.
  `PDD_PROJECT_DIR`; generated agent instructions reference these instead of
  host paths.
- **Artifact-path rule (constraint that keeps codebase summaries and PDD
  artifacts un-messed-up):** all PDD artifacts, reviews, rebuttals, and
  codebase summaries MUST use **worktree-relative paths** (relative to the
  worktree root), never absolute container paths. Absolute paths may appear
  only in runtime configuration (agent `.toml` files, env vars), never in
  committed artifacts. Relative paths resolve identically inside the
  container (cwd = worktree root) and on the host.

However, research surfaced a **git worktree plumbing constraint** that the
fixed-path scheme must account for — see Question 8.

## Question 8: How do git worktree mechanics work inside the container with fixed internal mount paths?

A `git worktree` checkout has a `.git` **file** (not directory) pointing at
the main repository's `gitdir` (`<repo>/.git/worktrees/<name>`), and that
pointer is written as an absolute path by `git worktree add`. Commits made
in a worktree write objects and refs into the **main repo's `.git`
directory**. So the container cannot just mount the worktree alone at a
fixed path like `/workspace` — git inside the container would fail to find
the main repo's `.git`, and the pointer's host-absolute path is wrong inside
the container. Options:

- **(a) Keep `git worktree`, mirror the host sibling layout inside the
  container.** Mount the main repo's `.git` read-write (and the repo working
  tree read-only if agents should read it) at a fixed path that preserves
  the same relative distance to the worktree mount as on the host, and have
  the SOP's worktree-creation script write the `.git` pointer and the
  back-pointer as **relative** paths so they resolve both on the host and
  inside the container. Keeps worktree semantics; most complex plumbing.
- **(b) Use a plain local clone instead of a worktree.** The SOP clones the
  repo into `{worktree_root}` with `{project_git_branch}` checked out and
  mounts it at a fixed `/workspace`. Trivial git plumbing, fully fixed
  paths. Cost: a full object copy, and the branch does not exist in the
  host repo until a human pushes it (the human opens the PR anyway).
- **(c) Mount the worktree (and the main repo) at the same absolute paths
  inside the container as on the host.** Zero git surgery — the absolute
  `.git` pointer is valid in both worlds. Cost: internal paths are not fixed
  (they follow the host layout); the generated per-run config and env vars
  carry the actual paths. Note the per-run agent files are generated per run
  anyway, so the main loss is template-ability, not correctness.

### Answer

**Chosen: (b), with the clone performed on the host by the top-level agent
(under human supervision), not inside the container.** The SOP's
clone step runs `git clone` (locally; or `gh repo clone` if the parameter
points at a remote) on the host *before* the container launches. That is the
part still supervised by a human, who confirms the command. This keeps all
remote credentials, protocol handling, and trust decisions in the supervised
top-level session; the container agents receive only a fully materialized
local clone and never need clone/fetch/push permissions or credentials.

Two clarifications recorded:

1. **No agent inside the container gets clone permissions.** The clone is
   SOP step 1, executed on the host by the top-level agent running the SOP,
   where a human can approve the command. Inside the container, git stays
   limited to local operations (`commit`, `status`, `diff`, `log`, ...);
   `git push`, branch creation, and all remote operations are denylisted.
2. **For the default case (`project_git_repo` is a local path), the clone
   is local and needs no credentials at all** — `git clone <local-path>`.
   Credentials only enter if the parameter names a remote (then `gh repo
   clone`/`git clone` runs in the same supervised host step). If the repo
   needs submodules, `--recurse-submodules` runs in that same step.

### Follow-up (raised while attending the design reviews)

**Question:** Does the clone decision lock the agents' work inside the
container — i.e. must the operator enter the container or use `docker cp`
to read the work or send commits, where a `git worktree` would allow
host-side access and easier pushing?

**Answer: No — the premise does not hold.** `{worktree_root}` is a plain
host directory that is bind-mounted read-write at `/workspace`; bind
mounts are live in both directions, so every file the agents write is
immediately readable — and editable — on the host at `{worktree_root}`,
and host-side `git` works there directly. No container shell and no
`docker cp` is needed at any point. Entering the container is only a
debugging convenience.

What a worktree would additionally give: worktree commits land in the main
repo's object store, so the human could push the branch from the main repo
with its existing remotes. With the clone, commits live in
`{worktree_root}/.git` and the human pushes from `{worktree_root}` — the
SOP report prints the exact commands, including pointing the clone's
`origin` at the source repo's remote URL when the clone was made from a
local path. That is one extra host-side command, not a container trip.

Retaining the clone also avoids option (a)'s real cost: a worktree would
force the main repo's `.git` to be mounted **read-write** into the
unattended container (worktree commits write into the main repo), so
container processes could rewrite refs in the host's main repo — a far
worse blast radius than a disposable clone. Recommended hygiene while a
run is active: treat `{worktree_root}` as read-only from the host (races
with the Manager's commits); after the run it is an ordinary checkout.

## Question 9: Does the SOP run on any host agent (e.g. Zed), with only the autonomous part running in the vibe CLI inside the container?

### Answer

**Yes — confirmed.** The intended deployment shape:

- The **top-level agent** (the human-facing one that loads the
  `autonomous-pdd` skill and executes SOP steps 1–4) is **harness-independent**
  — it can be Zed, opencode, vibe, or any agent with shell + file tools.
  Running it from Zed is a fully supported (and expected) case.
- The **autonomous part** (Manager coordinating Architect/Reviewer/Coder
  subagents) runs on the `{harness}` CLI — vibe — inside the docker
  container, launched by the SOP. The host agent only invokes the launcher
  script; it never needs to "speak" vibe itself.

Requirements this imposes on the design:

1. **SOP steps must be host-agnostic**: all deterministic logic (clone,
  project scaffold, agent-file generation, docker launch, image check,
  fail-fast messages) lives in `scripts/` invoked via the shell, never in
  harness-specific prompt syntax. The host agent just runs scripts and
  relays their output.
2. **Skill discovery must work for the host**: the setup script installs the
  skill to the project's `.agents/skills/` (local mode) or `~/.agents/skills/`
  (global, `-g`), both of which Zed discovers; the same paths work for vibe
  and opencode.
3. The host session stays **supervised** — its own approval prompts (for
  `git clone`, `docker build`/`run`, etc.) are the human checkpoint; the
  unattended part starts only inside the container.
4. After launching, the SOP's remaining host-side duty is to present the
  container name, the `docker logs -f` / `docker exec` commands, and where
  the PR summary will appear when the run finishes.

