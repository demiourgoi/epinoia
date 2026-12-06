# Dependencies

<!-- tags: dependencies, external-tools, licenses -->

## Runtime tools

| Dependency | Required by | Notes |
| --- | --- | --- |
| `bash` | `ponytail-review-pdd` scripts, Makefile recipes, test suites | Scripts use `set -euo pipefail`, arrays, process substitution, and `[[ ]]` |
| `python3` 3.11+ | `autonomous-pdd` and `autonomous-pdd-spec-kit` host scripts | Standard library only; no third-party packages |
| `git` | `make install`, `compute-diff.sh`, `run-review.sh`, `autonomous-pdd` scripts, tests | The installer resolves the target's git root; the reviewer runs at it; `autonomous-pdd` clones and commits |
| `make` | `make install`, `make test`, `make test-e2e`, `make lint`, `make format`, `make typecheck` | Thin wrappers over the shell and `uvx` entry points |
| `docker` | `autonomous-pdd` image build, launcher, and live e2e suite; `autonomous-pdd-spec-kit` build and launcher | The daemon must be reachable; the base image is `autonomous-pdd:latest`, the workflow image `autonomous-pdd-spec-kit:latest` |
| `ripgrep` (`rg`) | `autonomous-pdd` container agents and the host prerequisite check | Vibe exposes no `grep` tool; the agents search with `rg` |
| `opencode` | `run-review.sh`, e2e suites | Must be authenticated for the selected model's provider |
| `uvx` | `validate-skill.py`, `update-third-party-notices`, `bin/agent-sop-to-skill.sh`, Python quality gates, aletheia (`uvx --from aletheia aletheia`) | Downloads `reuse`, `skills-ref`, `strands-agents-sops`, `ruff`, and `mypy` on first use |
| Standard Unix tools | Scripts and tests | `sed`, `grep`, `find`, `mktemp`, `dirname`, `basename`, `realpath`/`readlink`, `tail`, `date`, `timeout` |

### Optional helpers

| Helper | Fallback |
| --- | --- |
| `uuidgen` | `/proc/sys/kernel/random/uuid`, then `python3 -c 'import uuid; ...'`; the diff step fails if none exist |
| `realpath --relative-to` | `python3 os.path.relpath`; otherwise paths stay absolute |
| `python3` | Used by `ponytail-review-pdd` for UUID generation and relative paths; required by `autonomous-pdd` |

## Models and providers

| Surface | Default | Source of truth |
| --- | --- | --- |
| opencode reviewer | `mistral/zai-glm-5-3#max` | `.opencode/agents/ponytail-review-readonly.md` frontmatter `model:` line |
| opencode e2e smoke tests | `mistral/zai-glm-5-3-flash` (no effort variant) | `E2E_MODEL` / `E2E_REASONING_EFFORT`, else the suite defaults |
| Mistral Vibe reviewer | alias `reviewer` → `zai-glm-5-3`, `thinking = "max"` | `.vibe/config.toml` `[[models]]` entry |
| autonomous-pdd Manager/Coder | `deepseek-v4-1-flash-1017`, `thinking = "max"` | `skills/autonomous-pdd/harness/vibe/config.toml.tpl` |
| autonomous-pdd Architect/basic reviewer | `mistral-large-4-0` (`high` for the Architect, `max` for the basic reviewer) | Same template |
| autonomous-pdd advanced reviewer | `zai-glm-5-3`, `thinking = "max"`, 1M context | Same template |
| autonomous-pdd-spec-kit reviewer | `mistral/zai-glm-5-3#max` | The workflow's `reviewer_model` input (`--reviewer-model`), forwarded per step to opencode; the `#max` suffix sets the effort, matching the repo's opencode reviewer |
| autonomous-pdd-spec-kit coder/architect | `deepseek-v4-1-flash-1017`, thinking `max` | `coder_model`/`coder_thinking` (`--coder-model`/`--coder-thinking`), applied to every vibe step via `VIBE_ACTIVE_MODEL` and `--thinking`; the adapter drops per-step models, so one model and thinking level cover all coding steps |

The opencode default is deliberately not hardcoded in `run-review.sh`: the script parses the agent's `model:` line, so the agent configuration and the orchestrator cannot drift apart. The Vibe agents use aliases for the same reason; rename the preset alias and update `active_model`.

## Container image dependencies

The `autonomous-pdd` image starts from `debian:bookworm-slim` and installs, at build time:

