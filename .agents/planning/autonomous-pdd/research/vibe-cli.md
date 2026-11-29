# Research: Mistral Vibe CLI (harness)

Sources:
- https://docs.mistral.ai/llms/vibe/code/llms.txt (overview)
- https://docs.mistral.ai/llms/vibe/code/cli/agents/llms.txt (agents & subagents)
- https://docs.mistral.ai/llms/vibe/code/cli/configuration-reference/llms.txt (config reference)
- https://docs.mistral.ai/llms/vibe/code/cli/work-with-cli/llms.txt (interactive/programmatic mode)
- https://docs.mistral.ai/llms/vibe/code/cli/skills/llms.txt (skills discovery)
- https://docs.mistral.ai/llms/vibe/code/cli/llms.txt (install)

## Install (for the Dockerfile)

```bash
curl -LsSf https://mistral.ai/vibe/install.sh | bash
```

The installer installs `uv` if needed, then `uv tool install mistral-vibe`.
Manual equivalent: `uv tool install --python 3.14 mistral-vibe`. Since the
Dockerfile preinstalls `uv` anyway, the manual form is the cleaner choice for
a reproducible image build.

API key: in a container there is no OS keyring and no interactive wizard, so
the session needs `MISTRAL_API_KEY` passed as an environment variable
(`docker run -e MISTRAL_API_KEY ...`), or a `~/.vibe/.env` file. The SOP's
`docker run` invocation must forward the host's `MISTRAL_API_KEY`.

## Custom agents and subagents (matches the rough idea's topology)

- Agent definition files: `~/.vibe/agents/<name>.toml` (user-level) or
  `./.vibe/agents/<name>.toml` (project-level, trusted folders only).
  Extra directories via `agent_paths` in `config.toml`.
- `agent_type = "agent"` → user-facing, selectable via `vibe --agent <name>`.
- `agent_type = "subagent"` → **delegation-only**, spawned by the parent agent
  when it delegates; cannot be selected with `--agent`; **cannot ask the user
  questions**; returns **text-only results** to the parent; runs on its own
  `active_model`; can only use the built-in tools its file allows (no MCP,
  connector, or plugin tools), and never with broader permissions than the
  parent session.
- `description` is required for subagents (tells the parent when to delegate).
- Subagent `[tools.<tool>]` rules apply on top of the session's rules: they
  can only restrict further, never widen. This means the **Manager session
  itself must be granted the union of all permissions its subagents need**
  (e.g. `git commit` for the Manager, file writes for the Coder), and each
  subagent file then narrows them down.
- Limits: `max_subagents` / `max_concurrent_subagents` (default 32 each).

This maps cleanly onto the planned topology:

```mermaid
graph TD
    M[Manager<br>agent_type = agent<br>only agent with git commit] -->|delegates| A[Architect subagent]
    M -->|delegates| R[Reviewer subagent<br>read-only]
    M -->|delegates| C[Coder subagent]
    M -->|delegates| CS[codebase-summary subagent?]
```

Agent file keys: `agent_type`, `display_name`, `description`, `instructions`
(inline prompt; for a subagent it **replaces** the system prompt),
`system_prompt_id`, `active_model`, `enabled_tools`, `disabled_tools`,
`safety` (visual hint only, does not enforce anything), and `[tools.*]`
permission blocks.

## Programmatic mode (how the Manager runs unattended)

```bash
vibe --prompt "..." --max-turns N --output json
```

- No chat UI; interactive tools (question prompts) are disabled.
- **Nobody can answer an approval prompt: Vibe denies any tool call that
  needs one.** So all agent permissions must be pre-configured
  (`permission = "always"` and/or `allowlist`). `--auto-approve`/`--yolo`
  also works but bypasses everything; the repo convention is to prefer
  explicit allow/deny lists (see `.vibe/agents/ponytail-reviewer.toml`).
- `--output text|json|streaming`: `text` prints only the final answer;
  `streaming` prints one JSON object per message **as the run progresses**.
  For readable `docker logs`, `streaming` (progress) or `text` (result only)
  are the candidates — this is the "right format setting" the rough idea
  asks for. Recommendation: `streaming` so the operator can follow progress.
