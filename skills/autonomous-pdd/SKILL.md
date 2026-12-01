---
name: autonomous-pdd
description: Run the Prompt-Driven Development (PDD) process fully unattended on a repository branch. Clones the target repository into a disposable local checkout, scaffolds the PDD project, generates a pinned Mistral Vibe container configuration, and launches a Docker container whose Manager agent drives Architect, Reviewer, and Coder subagents through the design, implementation, and review loops with bounded rounds. Use when asked to run PDD autonomously, run the PDD process unattended, implement a rough idea end-to-end without human interaction, or produce a PDD PR summary.
license: MIT
compatibility: Requires python3 3.11+, git, Docker, and ripgrep on the host, network access for the image build and the model API, and a raw Mistral API key in ~/.mistral_key (mode 600).
metadata:
  author: demiourgoi
  version: "0.1.0"
---

# Autonomous PDD

## Overview

This SOP runs the PDD process **unattended** on a repository branch. The
host-side part is supervised: the host agent clones the target repository into
a disposable checkout, scaffolds the PDD project, generates the per-run Vibe
configuration, and launches a Docker container. The container's baked
entrypoint starts a **Manager** agent that orchestrates Architect, Reviewer,
and Coder subagents through the PDD phases, commits every phase, review round,
and implementation step, and ends by appending a `## PR summary` section to
`summary.md`. A human then pushes the branch and opens the PR.

The host-side work is deterministic: this SOP runs the scripts in `scripts/`
and relays their results; it does not reimplement them in prose.

## Parameters

**Constraints for parameter acquisition:**
- If all required parameters are already provided, You MUST proceed to the Steps
- If any required parameters are missing, You MUST ask for them before proceeding
- When asking for parameters, You MUST request all parameters in a single prompt
- When asking for parameters, You MUST use the exact parameter names as defined
- You MUST NOT ask for optional parameters unless their default is unsuitable, because they all have documented defaults; You SHOULD accept an optional value only when the user provides it explicitly
- You MUST pass every acquired parameter to each script that accepts it, using the exact command-line option names in the Steps; You MUST NOT substitute empty values or silently drop parameters, because the summary record and the launch arguments must both reflect the acquired values
- You MUST NOT compute `checkout_root` or `{project_dir}` yourself, because the scripts own their derivation and the launcher's drift guard compares them
- You SHOULD read `references/references.md` when you need the Docker or Vibe CLI documentation

- **project_git_repo** (optional, default: the git repository containing the current directory): local path to the target repository, or a remote URL. A remote URL requires an explicit `checkout_root`; credentials are handled by the supervised host session, never by the container.
- **rough_idea_path** (required): path to the rough idea markdown file; its content is copied to `{checkout_root}/.agents/planning/{project_git_branch}/rough-idea.md`.
- **project_git_branch** (required): branch to check out; also the PDD `project_name`. It may be new or existing. Slashes are allowed (`feature/login`); the parameter itself is never modified.
- **harness** (optional, default: "vibe"): target agent CLI harness. Only `vibe` is supported today; any other value fails with an explicit error.
- **max_design_review_rounds** (optional, default: 5): maximum design review rounds.
- **max_impl_step_review_rounds** (optional, default: 5): maximum code review rounds per implementation step (split between the basic and advanced reviewers).
- **max_final_review_rounds** (optional, default: 3): maximum final review rounds.
- **max_coding_rounds_per_coder** (optional, default: 2): maximum coding rounds one Coder instance serves; when it has served that many, the Manager retires it and spawns a fresh Coder with empty context, which continues the same loop.
- **max_review_rounds_per_reviewer** (optional, default: 3): maximum review rounds one Reviewer instance serves; when it has served that many, the Manager retires it and spawns a fresh instance of the same config with empty context, which continues the same loop. The basic and advanced reviewers keep separate counters, so each retires on its own.
- **checkout_root** (optional, default: `../{repo}-checkouts/{branch}` as a sibling of the source repository): root directory of the local project checkout. Required when `project_git_repo` is a remote URL.
- **untracked_include** (optional, default: empty): comma-separated ignored paths to copy from the source working copy in addition to its untracked files (for example `.local/`).
- **untracked_exclude** (optional, default: empty): comma-separated untracked paths to exclude from that copy.
- **read_only_mount_paths** (optional, default: empty): comma-separated host paths to mount read-only in the container, each at `/ro/{basename}`.
- **tools_mount_paths** (optional, default: empty): comma-separated extra tool-config host paths to mount read-only.
- **git_user_name**, **git_user_email** (optional, default: empty): commit identity fallback when the checkout has no resolvable git identity.

