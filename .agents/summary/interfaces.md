# Interfaces

<!-- tags: interfaces, cli, contracts -->

## Command-line interfaces

### `skills/autonomous-pdd/scripts/*.py`

All host-side scripts are Python 3.11+ standard library only. They share a stdout/stderr discipline: stdout carries the result (a path, a commit message, an env table, or the operator report), while progress, hints, and errors go to stderr. Exit codes are consistent: `0` success, `2` bad parameters or a failed guard, `3` a missing tool, an incomplete installation, an unusable `~/.mistral_key`, or a failed external command.

```text
setup.py [-g] [-harness HARNESS] [TARGET_DIR]
build_image.py
create_project.py --project-git-branch BRANCH [--project-git-repo REPO]
    [--checkout-root DIR] [--untracked-include CSV] [--untracked-exclude CSV]
    [--git-user-name NAME] [--git-user-email EMAIL]
scaffold_pdd.py --checkout-root DIR --project-git-branch BRANCH
    --rough-idea-path FILE [--project-git-repo REPO] [--harness HARNESS]
    [--max-design-review-rounds N] [--max-impl-step-review-rounds N]
    [--max-final-review-rounds N] [--max-coding-rounds-per-coder N]
    [--max-review-rounds-per-reviewer N] [--untracked-include CSV]
    [--untracked-exclude CSV] [--read-only-mount-paths CSV]
    [--tools-mount-paths CSV] [--git-user-name NAME] [--git-user-email EMAIL]
gen_container_config.py --checkout-root DIR --project-git-branch BRANCH
    [--harness HARNESS] [--max-design-review-rounds N]
    [--max-impl-step-review-rounds N] [--max-final-review-rounds N]
    [--max-coding-rounds-per-coder N] [--max-review-rounds-per-reviewer N]
    [--read-only-mount-paths CSV]
launch_container.py --checkout-root DIR --project-git-branch BRANCH
    [--project-git-repo REPO] [--harness HARNESS]
    [--max-design-review-rounds N] [--max-impl-step-review-rounds N]
    [--max-final-review-rounds N] [--max-coding-rounds-per-coder N]
    [--max-review-rounds-per-reviewer N] [--read-only-mount-paths CSV]
    [--tools-mount-paths CSV] [--git-user-name NAME] [--git-user-email EMAIL]
run_manager.py
verdict.py <review-file>
```

| Script | Contract |
| --- | --- |
| `setup.py` | Installs the skill to `TARGET_DIR/.agents/skills/autonomous-pdd/` (or `~/.agents/skills/…` with `-g`) and the harness templates to `TARGET_DIR/.vibe/autonomous-pdd/` (or `~/.vibe/…`), then calls `build_image.py`. Re-running replaces those two directories. `-harness` accepts only `vibe`. |
| `build_image.py` | Builds with `skills/` as the Docker context and `assets/Dockerfile` as the recipe; tags `autonomous-pdd:v{VERSION}` and `autonomous-pdd:latest`; prints the tags on stdout. The Vibe pin lives in the Dockerfile `ARG`, not in this script. |
| `create_project.py` | Clones (`git clone --no-local`) or verifies the checkout, checks out or creates the branch, initializes submodules, copies untracked files, and resolves the git identity. Prints the absolute checkout path. Exit 2 for a dirty source/checkout, wrong branch, invalid branch, or failed git operation; exit 3 for a missing tool or unresolved identity. |
| `scaffold_pdd.py` | Creates `{checkout_root}/.agents/planning/{branch}/` with `research/`, `design/`, `implementation/`, `rough-idea.md`, `idea-honing.md`, and `summary.md` (starting with `## Project parameters`, which records every parameter, including the three review budgets and the two instance respawn limits). Prints the initial commit message. Validates everything before any side effect. |
| `gen_container_config.py` | Writes `{checkout_root}.run/`: `vibe/config.toml`, `vibe/agents/*.toml`, `vibe/manager-prompt.md`, and host-only `params.json`. Never reads `MISTRAL_API_KEY` and writes no key file; an `env.txt` left by an older version is unlinked on regeneration. Prints the env-var table for `docker run`. |
| `launch_container.py` | Verifies Docker, the image, `~/.mistral_key`, the generated run directory, the mounts, and the git identity; deletes a stale `env.txt` left by an older version; refuses parameters that differ from `params.json`; sanitizes the container name from the branch; starts the container detached as the host uid/gid with `:z` mounts and `--env MISTRAL_API_KEY`; prints the operator report. |
| `run_manager.py` | Container entrypoint. Reads `PDD_CHECKOUT` (default `/workspace`) and `PDD_RO_PATHS`, changes to the checkout, and execs `vibe --agent pdd-manager --trust --output streaming --add-dir /opt/skills … --output-dir /home/agent/.vibe --prompt-file /home/agent/.vibe/manager-prompt.md --max-turns 400`. Exit 3 before exec; Vibe's exit codes propagate. |
| `verdict.py` | Prints exactly `ship` or `fix` on stdout and exits 0; exits 1 when the review has no parseable signal; exits 2 on a usage error. |

