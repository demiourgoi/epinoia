# autonomous-pdd

Run [Prompt-Driven Development](../pdd/SKILL.md) (PDD) **fully unattended** on a
repository branch. A supervised host-side SOP clones the target repository,
scaffolds the PDD project, and launches a Docker container. Inside, a Mistral
Vibe **Manager** agent drives Architect, Reviewer, and Coder subagents through
the design, implementation, and review phases, commits every phase/round/step,
and leaves a `## PR summary` in `summary.md`. A human pushes the branch and
opens the PR.

The host agent only runs the scripts in `scripts/`; every deterministic
decision (clone, scaffold, run configuration, container launch, approval
parsing) lives there.

## Requirements

- `python3` 3.11+, `git`, Docker, and `ripgrep` on the host.
- Network access for the image build, the model API, and package installs
  inside the container.
- A raw Mistral API key in `~/.mistral_key`, mode 600. Get it from
  <https://chat.mistral.ai/code/extensions>: open the page, click
  **Advanced**, copy the Mistral key, and keep it in that owner-only file —
  not in a shell rc file, not in the shell history, and never in the
  repository:

  ```bash
  # once: create the file with an editor, holding the raw key as ONE line,
  # then lock it down:
  chmod 600 ~/.mistral_key
  ```

  Nothing is sourced and no `MISTRAL_API_KEY` is exported: the launcher reads
  the file itself and passes the variable by name (`--env MISTRAL_API_KEY`).
  Mode 600 keeps the key readable only by you, and rotating it is just an edit
  of that file.

The source repository should be clean (no uncommitted tracked changes). The
run image bakes the `pdd`, `ponytail-review`, and `codebase-summary` skills and
a pinned Vibe CLI; the container has no remote git access and no credentials
it could use to push, so publishing stays on the host.

## Setup

Run setup from the epinoia repository checkout: the image build uses the
repository's `skills/` directory as its build context and needs the sibling
skills.

```bash
# Install into the current project and build the image
python3 skills/autonomous-pdd/scripts/setup.py

# Install into a specific project
python3 skills/autonomous-pdd/scripts/setup.py /path/to/project

# Install globally: ~/.agents/skills/ + ~/.vibe/
python3 skills/autonomous-pdd/scripts/setup.py -g
```

`setup.py` installs:

- `TARGET_DIR/.agents/skills/autonomous-pdd/` (or
  `~/.agents/skills/autonomous-pdd/` with `-g`): the whole skill.
- `TARGET_DIR/.vibe/autonomous-pdd/` (or `~/.vibe/autonomous-pdd/` with
  `-g`): the Vibe harness templates. These are the sources for the per-run
  configuration; the active config is generated into
  `{checkout_root}.run/vibe/` for each run, never installed statically.

It then calls `scripts/build_image.py`, which builds and tags
`autonomous-pdd:v{VERSION}` and `autonomous-pdd:latest`. Re-running setup
replaces those two `autonomous-pdd` directories, so files removed in a newer
version do not linger. `-harness vibe` is the only accepted value today; any
other value exits with an explicit error. The repository's `make install`
also copies the skill into a target project without building the image.

## Parameters

| Parameter | Default | Meaning |
| --- | --- | --- |
| `project_git_repo` | git repository containing the current directory | Local path to the target repository, or a remote URL (then `checkout_root` is required) |
| `rough_idea_path` | — (required) | Path to the rough idea markdown file |
| `project_git_branch` | — (required) | Branch to check out; also the PDD project name |
| `harness` | `"vibe"` | Agent CLI harness; only `vibe` is supported |
| `max_design_review_rounds` | `5` | Maximum design review rounds |
| `max_impl_step_review_rounds` | `5` | Maximum code review rounds per implementation step |
| `max_final_review_rounds` | `3` | Maximum final review rounds |
| `max_coding_rounds_per_coder` | `2` | Maximum coding rounds per Coder instance before it is retired and a fresh instance continues the loop |
| `max_review_rounds_per_reviewer` | `3` | Maximum review rounds per Reviewer instance before it is retired and a fresh instance of the same config continues the loop (basic and advanced reviewers count separately) |
| `checkout_root` | `../{repo}-checkouts/{branch}` | Root directory of the local project checkout |
| `untracked_include` | empty | Comma-separated ignored paths to copy from the source working copy (for example `.local/`) |
| `untracked_exclude` | empty | Comma-separated untracked paths to exclude from that copy |
| `read_only_mount_paths` | empty | Comma-separated host paths mounted read-only at `/ro/{basename}` |
| `tools_mount_paths` | empty | Comma-separated extra tool-config host paths mounted read-only |
| `git_user_name`, `git_user_email` | empty | Identity fallback when the checkout has no resolvable git identity |

