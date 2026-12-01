# Architecture

<!-- tags: architecture, design, layers -->

## High-level structure

Epinoia is a distribution of agent skills, the glue that makes PDD review and unattended PDD safe to run, and one packaged application: the aletheia MCP server. The repository has six layers:

1. **Artifact layer** — Markdown skills and agent definitions, copied into target projects by `make install`.
2. **Review orchestration layer** — Bash scripts in `skills/ponytail-review-pdd/scripts/` that validate parameters, compute diffs, choose revision numbers, build prompts, and run opencode.
3. **Unattended orchestration layer** — `skills/autonomous-pdd/`: Python host scripts, a Docker image, Vibe agent templates, and a deterministic verdict parser that run PDD in a container.
4. **Enforcement layer** — opencode permissions, Vibe tool policy, and the agent prompts restrict reviewers and the unattended agents.
5. **Verification and compliance layer** — shell test suites under `tests/`, Python quality gates, GitHub Actions, plus REUSE annotations and third-party notices.
6. **Application layer** — aletheia: an MCP stdio server plus a loopback review web GUI, with its own pytest suite under `aletheia/tests/`.

```mermaid
graph TB
    U[Developer] -->|make install| T[Target project]
    U -->|make test| TS[Shell test suites]
    T --> A[.agents/skills/<br>Zed-discovered skills]
    T --> O[.opencode/<br>agent + permissions]
    T --> V[.vibe/<br>agent + model preset]
    A --> S[ponytail-review-pdd<br>orchestrator]
    S --> D[compute-diff.sh]
    D --> G[git]
    S -->|opencode run| O
    O --> M[LLM provider]
    S --> RF[Review file + .log transcript]
    RF --> U
```

## Unattended PDD architecture

```mermaid
graph TB
    subgraph HOST[Host — supervised]
        HU[Human operator]
        ZA[Top-level agent<br>Zed / opencode / vibe]
        SOP[autonomous-pdd SOP<br>SKILL.md + Python scripts]
        GR[(project_git_repo)]
    end
    subgraph DOCKER[Docker container — unattended]
        EP[ENTRYPOINT run_manager.py]
        subgraph VIBE[Vibe programmatic session]
            M[Manager<br>only committer]
            M --> AR[Architect]
            M --> RV[Reviewer basic + advanced]
            M --> CO[Coder]
        end
        OPT[(/opt/skills<br>baked skills + verdict.py)]
        CFG[(/home/agent/.vibe<br>generated config + agents + logs)]
    end
    WT[(/workspace<br>live bind mount = checkout_root)]
    RO[(/ro/*<br>read-only references)]
    HU --> ZA
    ZA --> SOP
    SOP -->|git clone --no-local| GR
    GR --> WT
    SOP -->|docker run| DOCKER
    EP --> VIBE
    WT --> DOCKER
    RO --> DOCKER
    OPT --> VIBE
    CFG --> VIBE
    M -->|artifacts + commits| WT
    WT -->|PR summary + host-side push| HU
```

Key properties:

- **Trust boundary**: remote git access, credentials, and the clone happen on the host under human supervision; inside the container git is local-only (`push`, branch creation, and remote operations denylisted).
- **Reproducible toolkit**: the image bakes the three base skills and the harness CLIs; Vibe is pinned via `ARG VIBE_VERSION` and installed last, so a bump is a one-line, cached rebuild; only per-run configuration and the checkout are mounted.
- **Host-agnostic SOP**: deterministic logic lives in `scripts/`; the harness-specific surface is isolated in `harness/vibe/` templates and the generated container config.
- **Artifact integrity**: all PDD artifacts use checkout-relative paths, so they read identically inside the container and on the host.
- **Live host access**: the checkout is a read-write bind mount, so the operator can inspect agent work at any time; publishing is a host-side push after the run.

### Design decisions from the autonomous-pdd PDD project

The PDD artifacts under `.agents/planning/autonomous-pdd/` and `.agents/planning/autonomous-pdd-prevent-ctx-window-exhaustion/` record the decisions that shaped the shipped skill:

- **Host-scripted, container-run.** The host agent only runs deterministic scripts; the container is the trust boundary. The host keeps remote git access and credentials, and the container has no push capability.
- **Python 3 standard library instead of Bash.** The design's `.sh` names are historical; the scripts were ported to Python during implementation for testability and portability. The stdout/stderr discipline is unchanged.
- **Live bind mount instead of a worktree.** A worktree would mount the main repository's `.git` read-write; the live checkout gives the operator full host-side access without that exposure.
- **Global tool policy.** Vibe 3.1.5 ignores agent-file allow/deny lists and lets an agent-level `permission` only narrow the session's, so the generated `config.toml` carries the single `[tools.*]` block; per-agent restrictions are instructions.
- **Vibe pinned by Dockerfile `ARG`, installed last.** A bump is a one-line, reviewable change with a cheap cached rebuild; the README documents the update procedure.
- **Deterministic verdict first.** `verdict.py` decides `ship`/`fix`; the Manager's judgment fallback applies only to parser exit 1 and is recorded in `summary.md`.
- **Bounded loops, never blocking.** An exhausted review budget records open findings and proceeds to the next phase.
- **Instance respawn instead of one long context.** A subagent context that serves a whole run degrades as it grows, so the Manager retires a Coder or Reviewer instance after `max_coding_rounds_per_coder` / `max_review_rounds_per_reviewer` rounds and continues the same loop with a fresh instance of the same config; handover crosses only through the PDD artifacts and `git log`, and each retirement is recorded in the `## Respawn log` of `summary.md`. The loop budgets, not the respawn limits, bound the total rounds. The limits are rendered into every agent file as lifecycle context, but only the Manager enforces them.
- **Run directory beside the checkout.** `{checkout_root}.run/` keeps `params.json` outside the mounted subtree and mounts only `vibe/`; it holds no key file, because the key stays in the host's `~/.mistral_key` and travels by name.
- **`:z` mounts and host uid/gid.** SELinux hosts and non-1000 host users can read and write the checkout and run directory.