### `skills/autonomous-pdd-spec-kit/scripts/*.py`

The same stdout/stderr discipline and exit-code convention as the sibling
skill's scripts (0 success, 2 bad parameters or a failed guard, 3 a missing
tool, an incomplete installation, an unusable `~/.mistral_key`, or a failed
external command).

```text
setup.py [-g] [TARGET_DIR]
build_image.py
scaffold_pdd.py --checkout-root DIR --project-git-branch BRANCH
    --rough-idea-path FILE [--project-git-repo REPO]
    [--max-design-review-rounds N] [--max-impl-step-review-rounds N]
    [--max-final-review-rounds N] [--reviewer-model MODEL]
    [--coder-model MODEL] [--coder-thinking LEVEL] [--enable-final-gate]
    [--untracked-include CSV] [--untracked-exclude CSV]
    [--read-only-mount-paths CSV] [--tools-mount-paths CSV]
    [--git-user-name NAME] [--git-user-email EMAIL]
gen_container_config.py --checkout-root DIR --project-git-branch BRANCH
    [--max-design-review-rounds N] [--max-impl-step-review-rounds N]
    [--max-final-review-rounds N] [--reviewer-model MODEL]
    [--coder-model MODEL] [--coder-thinking LEVEL] [--enable-final-gate]
    [--read-only-mount-paths CSV]
launch_container.py --checkout-root DIR --project-git-branch BRANCH
    [--project-git-repo REPO] [--max-design-review-rounds N]
    [--max-impl-step-review-rounds N] [--max-final-review-rounds N]
    [--reviewer-model MODEL]
    [--coder-model MODEL] [--coder-thinking LEVEL] [--enable-final-gate]
    [--final-gate-verdict VERDICT] [--read-only-mount-paths CSV]
    [--tools-mount-paths CSV] [--git-user-name NAME] [--git-user-email EMAIL]
run_workflow.py
```

| Script | Contract |
| --- | --- |
| `setup.py` | Installs the skill to `TARGET_DIR/.agents/skills/autonomous-pdd-spec-kit/` (or `~/.agents/skills/…` with `-g`) after verifying the sibling `autonomous-pdd` skill, then calls `build_image.py`. |
| `build_image.py` | Builds with `skills/` as the Docker context and `assets/Dockerfile` as the recipe, `FROM autonomous-pdd:latest`; tags `autonomous-pdd-spec-kit:v{VERSION}` and `autonomous-pdd-spec-kit:latest`. Exits 3 when the base image is missing, naming the sibling skill's `setup.py`. |
| `scaffold_pdd.py` | Creates the same PDD tree as the sibling's scaffold plus the `run-context.md` step contract; `summary.md` records the spec-kit parameter set (budgets, reviewer model, gate flag; no harness or respawn parameters). Prints the initial commit message. |
| `gen_container_config.py` | Writes only `{checkout_root}.run/params.json` and prints the env-var table; removes a stale `env.txt` or sibling-skill `vibe/` tree. The workflow, personas, and harness configs are baked into the image. |
| `launch_container.py` | Same verification, drift-guard, mount, and key-by-name contract as the sibling's launcher, against the `autonomous-pdd-spec-kit` image; the report adds the workflow status/resume hints. The stale-layout cleanup (`env.txt`, sibling `vibe/`) runs on launch as well as on regeneration, so a launcher-only resume cannot leave a pre-`avoid-env-txt-file` key copy beside the checkout. `--final-gate-verdict` (default empty) forwards a gate approval on a re-launch; it is deliberately not part of `params.json` or the drift guard, because an approval does not change what the run does. |
| `run_workflow.py` | Baked container entrypoint. Copies the template `.specify/` into the checkout when missing, writes `.vibe/config.toml` and `.opencode/opencode.json` from the baked harness configs, appends `.specify/`, `.vibe/`, and `.opencode/` to `.git/info/exclude`, then runs `specify workflow run autonomous-pdd-spec-kit --input …` or resumes the saved run id (persisted under `.specify/`) when its status is paused or failed. |