- `--max-turns`, `--max-tokens`, `--max-price`, `--time-limit` bound the run.
- `--output-dir DIR` writes `export.json` (version, config, token usage,
  cost, stop reason, subagent statuses) — useful for post-mortem artifacts.
- Exit codes: 0 ok, 1 start failure, 2 API/runtime failure, 3 stopped early.
- Programmatic runs wait for running subagents before exiting, and subagents
  work in programmatic mode — so a single Manager prompt can drive the whole
  PDD workflow through subagent delegation.

Alternative: run the Manager interactively (`vibe` TUI) inside the container;
then `docker logs` would show raw TUI escape sequences — poor readability.
Programmatic mode with `streaming` output is the better fit.

## Trust and directories

- Project-level config/skills/agents load only from **trusted folders**.
  Programmatic mode: pass `--trust` to grant trust for one invocation.
  `--worktree` also implies trust for that run.
- `outside_workdir = "ask"|"deny"` (top-level or per-tool): `"deny"` refuses
  out-of-workdir access without prompting — the right setting for read-only
  reference repos mounted next to the worktree, combined with `--add-dir`
  (used by `.vibe/agents/ponytail-reviewer.toml` usage examples) to grant
  access to specific extra directories.

## Skills discovery (how pdd/ponytail-review/codebase-summary get in)

Order: `skill_paths` config → project `./.vibe/skills/` or
`./.agents/skills/` (trusted) → user `~/.vibe/skills/` or
`~/.agents/skills/`. A running session picks up edits via `/reload`.

Implication for container mounts: mounting the epinoia `skills/` tree
read-only into the container plus a generated `config.toml` with
`skill_paths = ["/mounted/epinoia/skills"]` (or mounting it at the
project's `.agents/skills/`) makes the three base skills available. Same for
`agent_paths` pointing at the mounted custom-agent definitions.

## Models and thinking levels

- `[[models]]` presets: `name`, `provider`, `alias`, `thinking`,
  `max_context_length`, `auto_compact_threshold`, etc. `active_model` refers
  to an alias. Per-agent `active_model` override in agent files.
- Thinking levels: `off, low, medium, high, xhigh, max`.
- Repo precedent (`.vibe/config.toml`): `zai-glm-5-3` with
  `provider = "mistral"`, `thinking = "max"`, 1M context,
  `auto_compact_threshold = 800000`. Mistral's API serves GLM and DeepSeek
  model families (this repo already runs "GLM 5.3" as `zai-glm-5-3` via the
  `mistral` provider), so the three model roles in the rough idea
  (Mistral Large 4, GLM 5.3, DeepSeek v4.1 Flash) can all be `[[models]]`
  presets on the `mistral` provider with distinct aliases
  (e.g. `architect`, `reviewer-advanced`, `reviewer-basic`, `coder`,
  `manager`).
- `vibe config schema` prints the local schema for validation.

## Worktrees

- Vibe has its own `--worktree NAME` (creates under `~/.vibe/worktrees/`),
  but the SOP manages worktrees itself with plain `git worktree add` — that
  stays valid; the container just mounts the pre-created worktree read-write
  and runs vibe from inside it.

## Grep tool limitation (confirmed)

- Vibe has no built-in `grep`/`search` tool in the versions this repo uses.
  The workaround pattern is in `.vibe/agents/ponytail-reviewer.toml`:
  instructions mandate `rg` via the bash tool for content search and
  `read_file` (with offset/limit) for line ranges, and denylist `sed`/`awk`/
  file-slicing. Custom agent prompts must repeat this pattern.

## Open design questions flagged by this research

1. Manager session permissions: explicit per-tool `permission = "always"` +
   bash allow/deny lists (repo convention, keeps `git push`/branch creation
   denylisted) vs `--yolo` (simpler, but removes the git guardrails the
   rough idea explicitly wants). Recommendation: explicit lists.
2. How the Coder/Architect get "the union of permissions" via the parent
   Manager session — the Manager file needs the write permissions its
   subagents narrow down from.
3. Where the generated `.vibe/` project config lives: inside the mounted
   worktree (visible in diffs, needs gitignoring) vs a generated config
   directory outside it mounted as the vibe home (`VIBE_HOME` env var can
   relocate all vibe state).
