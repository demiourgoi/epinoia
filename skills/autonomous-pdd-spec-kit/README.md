# autonomous-pdd-spec-kit

Run [Prompt-Driven Development](../pdd/SKILL.md) (PDD) **fully unattended**
on a repository branch — with a [spec-kit](https://github.github.io/spec-kit/)
workflow engine as the orchestrator instead of the sibling
[autonomous-pdd](../autonomous-pdd/README.md) skill's in-container Manager
agent session.

What stays exactly as in `autonomous-pdd`:

- The supervised host-side SOP: clone/verify the checkout, scaffold the PDD
  project, build/launch the Docker container. SOP step 1 runs the sibling
  skill's `create_project.py` unchanged.
- The trust boundary: remote git access, credentials, and the push stay on
  the host; inside the container git is local-only (push, branch, and remote
  operations denylisted in the baked Vibe and opencode tool policies) and
  the API key is passed as an environment variable, never a file in the
  checkout.
- The artifacts-on-disk contract: PDD artifacts, code, and git history are
  the inter-step state; commit-per-phase discipline; a human pushes the
  branch and opens the PR.

What changes:

- The Manager agent session is replaced by the `autonomous-pdd-spec-kit`
  workflow (this directory's `workflow/workflow.yml`, baked into the image
  and installed into a template spec-kit project at build time). The engine
  owns sequencing, run state, checkpoints, resume, and the review loops.
- Agent personas (Architect, Reviewer, Coder) live in `personas/*.md` and
  are referenced by step prompts; every step is a fresh CLI invocation, so
  reviewer and coder contexts are empty by construction and there are no
  respawn limits.
- Coding steps run on the `vibe` integration, review steps on `opencode`
  (per-step `integration:`), so reviewer and coder failure modes stay
  uncorrelated. The reviewer model is a parameter (`reviewer_model`),
  forwarded with `-m`; Vibe ignores the workflow `model` setting, so the
  coder runs on Vibe's active model.
- Review-round caps are workflow inputs consumed by the loop conditions,
  with the round number derived from the artifacts on disk (the count of
  review files), so the caps hold across resumes. spec-kit's
  `max_iterations` stays as a literal engine-level safety bound.
- Verdicts are machine-readable: review steps are captured
  (`capture: true`) and must end with exactly `VERDICT: READY` or
  `VERDICT: BLOCKED`; the loops branch on the captured text with
  truncation/timeout guards, so a partial capture can never read as READY.

## Requirements

- `python3` 3.11+, `git`, Docker, and `ripgrep` on the host.
- Network access for the image build and the model API. The run itself makes
  no catalog calls: the workflow, the integrations, and the spec-kit
  project template are installed at image build time.
- A raw Mistral API key in `~/.mistral_key`, mode 600. Get it from
  <https://chat.mistral.ai/code/extensions> (click **Advanced**), keep it in
  that owner-only file as one line, and never in the repository. The
  launcher reads the file itself and passes the variable by name
  (`--env MISTRAL_API_KEY`).
- The sibling `autonomous-pdd` skill in the same skills tree (the repo's
  `make install` and the image build ship both), because SOP step 1 runs
  its `create_project.py` and the image builds `FROM autonomous-pdd:latest`.

The source repository should be clean (no uncommitted tracked changes).

## Setup

Run setup from the epinoia repository checkout: the image build uses the
repository's `skills/` directory as its build context.

```bash
# Build the base image first (once), then this skill's image
python3 skills/autonomous-pdd/scripts/setup.py
python3 skills/autonomous-pdd-spec-kit/scripts/setup.py

# Install into a specific project
python3 skills/autonomous-pdd-spec-kit/scripts/setup.py /path/to/project

# Install globally: ~/.agents/skills/autonomous-pdd-spec-kit/
python3 skills/autonomous-pdd-spec-kit/scripts/setup.py -g
```

`setup.py` installs `TARGET_DIR/.agents/skills/autonomous-pdd-spec-kit/`
(or `~/.agents/skills/…` with `-g`) and calls `build_image.py`, which tags
`autonomous-pdd-spec-kit:v{VERSION}` and `autonomous-pdd-spec-kit:latest`.
Re-running setup replaces the installed directory, so files removed in a
newer version do not linger.

## Parameters

| Parameter | Default | Meaning |
| --- | --- | --- |
| `project_git_repo` | git repository containing the current directory | Local path to the target repository, or a remote URL (then `checkout_root` is required) |
| `rough_idea_path` | — (required) | Path to the rough idea markdown file |
| `project_git_branch` | — (required) | Branch to check out; also the PDD project name |
| `max_design_review_rounds` | `5` | Maximum design review rounds |
| `max_impl_step_review_rounds` | `5` | Maximum code review rounds per implementation step |
| `max_final_review_rounds` | `3` | Maximum final review rounds |
| `reviewer_model` | `mistral/zai-glm-5-3#max` | opencode model for every review step (`provider/model`, with an optional `#<effort>` suffix for the thinking level; the default matches the repo's own reviewer) |
| `coder_model` | `deepseek-v4-1-flash-1017` | Vibe active model for every coding step (the vibe adapter ignores the workflow `model` setting; the entrypoint exports `VIBE_ACTIVE_MODEL`) |
| `coder_thinking` | `max` | Vibe thinking level for every coding step, appended as `--thinking` to each `vibe -p` (dramatic quality impact; the default matches the baseline's coder preset) |
| `enable_final_gate` | `false` | Pause at a human approval gate before the final review |
| `checkout_root` | `../{repo}-checkouts/{branch}` | Root directory of the local project checkout |
| `untracked_include` | empty | Comma-separated ignored paths to copy from the source working copy |
| `untracked_exclude` | empty | Comma-separated untracked paths to exclude from that copy |
| `read_only_mount_paths` | empty | Comma-separated host paths mounted read-only at `/ro/{basename}` |
| `tools_mount_paths` | empty | Comma-separated extra tool-config host paths mounted read-only |
| `git_user_name`, `git_user_email` | empty | Identity fallback when the checkout has no resolvable git identity |

**Parameters govern.** The three `max_*_review_rounds` values bind the
workflow loops. There are no respawn-limit parameters: every step is a
fresh CLI invocation, so instance hygiene is structural.

## Running

The full SOP is in [`SKILL.md`](SKILL.md). For a manual run, use the same
values everywhere (`<skill_dir>` is this directory):

```bash
# 1. Clone or verify the checkout (sibling skill's script)
python3 ../autonomous-pdd/scripts/create_project.py \
  --project-git-repo /path/to/repo --project-git-branch feature/login

# 2. Scaffold .agents/planning/feature/login (adds run-context.md)
python3 <skill_dir>/scripts/scaffold_pdd.py \
  --checkout-root /path/to/repo-checkouts/feature/login \
  --project-git-branch feature/login \
  --rough-idea-path /path/to/rough-idea.md \
  --project-git-repo /path/to/repo

git -C /path/to/repo-checkouts/feature/login add -A
git -C /path/to/repo-checkouts/feature/login add -f .agents/planning/feature/login
git -C /path/to/repo-checkouts/feature/login commit \
  -m "PDD project setup for feature/login"

# 3. Record the parameters, then launch
python3 <skill_dir>/scripts/gen_container_config.py \
  --checkout-root /path/to/repo-checkouts/feature/login \
  --project-git-branch feature/login

python3 <skill_dir>/scripts/launch_container.py \
  --checkout-root /path/to/repo-checkouts/feature/login \
  --project-git-branch feature/login \
  --project-git-repo /path/to/repo
```

Follow with `docker logs -f <container>`. When the run ends, push from the
host with the printed commands and open the PR.

## How it works

### Image

`assets/Dockerfile` starts `FROM autonomous-pdd:latest`, so it inherits
the pinned Vibe CLI, opencode, Node/npx, uv, and the baked base skills
(`pdd`, `ponytail-review`, `codebase-summary`, `lint-markdown`). It adds the
pinned `specify-cli` (`ARG SPECIFY_CLI_VERSION`), the workflow package, the
personas, the entrypoint, and the baked harness configs. It then builds the
template spec-kit project at `/opt/specify-template`: `specify init
--integration vibe`, `specify integration install opencode
--integration-options="--configure-ignore-file"` (so opencode's glob tool
sees `.specify/**`), and `specify workflow add /opt/workflow --dev`. No
catalogs are consulted at run time.

### Entrypoint

The baked `run_workflow.py` entrypoint prepares the mounted checkout:
copy the template `.specify/` tree when missing, write the baked Vibe tool
policy to `.vibe/config.toml` and the opencode reviewer permissions to
`.opencode/opencode.json`, and exclude `.specify/`, `.vibe/`, and
`.opencode/` from commits via `.git/info/exclude` (local-only, idempotent).
It then starts `specify workflow run autonomous-pdd-spec-kit --input …`,
or resumes the saved run id when the persisted run is paused or failed. The
run id is derived from the new `.specify/workflows/runs/<run_id>/`
directory and persisted in the checkout, so a relaunch resumes instead of
duplicating.

### Workflow

| Phase | Steps | Integration |
| --- | --- | --- |
| Intake | codebase summary, idea honing, research; commit | vibe |
| Design | detailed design + plan; commit | vibe |
| Design review | do-while: round counter (shell) → review (capture) → rebuttal-if-blocked; cap `max_design_review_rounds` | opencode reviews, vibe fixes |
| Implementation | do-while: one plan step (capture, `STEP`/`DONE`) → per-step code-review do-while (cap `max_impl_step_review_rounds`) | vibe codes, opencode reviews |
| Final gate (optional) | `gate` step, headless resume with `final_gate_verdict=approve` | human |
| Final review | do-while like the design loop; cap `max_final_review_rounds` | opencode reviews, vibe fixes |
| PR summary | `## PR summary` in summary.md; commit | vibe |

Loop conditions are safe-biased: a round continues while the verdict is not
a *clean* READY (exit 0, not truncated, not timed out, ends with
`VERDICT: READY`) and another round fits the budget; an exhausted budget
appends a `PDD summary update` note to `summary.md` and proceeds, so the
run never blocks forever. The rebuttal steps commit idempotently (the
commit grammar and the exact-message check live in the run context and
personas), which absorbs the engine's at-least-once resume semantics.

### Context contract

`scaffold_pdd.py` writes `{project_dir}/run-context.md`: the parameters,
the artifact layout, the commit grammar with its idempotency rule, the
verdict contract, and the unattended preamble. Every step prompt tells its
agent to read the persona file and the run context first, so no persona or
prompt duplicates the rules and nothing passes in-context between steps.

### State and resume

All durable state is the live-mounted checkout: PDD artifacts, code, git
history, and the workflow run state (`.specify/workflows/runs/`, excluded
from commits). Completed steps are replayed without re-execution on resume;
a side effect interrupted before its checkpoint may repeat, which the
idempotent commit grammar absorbs. If the container stops, re-run
`launch_container.py` only, with the same parameters.

### Harness policies

The baked `assets/vibe-config.toml` (copied to `.vibe/config.toml`) carries
the same global tool denylist as the sibling skill: git push/branch/remote
and history-rewriting operations, destructive shell commands, and
directory-escape forms are denied for every coding step. The baked
`assets/opencode.json` (copied to `.opencode/opencode.json`) binds the
Mistral provider to `MISTRAL_API_KEY` and restricts the reviewer to
read-only git commands and writing review artifacts only. Per-step tool
policies remain a container/config-level concern, exactly as in the
sibling skill's design.

### Known divergences from autonomous-pdd

- Commit granularity is per coding action rather than per review round:
  the rebuttal/fix step commits its round's artifacts and fixes with one
  grammar message; a shipping review file is committed by the next coding
  step (or the PR-summary step).
- The two-reviewer split (basic/advanced) is collapsed into one reviewer
  persona on a different harness: the adversarial diversity now comes from
  the cross-CLI dispatch, not from two model aliases.
- **Model selection is per-harness, not per-persona.** The baseline gives
  each Vibe agent its own `active_model` alias with its own thinking level
  (architect `mistral-large-4-0`/`high`, coder
  `deepseek-v4-1-flash-1017`/`max`, reviewers `zai-glm-5-3` and
  `mistral-large-4-0`/`max`). The spec-kit vibe adapter drops the
  workflow's per-step `model` setting and provides no per-step flag
  channel, so this skill sets **one** model (`coder_model`, via
  `VIBE_ACTIVE_MODEL`) and **one** thinking level (`coder_thinking`, via
  the adapter's `SPECKIT_INTEGRATION_VIBE_EXTRA_ARGS` → `--thinking`) for
  every vibe step, and the reviewer's model plus effort via
  `reviewer_model` (`#max` suffix). Per-persona model splits on Vibe would
  need an upstream adapter feature (per-step extra args or honoring
  `--model`); until then the defaults mirror the baseline's dominant
  choices so the thinking level is never left to Vibe's default.
- The image layering requires the sibling skill's base image; the two
  skills share the checkout contract by running the same
  `create_project.py`.
- The workflow definition was validated with spec-kit's own
  `validate_workflow` (and `max_iterations` accepts only literal ints,
  hence the generous safety caps with the real budgets in the conditions),
  and the shipped prototype went through post-hoc ponytail review rounds
  (design review rounds 1-2 and per-step code reviews, in this repo's
  `.agents/planning/autonomous-pdd-spec-kit/`), but a full unattended
  end-to-end run against a live repo — the rough idea's success criterion —
  has not yet been executed and recorded.

## How-to

### Update the pinned tools

1. Bump `SPECIFY_CLI_VERSION` in `assets/Dockerfile` (or `VIBE_VERSION` in
   the sibling skill's Dockerfile, then rebuild the base image first).
2. Rebuild: `python3 skills/autonomous-pdd-spec-kit/scripts/build_image.py`.
3. Run the E2E checks against the new image before trusting it.
4. Commit the bump together with the verified build.

### Add the human gate for one project

Pass `--enable-final-gate` to `scaffold_pdd.py`,
`gen_container_config.py`, and `launch_container.py`. The workflow pauses
before the final review, and the pause stops the container, so approval
happens by re-running `launch_container.py` with the same parameters plus
`--final-gate-verdict approve`: the entrypoint resumes the paused run and
forwards the verdict (the gate message names the run id for inspection).
A rejection aborts the run.

### Inspect a run from inside the container

```bash
docker exec -it <container> specify workflow status
docker exec -it <container> specify workflow status <run_id>
```

## Scripts

| Script | Purpose |
| --- | --- |
| `scripts/setup.py` | Install the skill (checks the sibling skill); build the image |
| `scripts/build_image.py` | Build and tag the Docker image (requires the base image) |
| `scripts/scaffold_pdd.py` | SOP step 2: create the PDD tree, `run-context.md`, and `summary.md`; print the initial commit message |
| `scripts/gen_container_config.py` | SOP step 3a: write `params.json`; print the environment table |
| `scripts/launch_container.py` | SOP step 3b: verify the image and run directory, start the container, print the report |
| `scripts/run_workflow.py` | Baked entrypoint: prepare the checkout, start or resume the workflow run |
| `scripts/git_identity.py`, `scripts/run_config.py` | Shared helpers |

## Troubleshooting

See [`SKILL.md`](SKILL.md) for the full list. The most common cases:

| Symptom | Fix |
| --- | --- |
| `docker image autonomous-pdd-spec-kit:latest not found` | Run the `setup.py` command the launcher prints; build the sibling base image first if that is what the error names. |
| `the run directory was generated with different parameters` | Re-run `gen_container_config.py` with the same parameters you pass to the launcher. |
| The run is waiting at the final gate | Approve with the resume command in the gate message, or re-launch: the entrypoint resumes the paused run. |
| The reviewer model is rejected | Pass a `provider/model` the Mistral API key can serve as `--reviewer-model`. |

## References

See [`references/references.md`](references/references.md) for the Docker,
Mistral Vibe, opencode, and spec-kit documentation links.