SOP step 1 runs the sibling skill's `create_project.py` unchanged; its
contract is the previous section's.

### `skills/ponytail-review-pdd/scripts/run-review.sh`

The main review orchestration entry point. It validates the request, computes the diff for code subjects, selects the next review revision, builds the prompt, and launches opencode.

```text
run-review.sh --project-dir DIR --subject SUBJECT [options]

Required:
  --project-dir DIR     PDD project directory
  --subject SUBJECT     tech-design | code-uncommitted | code-commits | final-pdd-review

Options:
  --step N              implementation plan step (required for code subjects, invalid otherwise)
  --start-commit REF    first commit of the range (required for code-commits)
  --end-commit REF      last commit of the range (default HEAD; code-commits only)
  --model MODEL         opencode model in provider/model form (default: agent frontmatter)
  --reasoning-effort E  variant appended as #E (default: agent frontmatter; empty = no variant)
  --dry-run             validate and print the plan and prompt without side effects
  -h, --help            print usage
```

Contract:

- **Exit 0** — success (`--dry-run` prints the resolved plan; a real run prints the review report).
- **Exit 1** — any validation, setup, or opencode failure. Errors go to stderr.
- **Stdout on a real run** — only the review file content. Everything else (review/diff/log paths, heartbeats, errors) goes to stderr.
- **Side effects on a real run** — writes `{project_dir}/changes-{UUID}.diff` for code subjects, writes/overwrites `{review_file}` via opencode, and writes `{review_file base}.log` with the full transcript.
- **Side effects on `--dry-run`** — none; no diff is computed and no review file is created.

Validation performed before any side effect:

- subject is one of the four values;
- `--step` only with code subjects and a positive integer;
- `--start-commit`/`--end-commit` only with `code-commits`, and `--start-commit` is mandatory there;
- project directory exists;
- `design/detailed-design.md` exists for `tech-design` and `final-pdd-review`;
- `implementation/plan.md` exists and contains a `Step {I}:` heading for code subjects;
- `git` and `opencode` are installed and the current directory is inside a git work tree;
- the reviewer agent is installed at or above the git root, and its read-only permissions are configured (project agent only).

### `skills/ponytail-review-pdd/scripts/compute-diff.sh`

```text
compute-diff.sh --mode uncommitted --out FILE
compute-diff.sh --mode commits --start REF --end REF --out FILE
```

- Prints the diff file path on success.
- `uncommitted` includes tracked changes against `HEAD` (staged + unstaged) and untracked files as new-file diffs.
- Excludes review machinery: `changes-*.diff`, `*-review-rev*.md`, and `*-review-rev*.log`.
- `commits` requires both refs, verifies they resolve to commits, and writes `git diff START..END`.
- Exit 1 on errors (missing git, not a work tree, unknown refs, empty diff); exit 2 on missing `--mode`/`--out`. An empty diff removes the output file and fails.

### `bin/agent-sop-to-skill.sh`

```text
agent-sop-to-skill.sh <skill-name>
```

Runs `uvx strands-agents-sops skills --sop-paths skills/<name> --output-dir <temp>` and copies the generated tree into `skills/<name>/`, overwriting existing generated files. Leaves `*.sop.md` sources in place and prints a reminder about `SKILL.md` review, LICENSE sidecars, and notices. Exit 2 on wrong argument count, 1 when the skill directory is missing.

### `.agents/skills/agent-sop-author/validate-skill.py`

```text
validate-skill.py <path-to-skill-directory>
```

Checks: `SKILL.md` exists; YAML frontmatter is present; `name` and `description` exist; `name` matches the directory, uses kebab-case, and is at most 64 characters; `description` is at most 1024 characters; Overview, Parameters, Steps, numbered sub-steps, and Constraints sections exist; RFC 2119 keywords appear. It then runs the authoritative `uvx --from skills-ref agentskills validate <dir>`. Exit 0 only when there are no errors (warnings are allowed).