**Parameters govern.** The three `max_*_review_rounds` values are passed to
the container and bound every loop; `max_coding_rounds_per_coder` and
`max_review_rounds_per_reviewer` are passed the same way and bound how many
rounds one subagent instance serves before the Manager respawns it. The
example round counts in the Manager prompt and in this manual are examples,
not defaults.

## Running

The full SOP is in [`SKILL.md`](SKILL.md). For a manual run, use the same
values everywhere. The commands below use `<skill_dir>` for this directory
(for example `skills/autonomous-pdd` in the epinoia repository, or
`.agents/skills/autonomous-pdd` in an installed project):

```bash
# 1. Clone or verify the checkout; stdout is the absolute checkout path
python3 <skill_dir>/scripts/create_project.py \
  --project-git-repo /path/to/repo --project-git-branch feature/login

# 2. Scaffold .agents/planning/feature/login; stdout is the commit message
python3 <skill_dir>/scripts/scaffold_pdd.py \
  --checkout-root /path/to/repo-checkouts/feature/login \
  --project-git-branch feature/login \
  --rough-idea-path /path/to/rough-idea.md \
  --project-git-repo /path/to/repo

# Make the initial commit in the checkout
git -C /path/to/repo-checkouts/feature/login add -A
git -C /path/to/repo-checkouts/feature/login add -f .agents/planning/feature/login
git -C /path/to/repo-checkouts/feature/login commit \
  -m "PDD project setup for feature/login"

# 3. Generate the per-run Vibe config, then launch
python3 <skill_dir>/scripts/gen_container_config.py \
  --checkout-root /path/to/repo-checkouts/feature/login \
  --project-git-branch feature/login

python3 <skill_dir>/scripts/launch_container.py \
  --checkout-root /path/to/repo-checkouts/feature/login \
  --project-git-branch feature/login \
  --project-git-repo /path/to/repo
```

The launcher prints the operator report: the container name, `docker logs -f`,
`docker exec -it … bash`, the PR summary path, the live-mount caution, and the
host-side publish commands. Follow the logs; the Manager starts at launch. When
the run ends, push from the host with the printed commands and open the PR.

## How it works

### Image

`assets/Dockerfile` starts from `debian:bookworm-slim`, installs the base
packages and a fixed unprivileged `agent` user, then installs `uv`, sdkman,
nvm with the LTS Node line, and opencode. It links `node`, `npm`, and `npx`
from nvm into `/home/agent/.local/bin` so agents can run them without
sourcing `nvm.sh`. It bakes the base skills (`pdd`, `ponytail-review`,
`codebase-summary`, and `lint-markdown`, which the other skills require) at
`/opt/skills` plus `verdict.py` and the `run_manager.py` entrypoint. The Vibe
CLI is pinned by `ARG VIBE_VERSION` and installed as the last layer; the
versions stamp at `/opt/harness-versions.txt` records Vibe, opencode, Node,
and `npx`.

### Agents

| Agent | Type | Role |
| --- | --- | --- |
| Manager | agent | Orchestrates the phases, runs `verdict.py`, and is the only committer |
| Architect | subagent | Codebase summary, idea honing, research, design, implementation plan |
| Reviewer (basic) | subagent | Early per-step code-review rounds |
| Reviewer (advanced) | subagent | Design reviews, late code-review rounds, final review |
| Coder | subagent | Implements steps and review fixes/rebuttals |

The effective tool policy is one global `[tools.*]` block in the generated
`config.toml`: Vibe 3.1.5 ignores agent-file allow/deny lists, and an
agent-level `permission` can only narrow the session's, so a per-agent
policy would silently deny work in programmatic mode. `git push`, branch
creation, and remote operations are denylisted for everyone; each agent's
shell surface beyond that is instruction-only.

### Review loops

