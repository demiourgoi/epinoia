# Components

<!-- tags: components, responsibilities -->

## Component map

| Component | Responsibility | Key files |
| --- | --- | --- |
| `autonomous-pdd` skill | Runs PDD unattended in a Docker container with a Vibe Manager/subagent topology | `skills/autonomous-pdd/SKILL.md`, `README.md`, `scripts/*.py`, `assets/Dockerfile`, `harness/vibe/` |
| `autonomous-pdd-spec-kit` skill | Runs PDD unattended with a spec-kit workflow engine as the orchestrator (coder on Vibe, reviewer on opencode) | `skills/autonomous-pdd-spec-kit/SKILL.md`, `workflow/workflow.yml`, `personas/`, `scripts/*.py`, `assets/Dockerfile` |
| `ponytail-review-pdd` skill | Orchestrates a read-only review of a PDD artifact | `skills/ponytail-review-pdd/SKILL.md`, `scripts/run-review.sh`, `scripts/compute-diff.sh` |
| `pdd` skill | Guides a project from rough idea to requirements, research, detailed design, and implementation plan | `skills/pdd/SKILL.md` |
| `codebase-summary` skill | Generates this knowledge base and a consolidated `AGENTS.md` | `skills/codebase-summary/SKILL.md` |
| `edenai-zed-config` skill | Generates one Zed `settings.json` model entry from Zed docs and the LiteLLM catalog | `skills/edenai-zed-config/SKILL.md` |
| `mistral-vibe-cli` skill | Delegates bounded coding tasks to the Vibe CLI in programmatic mode | `skills/mistral-vibe-cli/SKILL.md` |
| `ponytail-review` skill | Upstream review methodology, shipped verbatim | `skills/ponytail-review/SKILL.md`, `LICENSE` |
| opencode reviewer | Read-only review agent and its permissions | `.opencode/agents/ponytail-review-readonly.md`, `.opencode/opencode.json`, `.opencode/agents/LICENSE` |
| Vibe reviewer | Equivalent read-only reviewer for Mistral Vibe | `.vibe/agents/ponytail-reviewer.toml`, `.vibe/config.toml` |
| `agent-sop-author` | Development skill that creates and validates new skills | `.agents/skills/agent-sop-author/SKILL.md`, `validate-skill.py`, `assets/` |
| `update-third-party-notices` | Development skill that records reused third-party content | `.agents/skills/update-third-party-notices/SKILL.md` |
| SOP converter | Converts `*.sop.md` sources into an Agent Skills directory | `bin/agent-sop-to-skill.sh` |
| Installer | Copies skills and agent configs into a target project | `Makefile` (`install` target) |
| Test harness | Discovers and runs shell suites; provides assertions and fixtures | `tests/run.sh`, `tests/lib.sh`, `tests/skills/*/lib.sh` |
| Test suites | Verify install placement, diff computation, orchestrator behavior, autonomous-pdd scripts, and live sessions | `tests/test-install.sh`, `tests/skills/*/test-*.sh` |
| Python quality gates | Lint, format-check, and type-check the skills' Python scripts (one mypy run per scripts directory) | `Makefile` (`lint`, `format`, `typecheck`), `uvx ruff`, `uvx mypy` |
| CI workflow | Runs the Python gates, hermetic suites, and aletheia tests | `.github/workflows/tests.yml` |
| aletheia MCP server | Baseline-aware change review for terminal coding agents (stdio MCP + loopback web GUI) | `aletheia/src/aletheia_mcp/`, `aletheia/webui/`, `aletheia/tests/` |
| Compliance artifacts | Record licenses, provenance, and per-file SPDX metadata | `LICENSES/`, `LICENSE`, `REUSE.toml`, `THIRD-PARTY-NOTICES.md` |

## Distributable skills (`skills/`)

### `autonomous-pdd`

The only component with a container runtime. It reproduces the `pdd` process without a human: a supervised host SOP clones the target repository, scaffolds the PDD project, generates a per-run Vibe configuration, and launches a Docker container whose Manager agent drives the phases.