### `make` targets

| Target | Interface |
| --- | --- |
| `make install` | `TARGET_DIR` selects the destination (default: caller's `PWD`). Copies `skills/` to `TARGET_DIR/.agents/skills/`, `.opencode/` to the git root of `TARGET_DIR`, and `.vibe/` to `TARGET_DIR`. Exits 2 for missing/self targets. |
| `make test` | Runs the Python quality gates (`lint`, `typecheck`) and `tests/run.sh` (hermetic suites only). |
| `make test-e2e` | Runs the Python gates and `tests/run.sh --e2e` (hermetic plus live suites). |
| `make lint` | `uvx ruff check` and `uvx ruff format --check` over `skills/autonomous-pdd/scripts`. |
| `make format` | Applies `uvx ruff format` to the same scripts. |
| `make typecheck` | `uvx mypy --python-version 3.11` over the same scripts. |
| `make help` | Lists targets parsed from the Makefile comments. |

### `tests/run.sh`

```text
tests/run.sh              # hermetic suites
tests/run.sh --e2e        # hermetic plus e2e
tests/run.sh --e2e-only   # only e2e
tests/run.sh --help
```

Exit 0 when every selected suite passes; 1 when any fails or no suites exist; 2 on unknown options. A suite is any `test-*.sh` file under `tests/`; basenames starting with `test-e2e` are treated as live tests.

### `.github/workflows/tests.yml`

Runs on every pull request and every push to `main`. Two jobs: `skills-repo` installs `uv` and runs `make test` (with a no-op `opencode` stub on `PATH` for the hermetic suites), and `aletheia` runs `make install` and `make test` in `aletheia/`. Live e2e suites are not run in CI.

## Agent interfaces

### opencode agent contract

`.opencode/agents/ponytail-review-readonly.md` frontmatter:

| Field | Value |
| --- | --- |
| `description` | Read-only reviewer for PDD artifacts; writes only its review file |
| `mode` | `primary` |
| `model` | `mistral/zai-glm-5-3#max` (the single source of truth for `run-review.sh`) |

Invocation contract: `opencode run --agent ponytail-review-readonly --model <selector> <prompt>`. The script passes the prompt as one argument; it never adds `--auto`, `--thinking`, or log flags.

The prompt always contains the review task, the review file path, the PDD project path, the relevant context files, and the statement that all paths are relative to the repository root.

### opencode permissions contract

`.opencode/opencode.json` defines an ordered permission table under `agents.ponytail-review-readonly.permissions`. Each entry is `{action, resource, effect}`:

- **edit** — denied for `*`, allowed for `*-review-rev*.md`.
- **shell** — denied for `*`, allowed only for explicit read-only git subcommands.
- **read** — allowed, except `*.env`/`*.env.*` ask; `*.env.example` allowed.
- **glob/grep/webfetch/websearch/external_directory** — allowed.
- **subagent/execute/question** — denied.

`run-review.sh` considers the agent configured if this file names the agent, or if the agent Markdown has a `permissions:` frontmatter block.

### Vibe agent contract

`.vibe/agents/ponytail-reviewer.toml` uses the top-level agent keys:

| Field | Value |
| --- | --- |
| `agent_type` | `agent` |
| `display_name` | `Ponytail reviewer` |
| `description` | Read-only agent for code and tech design reviews |
| `instructions` | Loads the `ponytail-review` skill; forbids edits except `.review.md` |
| `safety` | `neutral` |
| `enabled_tools` | `read_file`, `todo`, `ask_user_question`, `skill`, `bash`, `write_file` |
| `active_model` | `reviewer` (resolves to the `[[models]]` alias in `.vibe/config.toml`) |

Tool blocks:

- `[tools.bash]` — `permission = "ask"`, an allowlist of read-only discovery commands, and a denylist that blocks mutation and file-slicing/search commands (`cat`, `grep`, `sed`, `awk`, `rm`, …).
- `[tools.write_file]` — `permission = "ask"`, allowlist `**/.review.md`, `outside_workdir = "deny"`.

### autonomous-pdd generated configuration contract

`{checkout_root}.run/vibe/config.toml` declares five `[[models]]` entries and one global tool policy:

| Alias | Model | Thinking | Notes |
| --- | --- | --- | --- |
| `manager` | `deepseek-v4-1-flash-1017` | `max` | Manager |
| `architect` | `mistral-large-4-0` | `high` | Architect |
| `reviewer-advanced` | `zai-glm-5-3` | `max` | 1M context, 800k compaction threshold |
| `reviewer-basic` | `mistral-large-4-0` | `max` | Early code-review rounds |
| `coder` | `deepseek-v4-1-flash-1017` | `max` | Coder |

The global `[tools.*]` block allows `read_file`, `write_file`, `edit`, `skill`, `todo`, `agents_spawn`, and `bash` with `outside_workdir = "deny"` on file tools. The bash denylist blocks remote git operations, branch changes, history rewriting, directory escapes (`cd`, `pushd`, `git -C`, `--git-dir`, `--work-tree`), destructive shell commands, and `sed`/`awk`. The agent files reference the aliases through `active_model` and carry no per-agent tool blocks.

### autonomous-pdd container mount contract

`launch_container.py` builds the mount table as `(host_path, container_path, mode)` triples and appends Docker's `:z` option to every bind mount:

| Container path | Mode | Source |
| --- | --- | --- |
| `/workspace` | rw | `checkout_root` |
| `/home/agent/.vibe` | rw | `{checkout_root}.run/vibe` |
| `/ro/{basename}` | ro | Each `read_only_mount_paths` entry; basename collisions get `_2`, `_3`, … |
| `/home/agent/.npmrc`, `.gitconfig`, `.cargo`, `.gradle` | ro | Host home entries, when present |
| `/home/agent/.m2` | rw | Host Maven cache, when present |
| Host path under `/home/agent/` | ro | Each `tools_mount_paths` entry, when present |

The container runs as the invoking host uid/gid (`--user <uid>:<gid>`), and the API key reaches it through `--env MISTRAL_API_KEY`, a name the docker client resolves from `launch_container.py`'s environment (loaded from `~/.mistral_key`, mode 600). The `docker run` argv therefore carries no key value, no key file is mounted or written, and `docker inspect` `.Config.Env` still shows the value. The launcher accepts only a regular file with mode exactly 600 holding one raw key line (a leading UTF-8 BOM is ignored) and exits 3 before docker runs when the file is missing, unreadable, empty, multi-line, or holds a `MISTRAL_API_KEY=…` assignment.

### aletheia MCP contract (subproject `aletheia/`)

Five stdio MCP tools (JSON string results; every baseline-related result carries the live review `url`):

| Tool | Contract |
| --- | --- |
| `record_baseline(paths)` | Snapshot pre-change content; missing files become creation markers; starts the loopback review server on first use |
| `get_change_status()` | Live drift poll: one read per baseline path, no contents in the payload |
| `remove_from_baseline(paths)` | Approve: adopt the working directory, end review |
| `rollback_to_baseline(paths)` | Reject: restore baseline content atomically (delete created files), end review |
| `edit(file_path, old_string, new_string, replace_all=False)` | Exact-string edit of existing files (unique match unless `replace_all`; `new_string` must differ) **or whole-file creation when the file does not exist and `old_string` is empty**; parent directories are never created; trusted-root confinement (git root of the CWD at server start); automatic baseline registration on first change |

Host configuration (Vibe `config.toml`): add the `[[mcp_servers]]` stdio entry (`uvx --from aletheia aletheia`) and force file changes through the tool with

```toml
disabled_tools = ["edit", "write_file"]
# or: [tools.edit] permission = "never" + [tools.write_file] permission = "never"
```

Vibe prefixes MCP tools with the server name (`aletheia_edit`), so the built-ins can be disabled without touching it. Web API: `GET /api/review` (full payload), `GET /api/status`, `POST /api/approve|/api/reject|/api/save-edit`.

### Vibe model preset contract

`.vibe/config.toml` declares one `[[models]]` entry: `name = "zai-glm-5-3"`, `provider = "mistral"`, `alias = "reviewer"`, `thinking = "max"`, `max_context_length = 1000000`, `auto_compact_threshold = 800000`. The agent references the alias, not the model name.

## File contracts

- **PDD project**: `rough-idea.md`, `idea-honing.md`, `research/`, `design/detailed-design.md`, `implementation/plan.md`, `summary.md`.
- **Review files**: `design/detailed-design-review-rev{J}.md`, `implementation/step-{I}-review-rev{J}.md`, `summary-review-rev{J}.md`; `{J}` starts at 1 and is the first free revision.
- **Transcripts**: same path as the review file with `.md` replaced by `.log`.
- **Diffs**: `{project_dir}/changes-{UUID}.diff`.
- **Codebase summary**: the review script looks for `{project_dir}/../../summary/index.md` and, when present, tells the reviewer to read it first.
- **Skill directories**: `skills/<name>/SKILL.md` with matching frontmatter `name`; deterministic logic in `scripts/`.
- **autonomous-pdd run directory**: `{checkout_root}.run/` with `vibe/` (mounted) and `params.json` (host-only). It holds no key file: the raw key lives in `~/.mistral_key` (mode 600) and reaches the container as the name-only `--env MISTRAL_API_KEY`.
- **autonomous-pdd commit grammar**: `PDD project setup for {branch}`, `PDD design for {branch}`, `PDD design review round {n}`, `PDD implementation plan for {branch}`, `PDD implementation step {m}`, `PDD code review step {m} round {n}`, `PDD final review round {n}`, `PDD summary update`.

## Environment variables

| Variable | Used by |
| --- | --- |
| `TARGET_DIR` | `make install` destination |
| `PWD` | Default `TARGET_DIR`; also used by tests to simulate an outside-repository install |
| `XDG_CONFIG_HOME` | Fallback location for a globally installed opencode agent |
| `E2E_MODEL`, `E2E_REASONING_EFFORT` | Live opencode smoke tests |
| `UV_CACHE_DIR`, `UV_TOOL_DIR`, `UV_TOOL_BIN_DIR` | Sandboxed `uvx` runs (documented in the validation and compliance skills) |
| `MISTRAL_API_KEY` | `launch_container.py` (loads it from `~/.mistral_key`, then passes only the name; `gen_container_config.py` never reads it). The autonomous-pdd e2e suite unsets any ambient value and reads that key file instead |
| `PDD_PROJECT_DIR`, `PDD_CHECKOUT`, `PDD_BRANCH` | Container session paths |
| `PDD_RO_PATHS` | Comma-separated read-only reference directories; each becomes an `--add-dir` grant |
| `PDD_MAX_DESIGN_REVIEW_ROUNDS`, `PDD_MAX_IMPL_STEP_REVIEW_ROUNDS`, `PDD_MAX_FINAL_REVIEW_ROUNDS` | Review budgets passed to the Manager (autonomous-pdd) or to the workflow inputs (autonomous-pdd-spec-kit) |
| `PDD_MAX_CODING_ROUNDS_PER_CODER`, `PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER` | Instance respawn limits passed to the Manager (rounds one Coder or Reviewer instance serves before it is retired; the basic and advanced reviewers count separately) |
| `GIT_AUTHOR_NAME`, `GIT_AUTHOR_EMAIL`, `GIT_COMMITTER_NAME`, `GIT_COMMITTER_EMAIL` | Commit identity fallback set by `launch_container.py` |
| `VIBE_VERSION` | Docker build arg pinning the Vibe CLI |
| `SPECIFY_CLI_VERSION` | Docker build arg pinning `specify-cli` in the autonomous-pdd-spec-kit image |
| `PDD_REVIEWER_MODEL`, `PDD_ENABLE_FINAL_GATE` | autonomous-pdd-spec-kit workflow inputs (opencode reviewer model with its `#<effort>` suffix; optional pre-final-review human gate) |
| `PDD_VIBE_MODEL`, `PDD_VIBE_THINKING` | The coding steps' Vibe active model and thinking level |
| `VIBE_ACTIVE_MODEL`, `SPECKIT_INTEGRATION_VIBE_EXTRA_ARGS` | Set inside the container by `run_workflow.py` from the `PDD_VIBE_*` values; the vibe adapter drops per-step models, so `VIBE_ACTIVE_MODEL` selects the model and `--thinking <level>` rides the extra-args channel into every `vibe -p` |
| `PDD_FINAL_GATE_VERDICT` | autonomous-pdd-spec-kit gate approval, set by `launch_container.py` from `--final-gate-verdict` and forwarded by the entrypoint only when non-empty (a gate pause stops the container, so approval travels through the resume path) |
| `E2E_TIMEOUT_SECS`, `E2E_KEEP_CONTAINER` | autonomous-pdd live suite wall-clock bound and container cleanup |