## Steps

### 1. Verify prerequisites and create the project checkout

Verify that `python3`, `git`, `docker`, and `rg` are installed and that
`~/.mistral_key` holds the key. The key is obtained from
https://chat.mistral.ai/code/extensions: open that page, click **Advanced**,
copy the Mistral key, and put it in `~/.mistral_key` as a single raw line,
created with an editor so it never reaches the shell history, then run
`chmod 600 ~/.mistral_key`. Nothing is sourced and nothing is exported: the
launcher reads that file itself. Never write the key into a file inside the
repository, into a shell rc file, or into a command line that will be
committed.

Create or verify the checkout:

```bash
python3 {skill_dir}/scripts/create_project.py \
  --project-git-branch <project_git_branch> \
  [--project-git-repo <project_git_repo>] \
  [--checkout-root <checkout_root>] \
  [--untracked-include <untracked_include>] \
  [--untracked-exclude <untracked_exclude>] \
  [--git-user-name <git_user_name>] \
  [--git-user-email <git_user_email>]
```

The script prints the absolute checkout path on stdout. It exits 2 for a
dirty source or checkout, a wrong branch, an invalid branch name, or a failed
git operation, and 3 when no git identity can be resolved.

**Constraints:**
- You MUST verify all four host tools and the `~/.mistral_key` file before running the script, because a missing Docker binary or key file would otherwise fail mid-launch
- You MUST run `create_project.py`; You MUST NOT clone, branch, or copy untracked files by hand, because the script enforces source cleanliness, identity, submodules, and the untracked-copy rules
- You MUST capture the absolute checkout path from stdout and use it as `checkout_root` in every later step
- If the script exits non-zero, You MUST stop and relay its stderr, because it already names the fix (commit or stash, fix the branch, remove the directory, or pass the identity parameters)
- You SHOULD tell the operator that the source working copy must have no uncommitted tracked changes

### 2. Scaffold the PDD project and make the initial commit

Create the PDD tree, copying the rough idea and recording every parameter in
`summary.md`:

```bash
python3 {skill_dir}/scripts/scaffold_pdd.py \
  --checkout-root <checkout_root> \
  --project-git-branch <project_git_branch> \
  --rough-idea-path <rough_idea_path> \
  [--project-git-repo <project_git_repo>] \
  [--harness <harness>] \
  [--max-design-review-rounds <max_design_review_rounds>] \
  [--max-impl-step-review-rounds <max_impl_step_review_rounds>] \
  [--max-final-review-rounds <max_final_review_rounds>] \
  [--max-coding-rounds-per-coder <max_coding_rounds_per_coder>] \
  [--max-review-rounds-per-reviewer <max_review_rounds_per_reviewer>] \
  [--untracked-include <untracked_include>] \
  [--untracked-exclude <untracked_exclude>] \
  [--read-only-mount-paths <read_only_mount_paths>] \
  [--tools-mount-paths <tools_mount_paths>] \
  [--git-user-name <git_user_name>] \
  [--git-user-email <git_user_email>]
```

The script prints the initial commit message on stdout. Make the commit in
the checkout, forcing only the PDD project directory so an ignored artifact
tree is still committed:

```bash
git -C <checkout_root> add -A
git -C <checkout_root> add -f .agents/planning/<project_git_branch>
git -C <checkout_root> commit -m "<printed commit message>"
```

**Constraints:**
- You MUST run `scaffold_pdd.py` before committing, because a commit without the PDD tree breaks the Manager's phase reconstruction
- You MUST commit inside `checkout_root`, never in the source repository, and You MUST use the printed message verbatim (`PDD project setup for <project_git_branch>`)
- You MUST use `git add -f` only for `.agents/planning/<project_git_branch>`, because PDD artifacts are always committed while other paths must respect `.gitignore`
- If the script or the commit exits non-zero, You MUST stop and relay the error, because the later steps assume the scaffold commit exists
- You MUST NOT edit `summary.md` or add the PR summary yourself, because the Manager owns the file and reconstructs its phase from it
- If you edit `{skill_dir}/README.md`, `{skill_dir}/SKILL.md`, or any other Markdown file while preparing the run, You MUST run the lint-markdown skill with that file as markdown_path and fix its findings before committing, because the skill directory is copied into the target project and ships as-is