| Part | Responsibility | Key files |
| --- | --- | --- |
| SOP | Host-side steps, parameters, pitfalls, examples, troubleshooting | `SKILL.md`, `README.md` |
| Checkout | Clone (`git clone --no-local`), branch selection, untracked copy, git identity | `scripts/create_project.py`, `scripts/git_identity.py` |
| Scaffold | Create `.agents/planning/{branch}/` and `summary.md`; print the setup commit message | `scripts/scaffold_pdd.py` |
| Run configuration | Write `{checkout_root}.run/` (`vibe/` config, agents, prompt; host-only `params.json`; no key file) | `scripts/gen_container_config.py`, `scripts/run_config.py` |
| Launch | Verify image/key/run directory, build mounts, start the container, print the operator report | `scripts/launch_container.py` |
| Image | `debian:bookworm-slim`, unprivileged `agent` user, uv/sdkman/nvm/opencode, baked skills, pinned Vibe | `assets/Dockerfile`, `scripts/build_image.py` |
| Entrypoint | Start the Manager session in streaming mode with `--add-dir` grants | `scripts/run_manager.py` |
| Approval parser | Deterministic `ship`/`fix` verdict from a review file | `scripts/verdict.py` |
| Harness templates | Generated `config.toml`, Manager prompt, and five agent files | `harness/vibe/config.toml.tpl`, `manager-prompt.md.tpl`, `agents/*.toml.tpl` |
| Installer | Install the skill and templates; build the image | `scripts/setup.py` |

The generated agent topology:

| Agent | Type | Role | Model alias |
| --- | --- | --- | --- |
| `pdd-manager` | agent | Orchestrates phases, runs `verdict.py`, only committer | `manager` |
| `pdd-architect` | subagent | Codebase summary, idea honing, research, design, plan | `architect` |
| `pdd-reviewer-basic` | subagent | Early per-step code-review rounds | `reviewer-basic` |
| `pdd-reviewer-advanced` | subagent | Design reviews, late code-review rounds, final review | `reviewer-advanced` |
| `pdd-coder` | subagent | Implements steps and review fixes/rebuttals | `coder` |

The effective tool policy is one global `[tools.*]` block in the generated `config.toml`; the agent files carry no per-agent tool blocks because Vibe 3.1.5 ignores agent-file allow/deny lists and an agent-level `permission` can only narrow the session's. `git push`, branch creation, and remote operations are denylisted for everyone.

### `autonomous-pdd-spec-kit`

The workflow-engine variant of `autonomous-pdd`: the same host-side SOP,
trust boundary, and artifacts-on-disk contract, with the in-container Manager
session replaced by a spec-kit workflow. It depends on the sibling
`autonomous-pdd` skill (SOP step 1 runs its `create_project.py`, and the
image builds `FROM autonomous-pdd:latest`).

| Part | Responsibility | Key files |
| --- | --- | --- |
| SOP | Host-side steps, parameters, pitfalls, examples, troubleshooting | `SKILL.md`, `README.md` |
| Scaffold | Create the PDD tree, `summary.md`, and the `run-context.md` step contract | `scripts/scaffold_pdd.py` |
| Run configuration | Write the host-only `params.json` parameter record | `scripts/gen_container_config.py`, `scripts/run_config.py` |
| Launch | Verify image/key/parameters, build mounts, start the container, print the report | `scripts/launch_container.py`, `scripts/git_identity.py` |
| Image | `FROM autonomous-pdd:latest` plus pinned `specify-cli`, baked workflow/personas/entrypoint, and a build-time spec-kit template project | `assets/Dockerfile`, `scripts/build_image.py`, `scripts/setup.py` |
| Entrypoint | Copy the template, write the harness configs, exclude run infrastructure from commits, start or resume the workflow run | `scripts/run_workflow.py` |
| Workflow | Intake, design, bounded design-review loop, implementation with per-step code review, optional gate, bounded final review, PR summary | `workflow/workflow.yml` |
| Personas | Architect, Coder, Reviewer instructions read by the step prompts | `personas/*.md` |
| Harness configs | Baked Vibe tool policy and opencode reviewer permissions, copied into the checkout by the entrypoint | `assets/vibe-config.toml`, `assets/opencode.json` |

Coding steps dispatch to the `vibe` integration, review steps to
`opencode` with the `reviewer_model` input; review verdicts are captured
(`VERDICT: READY`/`VERDICT: BLOCKED`) and the loops branch on them with
truncation guards, bounded by the `max_*_review_rounds` inputs compared
against round numbers derived from the artifacts on disk.

### `ponytail-review-pdd`

The only component with executable review orchestration. It reviews one of four subjects and writes an incrementally numbered review file:

| Subject | Reviewed artifact | Review file |
| --- | --- | --- |
| `tech-design` | `design/detailed-design.md` | `design/detailed-design-review-rev{J}.md` |
| `code-uncommitted` | staged + unstaged + untracked work against `HEAD` | `implementation/step-{I}-review-rev{J}.md` |
| `code-commits` | `git diff {start}..{end}` | `implementation/step-{I}-review-rev{J}.md` |
| `final-pdd-review` | the whole codebase against the PDD project | `summary-review-rev{J}.md` |

`run-review.sh` owns validation, diff orchestration, revision selection, prompt construction, and the opencode call. `compute-diff.sh` owns the two diff modes and excludes this skill's own review machinery from uncommitted diffs. The agent does the review itself.

### `pdd`

A prose SOP with no scripts. It defines the project directory layout (`rough-idea.md`, `idea-honing.md`, `research/`, `design/detailed-design.md`, `implementation/plan.md`, `summary.md`), one-question-at-a-time requirements clarification, research checkpoints, and a test-driven implementation plan whose steps must each be demoable.

### `codebase-summary`

A prose SOP that produces `.agents/summary/` (knowledge base) and a consolidated `AGENTS.md`. It requires Mermaid diagrams, consistency and completeness review, and preservation of the human-maintained Custom Instructions section.

### `edenai-zed-config`

A prose SOP with no scripts. It fetches Zed's schema and the LiteLLM catalog, maps catalog fields to Zed fields, and emits one JSON model entry. It deliberately downloads the multi-megabyte catalog to disk instead of into context.

### `mistral-vibe-cli`

A prose SOP that delegates coding work to the Vibe CLI in programmatic mode: bounded one-shot runs (`--prompt`, `--max-turns`), session continuation (`--continue`/`--resume`), isolated worktrees, exit-code interpretation, and independent verification of the result. It documents the approval/denial behavior of headless runs and the `--trust` requirement.

### `ponytail-review`

The upstream review methodology, copied byte-identically from `DietrichGebert/ponytail` (MIT). It defines the review order (correct, safe, holds under load, tested, fast, lean) and the report format. It is not executed directly here; its derivative is the opencode agent's prompt.

## Agent definitions and configuration

### opencode reviewer

- `.opencode/agents/ponytail-review-readonly.md` — Markdown agent with frontmatter (`description`, `mode`, `model`) and the review prompt. It may write only the review file named by the task.
- `.opencode/opencode.json` — permission table for `agents.ponytail-review-readonly`. Edits and shell are denied by default; shell is allowed only for specific read-only git commands; reads, glob, grep, web fetch, and web search are allowed; subagents and questions are denied.
- `.opencode/agents/LICENSE` — MIT sidecar recording provenance and the modifications relative to the upstream skill.

### Vibe reviewer

- `.vibe/agents/ponytail-reviewer.toml` — Vibe agent that loads the `ponytail-review` skill by name, uses `active_model = "reviewer"`, enables only `read_file`, `todo`, `ask_user_question`, `skill`, `bash`, and `write_file`, and allows shell only for read-only discovery commands. It writes its report to `.review.md`.
- `.vibe/config.toml` — top-level `show_thinking_nodes` and the `reviewer` model preset: `zai-glm-5-3` via the built-in `mistral` provider, `thinking = "max"`, `max_context_length = 1000000`, `auto_compact_threshold = 800000`.

The Vibe agent references the model alias instead of hardcoding the model; changing the preset name or alias requires updating the agent's `active_model`.

### autonomous-pdd generated agents

The templates under `skills/autonomous-pdd/harness/vibe/agents/` are rendered per run into `{checkout_root}.run/vibe/agents/`. Each agent file declares `agent_type`, `display_name`, `description`, `instructions`, `enabled_tools`, and `active_model`; the Manager is the only `agent_type = "agent"`, the rest are `subagent`. The reviewer template is rendered twice (basic and advanced) with different names, descriptions, scopes, and model aliases.

Every rendered file (the Manager prompt and the five agent files) also carries the handover reading list, the fresh-instance sentence, and a `Respawn limits` line rendering the coding-round and review-round limits. The `Respawn limits` line is lifecycle context for every agent; only the Manager enforces it, because only the Manager spawns and retires subagents. The two Manager files carry the instance respawn protocol — per-config counters (a limit bounds one instance, not a loop), retirement, the forced fresh pair at the start of the final review, and the `## Respawn log` trace in `summary.md` — and keep byte-identical workflow diagrams; the Architect is spawned twice per run, first for the codebase summary, idea honing, and research, then for the design, rebuttals, and implementation plan.

