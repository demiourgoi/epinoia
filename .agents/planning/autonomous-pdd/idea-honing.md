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