### 3. Generate the run configuration and launch the container

Generate the per-run configuration first. It writes
`{checkout_root}.run/vibe/` (config, agents, Manager prompt) and the host-only
`params.json`, and prints the environment table:

```bash
python3 {skill_dir}/scripts/gen_container_config.py \
  --checkout-root <checkout_root> \
  --project-git-branch <project_git_branch> \
  [--harness <harness>] \
  [--max-design-review-rounds <max_design_review_rounds>] \
  [--max-impl-step-review-rounds <max_impl_step_review_rounds>] \
  [--max-final-review-rounds <max_final_review_rounds>] \
  [--max-coding-rounds-per-coder <max_coding_rounds_per_coder>] \
  [--max-review-rounds-per-reviewer <max_review_rounds_per_reviewer>] \
  [--read-only-mount-paths <read_only_mount_paths>]
```

Then launch the container with the same parameters:

```bash
python3 {skill_dir}/scripts/launch_container.py \
  --checkout-root <checkout_root> \
  --project-git-branch <project_git_branch> \
  [--project-git-repo <project_git_repo>] \
  [--harness <harness>] \
  [--max-design-review-rounds <max_design_review_rounds>] \
  [--max-impl-step-review-rounds <max_impl_step_review_rounds>] \
  [--max-final-review-rounds <max_final_review_rounds>] \
  [--max-coding-rounds-per-coder <max_coding_rounds_per_coder>] \
  [--max-review-rounds-per-reviewer <max_review_rounds_per_reviewer>] \
  [--read-only-mount-paths <read_only_mount_paths>] \
  [--tools-mount-paths <tools_mount_paths>] \
  [--git-user-name <git_user_name>] \
  [--git-user-email <git_user_email>]
```

The launcher verifies the image, the generated run directory, the
`~/.mistral_key` file (raw key, mode 600), the mounts, and the git identity;
it sanitizes the container name from the branch and starts the container
detached, passing the key by name as `--env MISTRAL_API_KEY` so the value never
enters the docker argv and no script writes it into a file in the run
directory. Its stdout is the operator report.

**Constraints:**
- You MUST pass the same branch, budgets, respawn limits, and read-only mount paths to both scripts, because the launcher refuses a run directory generated with different parameters
- You MUST run the generator before the launcher, because the launcher reads `{checkout_root}.run/params.json` and `vibe/`
- If the launcher exits 3 because the image is missing, You MUST present the exact absolute-path `setup.py` command it prints; You MAY run that command after operator approval, then re-run the launcher
- You MUST NOT run `docker build`, `docker run`, or `docker exec` to replace these scripts, and You MUST NOT add `--add-dir` grants yourself, because the scripts own the mount and environment contract
- You MUST NOT edit the generated run directory, because the launcher's drift guard expects exactly what the generator wrote
- If any script exits non-zero, You MUST stop and relay its stderr; You MUST NOT silently change a parameter to get past a guard, because the guards encode safety and drift checks the run depends on

### 4. Present the launch report and hand off

Present the launcher's stdout report in full: the container name, the
`docker logs -f` and `docker exec -it` commands, the PR summary location, the
live-mount caution, and the host-side publish commands. The container's
entrypoint starts the Manager immediately, so progress is visible from the
first message.

**Constraints:**
- You MUST present the report verbatim enough that the operator can copy the follow, shell, and publish commands
- You MUST tell the operator that `checkout_root` is live-mounted read-write and that they MUST NOT run git or edit files there while the run is active, because the Manager is committing in the same tree
- You MUST NOT push the branch, because publishing is a host-side step for the operator after the run
- You MUST NOT start or drive the Manager session manually, because the baked entrypoint starts the streaming session and owns its lifecycle
- You SHOULD point the operator at `## PR summary` in `{checkout_root}/.agents/planning/{project_git_branch}/summary.md` as the completion signal

## Pitfalls

### Dirty source or dirty checkout

`create_project.py` exits 2 when the source has uncommitted tracked changes,
when an existing checkout is on the wrong branch, or when it is dirty. Ask the
operator to commit or stash and re-run. The one exception is the resume case:
when `{checkout_root}.run/` exists, a dirty checkout is an interrupted run,
and the fix is the launcher only, never re-running steps 1–2.