## Execution surfaces

| Surface | How it discovers configuration | What epinoia installs |
| --- | --- | --- |
| Zed | Project skills under `<project>/.agents/skills/` | Every directory in `skills/` |
| opencode | `.opencode/` searched upward from the working directory; the review script runs opencode at the git root | `.opencode/agents/ponytail-review-readonly.md` and `.opencode/opencode.json` at the target's git root |
| Mistral Vibe (reviewer) | The closest `.vibe/` walking up from the working directory | `.vibe/config.toml` and `.vibe/agents/ponytail-reviewer.toml` at `TARGET_DIR` |
| Mistral Vibe (autonomous-pdd) | The generated `{checkout_root}.run/vibe/` is mounted at `/home/agent/.vibe`; `run_manager.py` starts `vibe --agent pdd-manager --trust --output streaming --prompt-file …` | Nothing static; `setup.py` installs the templates under `.vibe/autonomous-pdd/`, and the image bakes the skills |
| Docker | `assets/Dockerfile`; `build_image.py` builds with `skills/` as the context | `autonomous-pdd:v{VERSION}` and `autonomous-pdd:latest` |

The split placement is deliberate: the opencode review session starts at the repository root, so its files must live there; Vibe starts in the project directory, so its files go to `TARGET_DIR`.

## Design principles

- **Deterministic work in scripts.** Validation, diff computation, revision numbering, path resolution, clone/scaffold/run-config/launch, and approval parsing are executable code, not prose. A `SKILL.md` only tells the agent when and why to call them.
- **Single source of truth for the model.** `run-review.sh` reads the default model and reasoning-effort variant from the reviewer agent's `model:` frontmatter. Tests rewrite that line to prove nothing is hardcoded. The autonomous-pdd model aliases live in the generated `config.toml`; the agent files reference the aliases.
- **Read-only by construction.** The reviewer is constrained twice: the agent prompt forbids edits except the named review file, and opencode permissions deny edits and shell commands outside an allowlist. The orchestrator never passes `--auto`.
- **Bounded, verdict-driven loops.** The Manager runs `verdict.py` before reading a review; the `max_*_review_rounds` parameters bound every loop; exhaustion records open findings in `summary.md` and proceeds instead of blocking forever. Subagent contexts are bounded separately: each Coder and Reviewer instance is retired after its respawn limit and replaced by a fresh instance that reconstructs state from disk.
- **Container as trust boundary.** The unattended agents have no remote git access or credentials; the launcher holds the API key in its environment and passes only the variable name (`--env MISTRAL_API_KEY`), so the `docker run` argv carries no value and no key file reaches the container — though `docker inspect` `.Config.Env` and `/proc` still expose it inside; the checkout is the only durable state.
- **Artifacts travel with attribution.** Verbatim third-party skills stay byte-identical and carry a `LICENSE` sidecar; modified derivatives keep the upstream license and state their changes.
- **Hermetic tests by default.** Suites that need network or model calls are named `test-e2e*` and skipped unless `--e2e` is passed. The full `run-review.sh` path is exercised with a stubbed `opencode` binary; the autonomous-pdd host scripts are exercised hermetically with a stubbed `docker` binary and real git fixtures.
- **Progressive disclosure.** Distributable skills keep `SKILL.md` concise; deterministic behavior lives in scripts and detail in references or the knowledge base.

## Failure containment

- `run-review.sh` validates everything before launching opencode: subject, parameter combinations, PDD artifacts, agent installation, and permissions configuration.
- On failure it prints an actionable error to stderr and exits non-zero. The launching agent must not retry with hand-written flags.
- opencode's console output is redirected to a `.log` file; only the review file is printed to stdout. A noisy or truncated transcript cannot swallow the report.
- After opencode exits, the script checks that the review file exists and is non-empty. Otherwise it fails and prints the transcript tail.
- `create_project.py` validates source cleanliness, checkout branch/cleanliness, branch names, submodules, and git identity before any side effect.
- `gen_container_config.py` writes no key material at all; `launch_container.py` refuses a missing image, an unusable `~/.mistral_key`, run directory, or drifted parameters.
- `verdict.py` returns `ship`/`fix` or exit 1; the Manager's judgment fallback is safety-biased and recorded in `summary.md`.
- The Manager commits every phase/round/step; resume re-runs only the launcher and reconstructs state from `git log` plus `summary.md`.

## What this architecture does not include

- No background service, daemon, database, or cache.
- No build step or generated code for the skills (the knowledge base is generated documentation, not a build artifact); `autonomous-pdd` builds a Docker image, and aletheia builds a committed GUI bundle.
- CI lives at the repository root (`.github/workflows/tests.yml`), not inside a skill package.