The design review runs up to `max_design_review_rounds`; each implementation
step runs at most `floor(n/2)` basic then `n - floor(n/2)` advanced rounds,
stopping as soon as a review ships, with `n = max_impl_step_review_rounds`;
the final review runs up to `max_final_review_rounds`. A round is a review
plus the matching rebuttal/fixes. `verdict.py` decides first (`ship` on
`Verdict: Ship.` or `Looks good. Ship.`, `fix` on `Verdict: fix …` or a
numbered `Must fix` finding); if it exits 1, the Manager applies a
safety-biased judgment fallback and records it in `summary.md`. Every design
round commits its review file as `PDD design review round {n}`, even when
that round exhausts the budget; an exhausted budget then records the open
findings in `summary.md` under `PDD summary update` and proceeds to the next
phase. It never blocks forever.

**Instance respawn.** A long run would otherwise grow one subagent context
until it degrades, so the Manager retires agents and continues with fresh
instances: once a Coder instance has served `max_coding_rounds_per_coder`
coding rounds, and once a Reviewer instance has served
`max_review_rounds_per_reviewer` review rounds (basic and advanced count
separately), it is retired and a fresh instance of the same config takes
over the same loop. A limit therefore bounds one instance, not one loop: the
loop budgets bound the total, and the loop simply continues across respawns.
The final review always starts with a fresh Coder and advanced Reviewer.
Nothing passes in-context: a fresh instance reads the PDD artifacts plus
`git log` in a fixed order, and each retirement appends one
`- {agent_config} instance {ordinal} retired after {rounds} round(s)` line to
the `## Respawn log` section of `summary.md`, so respawns are visible in the
committed history. The Architect is always spawned twice, once for the
codebase summary, idea honing, and research and once for the design,
rebuttals, and implementation plan.

### State and resume

All state is in the live-mounted checkout: PDD artifacts, code, reviews,
rebuttals, and git history. The Manager commits after every phase, review
round, and implementation step, and appends `## PR summary` to `summary.md` at
the end. Pushing happens from the host.

If the session stops, **resume by re-running `launch_container.py` only** with
the same parameters. The fresh Manager reconstructs the phase from `git log`
plus `summary.md`, finishes the interrupted work, and continues. Do not re-run
`create_project.py` or `scaffold_pdd.py`. If the run directory is missing or
the parameters changed, re-run `gen_container_config.py` first.

### Host access and SELinux

The container runs as the invoking host user (`--user <uid>:<gid>`), so files
the agents create in the live checkout are owned by you, and the session can
read and write the host-owned checkout and run directory. Every bind mount
uses Docker's `:z` option so SELinux hosts can access it; `:z` is a no-op on
non-SELinux daemons, and on SELinux hosts it relabels the mounted checkout
and reference paths `container_file_t` (the standard devcontainer tradeoff).
Your host user keeps access to those paths.

### API key boundary

`launch_container.py` reads the raw key from `~/.mistral_key` (mode 600) into
its own process, and the `docker run` argv carries `--env MISTRAL_API_KEY` (the
name only), so the docker client resolves the value from the launcher's
environment. No script in this skill writes the key into the docker argv or
into a file in the run directory, and the launcher mounts no key file, so the
key is never a file inside the container. It is still a container process
environment variable (Vibe needs it to call the API), so it is visible in
`docker inspect .Config.Env` to anyone with Docker access, a shell command
inside the container can read `/proc/self/environ`, and Vibe's
DEBUG logs in the mounted run home may capture the request headers. Agent
instructions keep it out of commits; they are not a cryptographic boundary.

`~/.mistral_key` is the only intentional on-disk copy of the key, which is why
rotating it is an edit of that file: no run-directory regeneration is needed,
because the launcher reads it at every launch. The run directory is not
secret-free, though — its mounted `vibe/` home is where Vibe writes — so
before you share or archive a run, delete `{checkout_root}.run/`, or at least
its `vibe/` session logs.

### Run directory

`{checkout_root}.run/` is a sibling of the checkout, never inside it. Only its
`vibe/` subtree (config, agent files, Manager prompt, session logs, and
`export.json`) is mounted at `/home/agent/.vibe`. The host-only `params.json`
sits beside it, unmounted, so the parameter record cannot leak into the agents'
commits. The layout holds no key file: the key reaches the container as
`--env MISTRAL_API_KEY` from the launcher's environment, and its only
intentional source on disk is `~/.mistral_key` — see the DEBUG-log residual
above.

## How-to

### Get a Mistral API key

1. Open <https://chat.mistral.ai/code/extensions>.
2. Click **Advanced**.
3. Copy the Mistral key and paste it into `~/.mistral_key` as a single raw
   line, created with an editor so it never lands in the shell history.