### Slash branches and container names

A branch such as `feature/login` is used unchanged for git and for the PDD
directory (`.agents/planning/feature/login`), but the container name is
sanitized to `feature-login` (and suffixed `-1`, `-2`, … if taken). Never
modify the branch parameter to "fix" the container name.

### Review budgets are parameters

The `max_*_review_rounds` values are authoritative for every loop. The
example round counts in the Manager prompt and the documentation are
examples, not defaults. Do not override the generated values inside the
container.

### Instance respawn limits are parameters

`max_coding_rounds_per_coder` and `max_review_rounds_per_reviewer` are
parameters exactly like the review budgets: they travel through the same
scaffold, generator, and launcher flags, the same `params.json` record and
drift guard, and the same container environment, and the Manager enforces
them from the rendered limits. Each limit bounds one **instance**, never one
loop: when an instance has served its limit, the Manager retires it and a
fresh instance of the same config continues that loop, so the loop budget is
what bounds the total number of rounds. Under the default
`max_review_rounds_per_reviewer` of 3, a 5-round design loop is served by an
advanced-reviewer instance for rounds 1–3 and by a fresh instance for rounds
4–5. The two limits are independent of the budgets: do not derive one from
the other, and do not change either inside the container.

### Resume is launcher-only

If the Manager session stops (API failure, limit reached, host restart), the
durable state is the checkout and its git history. Re-run **only**
`launch_container.py` with the same parameters; the fresh container
reconstructs the phase from `git log` and `summary.md` and continues. Do not
re-run `create_project.py` or `scaffold_pdd.py`. If the launcher reports a
missing or drifted run directory (`params.json`, `vibe/`), re-run
`gen_container_config.py` first with the same parameters.

### The API key boundary

The launcher reads the raw key from `~/.mistral_key` (mode 600, outside every
checkout and run directory) into its own process and passes the variable by
name: the `docker run` argv carries `--env MISTRAL_API_KEY` with no value, and
the docker client resolves the value from the launcher's environment. No script
in this skill writes the key into the docker argv or into a file in the run
directory, and the launcher mounts no key file, so the key is never a file
inside the container. It is still a container process environment variable,
because Vibe must call the API; it is visible in `docker inspect .Config.Env`
to anyone with Docker access (who could equally `docker exec env`), a shell
command inside the container can read `/proc/self/environ`, and Vibe's
DEBUG logs in the mounted run home may capture the request headers. Agent
instructions keep it out of commits; they are not a cryptographic boundary. Do
not describe the key as unreadable inside the container. `~/.mistral_key` is
the only intentional on-disk copy of the key, so rotating it is an edit of that
file and no regeneration is needed; the run directory is not secret-free,
though, so before you share or archive a run, delete it (or at least its
`vibe/` session logs).

### The host checkout is live

Every file the agents write appears on the host immediately. That is the
point, and it also means host-side edits or git commands during a run can
race the Manager's commits. Treat `checkout_root` as read-only while the
container is running.

## Examples

### Example 1: a full run

Parameters:

- `project_git_repo`: `/home/me/work/widget`
- `rough_idea_path`: `/home/me/work/widget/rough-idea.md`
- `project_git_branch`: `feature/login`
- `max_design_review_rounds`: 4
- `max_impl_step_review_rounds`: 3
- `max_final_review_rounds`: 2
- `max_coding_rounds_per_coder`: 2
- `max_review_rounds_per_reviewer`: 3
- `read_only_mount_paths`: `/home/me/work/shared-lib`

Commands (abridged; pass every supplied parameter as shown in the Steps):

