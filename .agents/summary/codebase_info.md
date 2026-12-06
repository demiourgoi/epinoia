# Codebase Information

<!-- tags: overview, metadata -->

## Identity

- **Name**: epinoia
- **Purpose**: Internal development tools for demiourgoi. Ships reusable agent skills and agent configurations, orchestrates read-only reviews of Prompt-Driven Development (PDD) artifacts, runs PDD fully unattended in a Docker container (`autonomous-pdd`) or on a spec-kit workflow (`autonomous-pdd-spec-kit`), and includes **aletheia**, a Python MCP server that gives terminal coding agents Zed-style asynchronous change review.
- **Kind**: Markdown skills, shell scripts, Python scripts, agent/config files, a Docker image recipe, and one installable Python package (`aletheia/`) with a bundled React web GUI. The skills have no application binary or service; `autonomous-pdd` builds and runs a container image; aletheia runs as an MCP stdio server with a loopback review web server.
- **License**: Original content is MIT. Bundled third-party content keeps its upstream license (Apache-2.0, MIT, or CC-BY-4.0). See `THIRD-PARTY-NOTICES.md` and `REUSE.toml`.

## Technology stack

| Area | Technology |
| --- | --- |
| Executable logic | Bash (`set -euo pipefail`) for `ponytail-review-pdd`; Python 3.11+ standard library for `autonomous-pdd` and `autonomous-pdd-spec-kit`; Python 3.14 for aletheia |
| Skill format | Agent Skills: a directory with `SKILL.md` (YAML frontmatter + SOP body) and optional `scripts/`, `references/`, `assets/`, `harness/` |
| opencode | Markdown agent definitions with YAML frontmatter; JSON configuration (`opencode.json`) |
| Mistral Vibe | TOML model configuration (`config.toml`) and agent definitions (`agents/*.toml`) |
| autonomous-pdd runtime | Docker (`debian:bookworm-slim`), Mistral Vibe CLI pinned by Dockerfile `ARG`, opencode, uv, sdkman, nvm/Node |
| autonomous-pdd-spec-kit runtime | The autonomous-pdd image plus `specify-cli` pinned by Dockerfile `ARG` and a build-time spec-kit template project |
| aletheia runtime | Python 3.14 (pinned), `uv`/`uvx`, FastMCP (stdio), an in-process loopback HTTP review server |
| aletheia GUI | Vite + React + TypeScript, CodeMirror 6 merge view, bundled as `aletheia/webui/dist` |
| Task automation | Root `Makefile`: `install`, `test`, `test-e2e`, `lint`, `format`, `typecheck`, `help`; aletheia: `install`, `webui`, `check`, `test` |
| CI | GitHub Actions (`.github/workflows/tests.yml`): `make test` and the aletheia pytest suite |
| Compliance | REUSE Specification (`REUSE.toml`, `LICENSES/`) validated with `uvx reuse lint` |
| Auxiliary tooling | `uvx` (`reuse`, `strands-agents-sops`, `skills-ref`, `ruff`, `mypy`), `git`, `opencode`, `docker`, `ripgrep` |
| Documentation | Markdown, rendered by the consuming agent/editor; Mermaid for diagrams |

The only Python in the skills trees is `skills/autonomous-pdd/scripts/` and `skills/autonomous-pdd-spec-kit/scripts/` (standard library only, Python 3.11+); aletheia is a separate Python package with its own `pyproject.toml` and `uv.lock` under `aletheia/`.

## Directory map

```mermaid
graph TB
    R[epinoia/] --> SK[skills/<br>distributable skills]
    R --> AS[.agents/skills/<br>development-only skills]
    R --> PL[.agents/planning/<br>PDD project artifacts]
    R --> SM[.agents/summary/<br>this knowledge base]
    R --> OC[.opencode/<br>opencode agent + permissions]
    R --> VB[.vibe/<br>Vibe agent + model preset]
    R --> AL[aletheia/<br>MCP change-review server]
    R --> TS[tests/<br>hermetic and e2e shell suites]
    R --> CI[.github/workflows/<br>CI]
    R --> BN[bin/<br>SOP-to-skill converter]
    R --> LC[LICENSES/<br>upstream license texts]
    R --> DOC[README.md<br>DEVELOPER_GUIDE.md<br>THIRD-PARTY-NOTICES.md<br>REUSE.toml<br>Makefile]
    SK --> PDD[pdd]
    SK --> CS[codebase-summary]
    SK --> EZ[edenai-zed-config]
    SK --> MVC[mistral-vibe-cli]
    SK --> PR[ponytail-review]
    SK --> PRP[ponytail-review-pdd]
    SK --> AP[autonomous-pdd]
    PRP --> SC[scripts/run-review.sh<br>scripts/compute-diff.sh]
    AP --> APS[scripts/*.py<br>assets/Dockerfile<br>harness/vibe/]
    AS --> ASA[agent-sop-author]
    AS --> UTN[update-third-party-notices]
    OC --> OA[agents/ponytail-review-readonly.md<br>opencode.json]
    VB --> VC[config.toml<br>agents/ponytail-reviewer.toml]
    TS --> TI[test-install.sh]
    TS --> TSK[skills/*/test-*.sh]
```