4. Run `chmod 600 ~/.mistral_key`.

Nothing is sourced or exported: the launcher reads the file and passes the key
by name (`--env MISTRAL_API_KEY`). It exits 3 before starting the container
when the file is missing, unreadable, not mode 600, empty, more than one line,
or holds a pasted `MISTRAL_API_KEY=…` assignment instead of the raw key.

### Update the Vibe CLI

1. Bump `VIBE_VERSION` in `assets/Dockerfile` (the single source of the pin).
2. Rebuild from the epinoia repository:
   `python3 skills/autonomous-pdd/scripts/build_image.py` (the install-last
   layer reuses the cached layers below, so the rebuild is fast).
3. Run the E2E smoke suite against the new image before trusting it: from the
   epinoia repository, `make test-e2e` (or `tests/run.sh --e2e-only`).
4. Commit the bump together with the verified build.

### Install globally

From the epinoia repository, `python3 skills/autonomous-pdd/scripts/setup.py -g`
installs `~/.agents/skills/autonomous-pdd/` and
`~/.vibe/autonomous-pdd/`. Skills in `~/.agents/skills/` are discovered by
Zed, Vibe, and opencode.

### Use additional read-only references

Pass the same `read_only_mount_paths` value to `scaffold_pdd.py`,
`gen_container_config.py`, and `launch_container.py`. Each path mounts at
`/ro/{basename}` (collisions get `_2`, `_3`, …) and the container session gets
one `--add-dir` grant per entry.

### Inspect the built image

The image has its own `ENTRYPOINT`, so use `--entrypoint` for utilities:

```bash
docker run --rm --entrypoint ls autonomous-pdd:latest /opt/skills
docker run --rm --entrypoint cat autonomous-pdd:latest /opt/harness-versions.txt
```

## Scripts

| Script | Purpose |
| --- | --- |
| `scripts/setup.py` | Install the skill and harness templates; build the image |
| `scripts/build_image.py` | Build and tag the Docker image |
| `scripts/create_project.py` | SOP step 1: clone/verify the checkout, copy untracked files, resolve identity |
| `scripts/scaffold_pdd.py` | SOP step 2: create the PDD tree and `summary.md`; print the initial commit message |
| `scripts/gen_container_config.py` | SOP step 3a: write the run directory and print the environment table |
| `scripts/launch_container.py` | SOP step 3b: verify the image, start the container, print the report |
| `scripts/run_manager.py` | Baked entrypoint: start the Manager session in streaming mode |
| `scripts/verdict.py` | Deterministic review-approval parser |
| `scripts/git_identity.py`, `scripts/run_config.py` | Shared helpers (`git_identity.py` and `run_config.py` are imported by the scripts) |

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `docker image autonomous-pdd:latest not found` | Run the absolute-path `setup.py` command the launcher prints, then re-run the launcher. Check `docker info` if the build fails. |
| `MISTRAL_API_KEY is not set` | The launcher found no usable `~/.mistral_key`; the rest of the message names the problem. Get the key from <https://chat.mistral.ai/code/extensions> (**Advanced**), put it in `~/.mistral_key` as one raw line, run `chmod 600 ~/.mistral_key`, then re-run only the launcher. |
| `checkout_root is dirty` / wrong branch | Commit or stash and re-run, or fix `--checkout-root`. If `{checkout_root}.run/` exists, resume with the launcher only. |
| `no git identity` | Pass `git_user_name`/`git_user_email`, or configure them in the checkout. |
| `read_only_mount_paths entry does not exist` | Correct or remove the path; do not substitute an empty placeholder directory. |
| `the run directory was generated with different parameters` | Re-run the generator with the same branch, budgets, respawn limits, and read-only paths. |
| `unsupported harness` | Only `harness: vibe` is supported. |

### `Permission denied` on a mounted path

The launcher runs the session as your uid/gid and mounts with `:z`, so a
container user mismatch or an SELinux denial should not occur. If you see one
anyway, check that the Docker daemon uses the same user namespace as your
shell. On SELinux hosts the launcher's `:z` mounts relabel the checkout, the
run directory, the tool configs, and the read-only references
`container_file_t`; this is expected and your host user keeps access. If you
add mounts outside the launcher, give them `:z` (or `:Z` for a private
label).

## References

See [`references/references.md`](references/references.md) for the Docker CLI
and Mistral Vibe documentation links.
