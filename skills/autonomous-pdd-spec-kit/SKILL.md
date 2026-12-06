---
name: autonomous-pdd-spec-kit
description: Run the Prompt-Driven Development (PDD) process fully unattended on a repository branch, with a spec-kit workflow engine as the orchestrator. Clones the target repository into a disposable local checkout, scaffolds the PDD project, and launches a Docker container whose baked entrypoint runs a resumable specify workflow with bounded adversarial review loops, coder steps on Mistral Vibe, reviewer steps on opencode, verdict-driven branching, and a commit per phase and round, ending with a PDD PR summary. Use when asked to run PDD autonomously with spec-kit, run an unattended spec-driven development cycle, or produce a PDD PR summary from a workflow run.
license: MIT
compatibility: Requires python3 3.11+, git, Docker, and ripgrep on the host, network access for the image build and the model API, a raw Mistral API key in ~/.mistral_key (mode 600), and the sibling autonomous-pdd skill installed in the same skills tree.
metadata:
  author: demiourgoi
  version: "0.1.0"
---

# Autonomous PDD on a spec-kit workflow

## Overview

This SOP runs the PDD process **unattended** on a repository branch, the
same way the `autonomous-pdd` skill does, with one architectural change:
the orchestration that the sibling skill's in-container **Manager** agent
session performs is owned by a **spec-kit workflow**
(`autonomous-pdd-spec-kit`, run with `specify workflow run` inside the
container). The workflow engine provides the resumable run state, the
bounded review loops, the verdict-driven branching, and per-step dispatch to
the integration CLIs: coding steps run on Vibe (`vibe -p`), adversarial
review steps run on opencode (`opencode run`), so coder and reviewer
failure modes stay uncorrelated.

The host-side part stays supervised and unchanged in spirit: the host agent
clones the target repository into a disposable checkout, scaffolds the PDD
project, and launches a Docker container. The trust boundary does not move:
remote git access, credentials, and the push stay on the host; inside the
container git remains local-only (push and branch operations denylisted in
the baked Vibe and opencode tool policies) and the API key is passed as an
environment variable, never a file in the checkout.

Every step is a fresh CLI invocation, so reviewer and coder instances are
fresh by construction: there are no respawn limits to configure. Where a
step needs prior-round context, it reads the PDD artifacts, the
`run-context.md` contract file, and `git log` — the same
artifacts-on-disk contract as the sibling skill.

The host-side work is deterministic: this SOP runs the scripts in `scripts/`
and relays their results; it does not reimplement them in prose.

## Parameters

**Constraints for parameter acquisition:**
- If all required parameters are already provided, You MUST proceed to the Steps
- If any required parameters are missing, You MUST ask for them before proceeding
- When asking for parameters, You MUST request all parameters in a single prompt
- When asking for parameters, You MUST use the exact parameter names as defined
- You MUST NOT ask for optional parameters unless their default is unsuitable, because they all have documented defaults; You SHOULD accept an optional value only when the user provides it explicitly
- You MUST pass every acquired parameter to each script that accepts it, using the exact command-line option names in the Steps; You MUST NOT substitute empty values or silently drop parameters, because the parameter record and the launch arguments must both reflect the acquired values
- You MUST NOT compute `checkout_root` yourself, because the scripts own its derivation and the launcher's drift guard compares them
- You SHOULD read `references/references.md` when you need the Docker, Vibe, or spec-kit documentation