## Development-only skills (`.agents/skills/`)

- `agent-sop-author` — teaches the SOP prompt structure (parameters, numbered steps, RFC 2119 constraints), requires deterministic logic in `scripts/`, and bundles the Agent Skills specification and `validate-skill.py`.
- `update-third-party-notices` — the compliance checklist: verify the upstream license, add `LICENSES/<SPDX-ID>.txt`, keep verbatim copies byte-identical, add `LICENSE` sidecars for modified derivatives, update `THIRD-PARTY-NOTICES.md` and `REUSE.toml`, and finish with `uvx reuse lint`.

## aletheia (subproject)

A FastMCP stdio server with an in-process loopback HTTP review server (OS-assigned free port, constant URL), bundled React GUI served at `/review`, and one in-memory `BaselineStore` per process (state lives with the agent conversation).

| Subsystem | Responsibility | Key files |
| --- | --- | --- |
| MCP tools | `record_baseline`, `get_change_status`, `remove_from_baseline`, `rollback_to_baseline`, `edit` | `src/aletheia_mcp/server/tools/` |
| Review service | The seam between tools/HTTP and the review core; trusted root, per-process singleton | `src/aletheia_mcp/review/service.py` |
| Baselines | Thread-safe baseline map; creation markers (`content is None`) for to-be-created files | `src/aletheia_mcp/review/baselines.py` |
| Editing | `apply_edit`: exact-string edit of existing files **and** whole-file creation (`old_string=""` + nonexistent path), trusted-root confinement, automatic baseline registration, no side effects on failure | `src/aletheia_mcp/review/editing.py` |
| Diffs / disk | Unified diffs and atomic writes (`os.replace`) — the only module that touches disk content | `src/aletheia_mcp/review/diffs.py`, `disk.py` |
| Web | REST API + review GUI (CodeMirror 6 merge view, per-file drafts, approve/reject, editable diff pane) | `src/aletheia_mcp/web/`, `webui/` |
| Setup | `aletheia setup`: installs a `post_tool` baseline-reminder hook into `.vibe/hooks.toml` at the git root | `src/aletheia_mcp/setup.py` |

The `edit` tool is the agent-facing surface of the feature from PR #1: it **replaces both Vibe built-in `edit` and `write_file`** (add both to `disabled_tools`), registering the baseline on the first change of a file — existing files as content, created files as creation markers, so rejecting a created file deletes it.

## Support tooling and tests

- `bin/agent-sop-to-skill.sh` runs `uvx strands-agents-sops skills` and copies the generated files into `skills/<name>/`, leaving the old `*.sop.md` files for manual review.
- `tests/lib.sh` provides `run`, `run_in`, `assert_*`, and `finish`; it stores command output in `$OUT_FILE` and the exit code in `$RC`.
- `tests/skills/ponytail-review-pdd/lib.sh` builds a deterministic fixture repository with two commits, staged/unstaged/untracked changes, a PDD project, a codebase summary index, and the installed opencode agent.
- `tests/skills/autonomous-pdd/lib.sh` adds split-stream helpers (`run_split`, `run_in_split`), exact-output assertions, mode checks, and Dockerfile layer-order checks; `test-autonomous-pdd.sh` covers the verdict grammar, checkout, scaffold, run configuration (including stale `env.txt` removal), the launcher's `~/.mistral_key` validation matrix, image build, entrypoint, installer, and the key-flow claims in the skill documents, with a stubbed `docker` binary and real git fixtures; `test-e2e-autonomous-pdd.sh` builds the image, checks that neither script leaves a key file beside the run, and runs a real Manager session.
- `tests/skills/autonomous-pdd/fixtures/golden-run/` holds the expected generated `config.toml`, `manager-prompt.md`, and five agent files for a fixed parameter set.
- `tests/run.sh` discovers every `test-*.sh` file, skips `test-e2e*` unless asked, and reports per-suite and aggregate results.
- `.github/workflows/tests.yml` runs `make test` (Python gates plus hermetic suites) and the aletheia pytest suite on pull requests and pushes to `main`; live e2e suites stay a developer-side opt-in.