```bash
# once: put the raw key from chat.mistral.ai/code/extensions (**Advanced**)
# in ~/.mistral_key as one line, then: chmod 600 ~/.mistral_key
python3 {skill_dir}/scripts/create_project.py \
  --project-git-repo /home/me/work/widget \
  --project-git-branch feature/login
# stdout: /home/me/work/widget-checkouts/feature/login
python3 {skill_dir}/scripts/scaffold_pdd.py \
  --checkout-root /home/me/work/widget-checkouts/feature/login \
  --project-git-branch feature/login \
  --rough-idea-path /home/me/work/widget/rough-idea.md \
  --project-git-repo /home/me/work/widget \
  --read-only-mount-paths /home/me/work/shared-lib \
  --max-design-review-rounds 4 --max-impl-step-review-rounds 3 \
  --max-final-review-rounds 2 \
  --max-coding-rounds-per-coder 2 --max-review-rounds-per-reviewer 3
# stdout: PDD project setup for feature/login
git -C /home/me/work/widget-checkouts/feature/login add -A
git -C /home/me/work/widget-checkouts/feature/login add -f .agents/planning/feature/login
git -C /home/me/work/widget-checkouts/feature/login commit \
  -m "PDD project setup for feature/login"
python3 {skill_dir}/scripts/gen_container_config.py \
  --checkout-root /home/me/work/widget-checkouts/feature/login \
  --project-git-branch feature/login \
  --read-only-mount-paths /home/me/work/shared-lib \
  --max-design-review-rounds 4 --max-impl-step-review-rounds 3 \
  --max-final-review-rounds 2 \
  --max-coding-rounds-per-coder 2 --max-review-rounds-per-reviewer 3
python3 {skill_dir}/scripts/launch_container.py \
  --checkout-root /home/me/work/widget-checkouts/feature/login \
  --project-git-branch feature/login \
  --project-git-repo /home/me/work/widget \
  --read-only-mount-paths /home/me/work/shared-lib \
  --max-design-review-rounds 4 --max-impl-step-review-rounds 3 \
  --max-final-review-rounds 2 \
  --max-coding-rounds-per-coder 2 --max-review-rounds-per-reviewer 3
```

Expected behavior: the launcher prints a report naming container
`feature-login`, `docker logs -f feature-login`, and the two host-side publish
commands. The Manager commits the design, plan, each implementation step and
review round, and the final review, then appends `## PR summary` to
`summary.md`.

### Example 2: resume after a session stop

The container exited with Vibe's limit code and the checkout is unchanged
except for possibly dirty work. Do not re-run steps 1–2:

```bash
python3 {skill_dir}/scripts/launch_container.py \
  --checkout-root /home/me/work/widget-checkouts/feature/login \
  --project-git-branch feature/login \
  --project-git-repo /home/me/work/widget \
  --read-only-mount-paths /home/me/work/shared-lib \
  --max-design-review-rounds 4 --max-impl-step-review-rounds 3 \
  --max-final-review-rounds 2 \
  --max-coding-rounds-per-coder 2 --max-review-rounds-per-reviewer 3
```

The new Manager session reconstructs the phase from the commit grammar and
`summary.md`, finishes any interrupted round or step, and continues.

## Troubleshooting

### `docker image autonomous-pdd:latest not found`

Run the absolute-path `setup.py` command the launcher printed (it needs
Docker and network access), then re-run the launcher. If the build fails,
check `docker info` and the network, fix the reported error, and re-run
`setup.py`.

### `MISTRAL_API_KEY is not set`

The launcher runs before the container starts and the message means
`~/.mistral_key` was missing or unusable — the rest of the message says which:
missing file, a directory, the wrong mode, an empty file, several lines, or a
pasted `MISTRAL_API_KEY=…` assignment. Open
https://chat.mistral.ai/code/extensions, click **Advanced**, copy the Mistral
key into `~/.mistral_key` as a single raw line (create the file with an
editor), and run `chmod 600 ~/.mistral_key`. Re-run **only**
`launch_container.py`: the key is read at launch, so neither the generator nor
the earlier steps need to run again.

### `checkout_root is dirty` / wrong branch

Commit or stash the checkout and re-run, or fix `--checkout-root` to the
intended directory. If `{checkout_root}.run/` exists, this is an interrupted
run: resume with the launcher only.

### `no git identity`

Pass `--git-user-name` and `--git-user-email` to `create_project.py` and
`launch_container.py` (and to `scaffold_pdd.py` for the summary record), or
configure `user.name`/`user.email` for the checkout.

### `read_only_mount_paths entry does not exist`

Correct the path or remove it from the parameter; do not create an empty
placeholder directory, because the agents would silently see no reference
material.

### `the run directory was generated with different parameters`

Re-run `gen_container_config.py` with the same branch, budgets, respawn
limits, and read-only paths you pass to the launcher. The drift guard exists
so an unattended run cannot use two parameter sets.