- **project_git_repo** (optional, default: the git repository containing the current directory): local path to the target repository, or a remote URL. A remote URL requires an explicit `checkout_root`; credentials are handled by the supervised host session, never by the container.
- **rough_idea_path** (required): path to the rough idea markdown file; its content is copied to `{checkout_root}/.agents/planning/{project_git_branch}/rough-idea.md`.
- **project_git_branch** (required): branch to check out; also the PDD `project_name`. It may be new or existing. Slashes are allowed (`feature/login`); the parameter itself is never modified.
- **max_design_review_rounds** (optional, default: 5): maximum design review rounds.
- **max_impl_step_review_rounds** (optional, default: 5): maximum code review rounds per implementation step.
- **max_final_review_rounds** (optional, default: 3): maximum final review rounds.
- **reviewer_model** (optional, default: "mistral/zai-glm-5-3#max"): opencode model for every review step, forwarded per step with `-m`; a `#<effort>` suffix sets the thinking level (the repo's own reviewer default, `mistral/zai-glm-5-3#max`, runs the reviewer at max effort). It must be a model the Mistral API key can serve.
- **coder_model** (optional, default: "deepseek-v4-1-flash-1017"): Vibe active model for every coding step (intake, design, implementation, rebuttals, PR summary). The vibe adapter ignores the workflow `model` setting, so the model travels out of band via `VIBE_ACTIVE_MODEL`, set by the entrypoint from this parameter.
- **coder_thinking** (optional, default: "max"): Vibe thinking level for every coding step, appended as `--thinking <level>` to each `vibe -p` through the adapter's `SPECKIT_INTEGRATION_VIBE_EXTRA_ARGS` channel. The thinking level has a dramatic effect on quality; the default matches the baseline's coder preset.
- **enable_final_gate** (optional, default: false): when true, the workflow pauses at a human approval gate before the final review. The gate stops the container, so approval happens by re-running `launch_container.py` with the same parameters plus `--final-gate-verdict approve`: the entrypoint resumes the paused run and forwards the verdict.
- **checkout_root** (optional, default: `../{repo}-checkouts/{branch}` as a sibling of the source repository): root directory of the local project checkout. Required when `project_git_repo` is a remote URL.
- **untracked_include** (optional, default: empty): comma-separated ignored paths to copy from the source working copy in addition to its untracked files (for example `.local/`).
- **untracked_exclude** (optional, default: empty): comma-separated untracked paths to exclude from that copy.
- **read_only_mount_paths** (optional, default: empty): comma-separated host paths to mount read-only in the container, each at `/ro/{basename}`.
- **tools_mount_paths** (optional, default: empty): comma-separated extra tool-config host paths to mount read-only.
- **git_user_name**, **git_user_email** (optional, default: empty): commit identity fallback when the checkout has no resolvable git identity.

## Steps

### 1. Verify prerequisites and create the project checkout

Verify that `python3`, `git`, `docker`, and `rg` are installed, that
`~/.mistral_key` holds the key (see Step 1 of the `autonomous-pdd` skill
for the exact acquisition procedure), and that the sibling
`autonomous-pdd` skill is installed next to this one: this skill runs its
`create_project.py` unchanged, because the checkout contract is shared.

Create or verify the checkout:

```bash
python3 {autonomous_pdd_skill_dir}/scripts/create_project.py \
  --project-git-branch <project_git_branch> \
  [--project-git-repo <project_git_repo>] \
  [--checkout-root <checkout_root>] \
  [--untracked-include <untracked_include>] \
  [--untracked-exclude <untracked_exclude>] \
  [--git-user-name <git_user_name>] \
  [--git-user-email <git_user_email>]
```

`{autonomous_pdd_skill_dir}` is the `autonomous-pdd` directory in the same
skills tree as this skill (for example `.agents/skills/autonomous-pdd`).
The script prints the absolute checkout path on stdout. It exits 2 for a
dirty source or checkout, a wrong branch, an invalid branch name, or a
failed git operation, and 3 when no git identity can be resolved.

**Constraints:**
- You MUST verify all four host tools and the `~/.mistral_key` file before running the script, because a missing Docker binary or key file would otherwise fail mid-launch
- You MUST run the sibling skill's `create_project.py`; You MUST NOT clone, branch, or copy untracked files by hand, because the script enforces source cleanliness, identity, submodules, and the untracked-copy rules
- You MUST capture the absolute checkout path from stdout and use it as `checkout_root` in every later step
- If the script exits non-zero, You MUST stop and relay its stderr, because it already names the fix (commit or stash, fix the branch, remove the directory, or pass the identity parameters)
- You SHOULD tell the operator that the source working copy must have no uncommitted tracked changes

### 2. Scaffold the PDD project and make the initial commit

Create the PDD tree, copying the rough idea, writing the `run-context.md`
step contract, and recording every parameter in `summary.md`:

```bash
python3 {skill_dir}/scripts/scaffold_pdd.py \
  --checkout-root <checkout_root> \
  --project-git-branch <project_git_branch> \
  --rough-idea-path <rough_idea_path> \
  [--project-git-repo <project_git_repo>] \
  [--max-design-review-rounds <max_design_review_rounds>] \
  [--max-impl-step-review-rounds <max_impl_step_review_rounds>] \
  [--max-final-review-rounds <max_final_review_rounds>] \
  [--reviewer-model <reviewer_model>] \
  [--coder-model <coder_model>] [--coder-thinking <coder_thinking>] \
  [--enable-final-gate] \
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
- You MUST run `scaffold_pdd.py` before committing, because a commit without the PDD tree breaks the workflow steps' phase reconstruction
- You MUST commit inside `checkout_root`, never in the source repository, and You MUST use the printed message verbatim (`PDD project setup for <project_git_branch>`)
- You MUST use `git add -f` only for `.agents/planning/<project_git_branch>`, because PDD artifacts are always committed while other paths must respect `.gitignore`
- If the script or the commit exits non-zero, You MUST stop and relay the error, because the later steps assume the scaffold commit exists
- You MUST NOT edit `summary.md`, `run-context.md`, or any other scaffold file yourself, because the workflow steps own them
- If you edit `{skill_dir}/README.md`, `{skill_dir}/SKILL.md`, or any other Markdown file while preparing the run, You MUST run the lint-markdown skill with that file as markdown_path and fix its findings before committing, because the skill directory is copied into the target project and ships as-is

### 3. Generate the run configuration and launch the container

Generate the per-run configuration first. It writes
`{checkout_root}.run/params.json` (the parameter record the launcher's
drift guard compares against) and prints the environment table:

```bash
python3 {skill_dir}/scripts/gen_container_config.py \
  --checkout-root <checkout_root> \
  --project-git-branch <project_git_branch> \
  [--max-design-review-rounds <max_design_review_rounds>] \
  [--max-impl-step-review-rounds <max_impl_step_review_rounds>] \
  [--max-final-review-rounds <max_final_review_rounds>] \
  [--reviewer-model <reviewer_model>] \
  [--coder-model <coder_model>] [--coder-thinking <coder_thinking>] \
  [--enable-final-gate] \
  [--read-only-mount-paths <read_only_mount_paths>]
```

Then launch the container with the same parameters:

```bash
python3 {skill_dir}/scripts/launch_container.py \
  --checkout-root <checkout_root> \
  --project-git-branch <project_git_branch> \
  [--project-git-repo <project_git_repo>] \
  [--max-design-review-rounds <max_design_review_rounds>] \
  [--max-impl-step-review-rounds <max_impl_step_review_rounds>] \
  [--max-final-review-rounds <max_final_review_rounds>] \
  [--reviewer-model <reviewer_model>] \
  [--coder-model <coder_model>] [--coder-thinking <coder_thinking>] \
  [--enable-final-gate] \
  [--read-only-mount-paths <read_only_mount_paths>] \
  [--tools-mount-paths <tools_mount_paths>] \
  [--git-user-name <git_user_name>] \
  [--git-user-email <git_user_email>]
```

The launcher verifies the image, the generated run directory, the
`~/.mistral_key` file (raw key, mode 600), the mounts, and the git
identity; it sanitizes the container name from the branch and starts the
container detached, passing the key by name as `--env MISTRAL_API_KEY` so
the value never enters the docker argv. Its stdout is the operator report.

**Constraints:**
- You MUST pass the same branch, budgets, reviewer model, gate flag, and read-only mount paths to both scripts, because the launcher refuses a run directory generated with different parameters
- You MUST run the generator before the launcher, because the launcher reads `{checkout_root}.run/params.json`
- If the launcher exits 3 because the image is missing, You MUST present the exact absolute-path `setup.py` command it prints; You MAY run that command after operator approval, then re-run the launcher
- You MUST NOT run `docker build`, `docker run`, or `docker exec` to replace these scripts, and You MUST NOT add mounts yourself, because the scripts own the mount and environment contract
- If any script exits non-zero, You MUST stop and relay its stderr; You MUST NOT silently change a parameter to get past a guard, because the guards encode safety and drift checks the run depends on

### 4. Present the launch report and hand off

Present the launcher's stdout report in full: the container name, the
`docker logs -f` and `docker exec -it` commands, the PR summary location,
the live-mount caution, and the host-side publish commands. The container's
baked entrypoint prepares the spec-kit project in the checkout (from the
template baked into the image) and starts the workflow immediately, so
progress is visible from the first message.

**Constraints:**
- You MUST present the report verbatim enough that the operator can copy the follow, shell, and publish commands
- You MUST tell the operator that `checkout_root` is live-mounted read-write and that they MUST NOT run git or edit files there while the run is active, because the workflow steps are committing in the same tree
- You MUST NOT push the branch, because publishing is a host-side step for the operator after the run
- You MUST NOT start or drive the workflow manually, because the baked entrypoint owns its lifecycle
- You SHOULD point the operator at `## PR summary` in `{checkout_root}/.agents/planning/{project_git_branch}/summary.md` as the completion signal
- When `enable_final_gate` is true, You MUST tell the operator that approving means re-running `launch_container.py` with the same parameters plus `--final-gate-verdict approve` (the gate pauses the run and stops the container, so approval travels through the resume path, not `docker exec`)

## Pitfalls

### Dirty source or dirty checkout

The sibling `create_project.py` exits 2 when the source has uncommitted
tracked changes, when an existing checkout is on the wrong branch, or when
it is dirty. Ask the operator to commit or stash and re-run. The one
exception is the resume case: when `{checkout_root}.run/` exists, a dirty
checkout is an interrupted run, and the fix is the launcher only, never
re-running steps 1–2.

### Slash branches and container names

A branch such as `feature/login` is used unchanged for git and for the PDD
directory (`.agents/planning/feature/login`), but the container name is
sanitized to `feature-login` (and suffixed `-1`, `-2`, … if taken). Never
modify the branch parameter to "fix" the container name.

### Review budgets are loop conditions

The `max_*_review_rounds` values bind the workflow loops by comparing the
round number derived from the artifacts on disk against the input, so the
caps hold across resumes. An exhausted budget records the open findings in
`summary.md` (a `PDD summary update` note) and proceeds; the run never
blocks forever. Do not override the values inside the container.

### No respawn limits

Every workflow step is a fresh CLI invocation with an empty context, so the
sibling skill's `max_coding_rounds_per_coder` and
`max_review_rounds_per_reviewer` parameters do not exist here. The loop
budgets alone bound the total number of rounds.

### Resume is launcher-only

If the container stops (API failure, host restart, a gate waiting for
approval), the durable state is the checkout, its git history, and the
workflow run state under `.specify/workflows/runs/`. Re-run **only**
`launch_container.py` with the same parameters: the entrypoint finds the
saved run id, and resumes it when its status is paused or failed. Do not
re-run `create_project.py` or `scaffold_pdd.py`. If the run directory is
missing or the parameters changed, re-run `gen_container_config.py` first.

### The API key boundary

The launcher reads the raw key from `~/.mistral_key` (mode 600, outside
every checkout and run directory) into its own process and passes the
variable by name: the `docker run` argv carries `--env MISTRAL_API_KEY`
with no value. No script in this skill writes the key into the docker argv
or into a file, and the launcher mounts no key file, so the key is never a
file inside the container. It is still a container process environment
variable, because the Vibe and opencode steps must call the API; it is
visible in `docker inspect .Config.Env` to anyone with Docker access, and
a shell command inside the container can read `/proc/self/environ`. Agent
instructions keep it out of commits; they are not a cryptographic boundary.
`~/.mistral_key` is the only intentional on-disk copy of the key, so
rotating it is an edit of that file.

### The host checkout is live

Every file the steps write appears on the host immediately, including the
`.specify/` workflow state. The entrypoint excludes `.specify/`, `.vibe/`,
and `.opencode/` from commits via `.git/info/exclude` (local-only), so the
run infrastructure never reaches the pushed branch. Treat `checkout_root`
as read-only while the container is running.

## Examples

### Example 1: a full run

Parameters:

- `project_git_repo`: `/home/me/work/widget`
- `rough_idea_path`: `/home/me/work/widget/rough-idea.md`
- `project_git_branch`: `feature/login`
- `max_design_review_rounds`: 4
- `max_impl_step_review_rounds`: 3
- `max_final_review_rounds`: 2

Commands (abridged; pass every supplied parameter as shown in the Steps):

```bash
python3 {autonomous_pdd_skill_dir}/scripts/create_project.py \
  --project-git-repo /home/me/work/widget \
  --project-git-branch feature/login
# stdout: /home/me/work/widget-checkouts/feature/login
python3 {skill_dir}/scripts/scaffold_pdd.py \
  --checkout-root /home/me/work/widget-checkouts/feature/login \
  --project-git-branch feature/login \
  --rough-idea-path /home/me/work/widget/rough-idea.md \
  --project-git-repo /home/me/work/widget \
  --max-design-review-rounds 4 --max-impl-step-review-rounds 3 \
  --max-final-review-rounds 2
# stdout: PDD project setup for feature/login
git -C /home/me/work/widget-checkouts/feature/login add -A
git -C /home/me/work/widget-checkouts/feature/login add -f .agents/planning/feature/login
git -C /home/me/work/widget-checkouts/feature/login commit \
  -m "PDD project setup for feature/login"
python3 {skill_dir}/scripts/gen_container_config.py \
  --checkout-root /home/me/work/widget-checkouts/feature/login \
  --project-git-branch feature/login \
  --max-design-review-rounds 4 --max-impl-step-review-rounds 3 \
  --max-final-review-rounds 2
python3 {skill_dir}/scripts/launch_container.py \
  --checkout-root /home/me/work/widget-checkouts/feature/login \
  --project-git-branch feature/login \
  --project-git-repo /home/me/work/widget \
  --max-design-review-rounds 4 --max-impl-step-review-rounds 3 \
  --max-final-review-rounds 2
```

Expected behavior: the launcher prints a report naming container
`feature-login`, `docker logs -f feature-login`, and the two host-side
publish commands. The workflow commits the intake, design, each
implementation step and review round, and the final review, then appends
`## PR summary` to `summary.md`.

### Example 2: resume after a container stop

The container exited after an API failure and the checkout is unchanged
except for possibly dirty work. Do not re-run steps 1–2:

```bash
python3 {skill_dir}/scripts/launch_container.py \
  --checkout-root /home/me/work/widget-checkouts/feature/login \
  --project-git-branch feature/login \
  --project-git-repo /home/me/work/widget \
  --max-design-review-rounds 4 --max-impl-step-review-rounds 3 \
  --max-final-review-rounds 2
```

The entrypoint reads the saved run id, sees the run is paused or failed,
and resumes it from the persisted workflow state; already-completed steps
are replayed without re-execution.

## Troubleshooting

### `docker image autonomous-pdd-spec-kit:latest not found`

Run the absolute-path `setup.py` command the launcher printed (it needs
Docker, network access, and the sibling `autonomous-pdd` base image), then
re-run the launcher. If the base image is missing too, build it first with
the sibling skill's `setup.py`; the error names the exact command.

### `MISTRAL_API_KEY is not set`

The launcher runs before the container starts and the message means
`~/.mistral_key` was missing or unusable — the rest of the message says
which. Open <https://chat.mistral.ai/code/extensions>, click **Advanced**,
copy the Mistral key into `~/.mistral_key` as a single raw line (create the
file with an editor), and run `chmod 600 ~/.mistral_key`. Re-run **only**
`launch_container.py`.

### `checkout_root is dirty` / wrong branch

Commit or stash the checkout and re-run, or fix `--checkout-root` to the
intended directory. If `{checkout_root}.run/` exists, this is an
interrupted run: resume with the launcher only.

### `no git identity`

Pass `--git-user-name` and `--git-user-email` to `create_project.py` and
`launch_container.py` (and to `scaffold_pdd.py` for the summary record), or
configure `user.name`/`user.email` for the checkout.

### `read_only_mount_paths entry does not exist`

Correct the path or remove it from the parameter; do not create an empty
placeholder directory, because the agents would silently see no reference
material.

### `the run directory was generated with different parameters`

Re-run `gen_container_config.py` with the same branch, budgets, reviewer
model, gate flag, and read-only paths you pass to the launcher. The drift
guard exists so an unattended run cannot use two parameter sets.

### The run is waiting at the final gate

When `enable_final_gate` is true and the container log shows the gate
message, the run is paused and the container has stopped: approve by
re-running `launch_container.py` with the same parameters plus
`--final-gate-verdict approve`. The entrypoint resumes the paused run and
forwards the verdict; the gate message names the run id for inspection
(`specify workflow status` inside a new container, or the run state under
`.specify/workflows/runs/`). A rejection aborts the run by design.

### The reviewer model is rejected by opencode

`reviewer_model` must be a model the Mistral API key can serve, in
`provider/model` form with an optional `#<effort>` suffix (for example
`mistral/zai-glm-5-3#max`). Pick another model from the Mistral API model
list, re-run `gen_container_config.py` and the launcher with the same
parameters plus the new `--reviewer-model`.