## Two skill trees

| Tree | Audience | Contents |
| --- | --- | --- |
| `skills/` | Distributable artifacts copied into target projects by `make install` | `autonomous-pdd`, `codebase-summary`, `edenai-zed-config`, `mistral-vibe-cli`, `pdd`, `ponytail-review`, `ponytail-review-pdd` |
| `.agents/skills/` | Development of this repository only | `agent-sop-author`, `update-third-party-notices` |

`make install` copies `skills/`; it never installs `.agents/skills/`.

## autonomous-pdd (containerized orchestration)

`skills/autonomous-pdd/` runs PDD unattended. A supervised host agent runs Python scripts that clone the target repository into `{checkout_root}` (default `../{repo}-checkouts/{branch}`), scaffold `.agents/planning/{branch}/`, generate a per-run Vibe configuration in `{checkout_root}.run/`, and launch a Docker container. The container entrypoint starts a Vibe Manager session in programmatic mode; the Manager delegates to Architect, Reviewer (basic + advanced), and Coder subagents, commits every phase/round/step, and appends `## PR summary` to `summary.md`. A human pushes the branch from the host. See `skills/autonomous-pdd/README.md` and `SKILL.md`.

## aletheia (subproject)

`aletheia/` is an installable MCP server (`uvx --from aletheia aletheia`) that gives terminal coding agents **asynchronous change review**: an agent records a per-conversation baseline, edits or creates files through the baseline-aware `edit` tool (or plain shell edits plus `record_baseline`), and the user reviews live diffs in a loopback web GUI, approving (adopt) or rejecting (rollback on disk). Source layout: `aletheia/src/aletheia_mcp/` (server, review core, web), `aletheia/webui/` (React GUI), `aletheia/tests/` (pytest, unit + an in-memory end-to-end test), `aletheia/.agents/planning/aletheia/` (PDD artifacts from its development). Start from `aletheia/README.md`; never edit the generated `aletheia/webui/dist/assets`.

## Planning artifacts

`.agents/planning/` holds the PDD projects used to develop this repository's own features: `2026-11-26-mistral-vibe-cli/`, `autonomous-pdd/`, and `autonomous-pdd-prevent-ctx-window-exhaustion/` (rough idea, idea honing, research, design revisions and reviews, implementation plan and step reviews, summary). They are documentation, not runtime inputs.

## Entry points

| Entry point | Role |
| --- | --- |
| `Makefile` | `install`, `test`, `test-e2e`, `lint`, `format`, `typecheck`, `help` |
| `tests/run.sh` | Discovers and runs `test-*.sh` suites; gates e2e suites behind `--e2e` |
| `skills/autonomous-pdd/scripts/setup.py` | Installs the skill and Vibe templates; builds the image |
| `skills/autonomous-pdd/scripts/create_project.py` | SOP step 1: clone/verify the checkout |
| `skills/autonomous-pdd/scripts/scaffold_pdd.py` | SOP step 2: scaffold the PDD project |
| `skills/autonomous-pdd/scripts/gen_container_config.py` | SOP step 3a: generate the run directory |
| `skills/autonomous-pdd/scripts/launch_container.py` | SOP step 3b: launch the container and print the report |
| `skills/autonomous-pdd/scripts/run_manager.py` | Container entrypoint: start the Manager session |
| `skills/autonomous-pdd/scripts/verdict.py` | Deterministic review-approval parser |
| `skills/autonomous-pdd/scripts/build_image.py` | Build and tag the Docker image |
| `skills/ponytail-review-pdd/scripts/run-review.sh` | Validates parameters and launches a PDD review with opencode |
| `skills/ponytail-review-pdd/scripts/compute-diff.sh` | Computes the diff under review |
| `bin/agent-sop-to-skill.sh` | Converts legacy `*.sop.md` sources into a skill directory |
| `aletheia/src/aletheia_mcp/main.py` | `aletheia` CLI: stdio MCP server (console script and `__main__`) |
| `aletheia/src/aletheia_mcp/setup.py` | `aletheia setup`: installs the baseline-reminder Vibe hook |
| `aletheia/Makefile` | aletheia subproject: `install`, `webui`, `check`, `test` |
| `.agents/skills/agent-sop-author/validate-skill.py` | Validates a skill against the Agent Skills specification |
| `.opencode/opencode.json` | Declares the reviewer agent's read-only permissions |
| `.vibe/config.toml` | Declares the Vibe `reviewer` model alias and limits |
| `.github/workflows/tests.yml` | CI: `make test` and the aletheia pytest suite |

## Repository state

- `AGENTS.md`: agent-oriented entry point generated from this knowledge base.
- `.agents/summary/`: this knowledge base; keep it in sync when architecture or conventions change.
- `.agents/planning/`: PDD artifacts for this repository's own features.
- `.local/`: gitignored scratch workspace where test suites build fixture repositories.