- base packages: `bash`, `ca-certificates`, `curl`, `git`, `libatomic1`, `procps`, `python3`, `ripgrep`, `unzip`, `zip`;
- `uv` (Astral), sdkman, nvm with the LTS Node line, and opencode;
- the `pdd`, `ponytail-review`, and `codebase-summary` skills at `/opt/skills`, plus `verdict.py` and `run_manager.py`;
- the Mistral Vibe CLI, pinned by `ARG VIBE_VERSION` (currently `3.1.5`) and installed as the last layer.

The `autonomous-pdd-spec-kit` image starts `FROM autonomous-pdd:latest` and adds, at build time:

- the `specify-cli`, pinned by `ARG SPECIFY_CLI_VERSION` (currently `0.15.1`);
- the workflow package, personas, entrypoint, and harness configs from `skills/autonomous-pdd-spec-kit/`;
- a template spec-kit project at `/opt/specify-template` (`specify init --integration vibe`, the opencode integration with `--configure-ignore-file`, and the workflow installed from the baked package with `--dev`), so the run makes no catalog calls.

The image records the frozen tool versions at `/opt/harness-versions.txt`. These tools are installed at build time under their own licenses and are not redistributed in this repository.

## Python and package tooling

- The only Python in the skills trees is `skills/autonomous-pdd/scripts/` and `skills/autonomous-pdd-spec-kit/scripts/` (standard library only, Python 3.11+). aletheia is a separate package rooted at `aletheia/` with its own `pyproject.toml` and `uv.lock` (Python 3.14 pinned).
- aletheia runtime dependencies: `fastmcp` (MCP stdio server), `pydantic`; dev/test: `ruff`, `mypy`, `pytest`. The GUI is prebuilt (`uv make webui`, Node/npm + Vite) and committed under `aletheia/webui/dist`.
- `uvx` runs ephemeral tools elsewhere; nothing else is installed into the repository.
- `uvx reuse lint` is the compliance gate.
- `uvx --from skills-ref agentskills validate` is the authoritative Agent Skills check.
- `uvx strands-agents-sops skills` converts legacy SOP files.
- `uvx ruff` and `uvx mypy` are the Python quality gates for the skills' Python scripts (mypy runs once per scripts directory, because the two unattended skills share module names).

## Third-party content inventory

| Upstream | License | Content in this repo | Status |
| --- | --- | --- | --- |
| `strands-agents/agent-sop` | Apache-2.0 | `skills/pdd`, `skills/codebase-summary`, `.agents/skills/agent-sop-author` | Modified derivatives |
| `DietrichGebert/ponytail` | MIT | `skills/ponytail-review`, `.opencode/agents/ponytail-review-readonly.md` | Verbatim skill; modified agent derivative |
| `agentskills/agentskills` | CC-BY-4.0 (docs) | `.agents/skills/agent-sop-author/assets/agent-skills-specification.md` | Verbatim published Markdown export |

Original demiourgoi content is MIT: the Makefile, installer logic, the `autonomous-pdd`, `mistral-vibe-cli`, `ponytail-review-pdd`, and `edenai-zed-config` skills, the Vibe agent/config, tests, CI workflow, planning artifacts, and this documentation. `autonomous-pdd` bundles no third-party text; its image installs third-party tools at build time.

## Environment and portability notes

- `compute-diff.sh` and `run-review.sh` must run inside a git work tree; they `cd` to the repository root before producing paths.
- The test suite uses GNU `sed -i` in `test-run-review.sh`; on macOS the in-place flag needs an argument (`sed -i ''`).
- `/proc/sys/kernel/random/uuid` is Linux-only; `uuidgen` and `python3` are the portable fallbacks.
- `make install` reads `PWD` from the environment; shells that do not export `PWD` require an explicit `TARGET_DIR`.
- Sandboxed `uvx` runs may need `UV_CACHE_DIR`, `UV_TOOL_DIR`, and `UV_TOOL_BIN_DIR` redirected to writable paths.
- Live e2e tests spend real model tokens and require opencode authentication; the autonomous-pdd live suite also requires Docker and a mode-600 `~/.mistral_key`. They are never part of the default test run or CI.
- `autonomous-pdd` bind mounts use Docker's `:z` option and the container runs as the host uid/gid, so SELinux hosts and non-1000 host users can read and write the checkout and run directory.
- The `autonomous-pdd` image build needs network access for package installs; the container itself needs network access for the model API.
