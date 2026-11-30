# Research: agent and context lifecycle of an autonomous-pdd run

Which process holds which context in one autonomous-pdd run, what the Vibe
harness persists, and where the context-window and auto-compaction limits are
configured. Repo paths are relative to the epinoia checkout; line numbers were
verified against the checkout at research time.

## Sources

- Repo: `skills/autonomous-pdd/scripts/run_manager.py`,
  `skills/autonomous-pdd/scripts/gen_container_config.py`,
  `skills/autonomous-pdd/scripts/run_config.py`,
  `skills/autonomous-pdd/scripts/launch_container.py`,
  `skills/autonomous-pdd/harness/vibe/config.toml.tpl`,
  `skills/autonomous-pdd/harness/vibe/agents/*.tpl`,
  `skills/autonomous-pdd/harness/vibe/manager-prompt.md.tpl`,
  `skills/autonomous-pdd/assets/Dockerfile`, `.agents/summary/workflows.md` §9,
  `.agents/summary/data_models.md` (run directory, generated Vibe config),
  `.agents/summary/interfaces.md` (env vars, entrypoint), `AGENTS.md` rules
  10, 14-19.
- External (Mistral Vibe CLI docs, linked from
  `skills/autonomous-pdd/references/references.md`):
  - Configuration reference (model presets incl. `max_context_length` /
    `auto_compact_threshold`, `[tools.*]` policy):
    <https://docs.mistral.ai/llms/vibe/code/cli/configuration-reference/llms.txt>
  - Agents and subagents (spawn model, `agents_spawn`, subagent context):
    <https://docs.mistral.ai/llms/vibe/code/cli/agents/llms.txt>
  - Programmatic mode (`--output streaming`, `--output-dir`, `--prompt-file`,
    `--max-turns`):
    <https://docs.mistral.ai/llms/vibe/code/cli/work-with-cli/llms.txt>

## Topology: host, container, sessions

```mermaid
graph TB
    subgraph HOST[Host]
        OP[Operator / host agent] -->|runs scripts| CP[create_project.py]
        OP --> SC[scaffold_pdd.py]
        OP --> GC[gen_container_config.py]
        OP --> LC[launch_container.py]
        GC -->|writes| RUN["{checkout_root}.run/<br/>params.json (host-only)<br/>env.txt mode 600 (host-only)<br/>vibe/ = config.toml, agents/*.toml,<br/>manager-prompt.md"]
        LC -->|docker run -d, -e PDD_*, --env-file env.txt,<br/>-v checkout:/workspace rw, -v run/vibe:/home/agent/.vibe rw| DK[Docker daemon]
    end
    subgraph CONT[Container autonomous-pdd:latest]
        EP[ENTRYPOINT python3 /opt/skills/run_manager.py] -->|exec vibe --agent pdd-manager<br/>--max-turns 400| MGR[Manager session<br/>agent_type = agent, model alias manager<br/>context grows across the whole run]
        MGR -->|agents_spawn, max_subagents=4,<br/>max_concurrent_subagents=1| SUB1[pdd-architect subagent<br/>fresh context per spawn]
        MGR -->|agents_spawn| SUB2[pdd-coder subagent]
        MGR -->|agents_spawn| SUB3[pdd-reviewer-basic subagent]
        MGR -->|agents_spawn| SUB4[pdd-reviewer-advanced subagent]
        VH[/home/agent/.vibe = run/vibe/<br/>logs/vibe.log DEBUG, export.json] -.persists session state.-> MGR
    end
    MGR -->|writes via tools| WS[/workspace = checkout, live-mounted rw<br/>.agents/planning/{branch}/ = PDD artifacts<br/>git history = commit grammar]
    SUB1 & SUB2 & SUB3 & SUB4 -->|write artifacts| WS
```

## Context holders and their bounds

| Context | Process / file | Bound today | Persisted where |
| --- | --- | --- | --- |
| Manager session | one Vibe session in the container, started by `run_manager.py:44-63` | `--max-turns 400` (`run_manager.py:35`); model alias `manager`; no explicit `max_context_length`/`auto_compact_threshold` on this preset (`config.toml.tpl:17-21`) | `/home/agent/.vibe` (= `{checkout_root}.run/vibe/`): `logs/vibe.log` (DEBUG, `config.toml.tpl:8-11`), `export.json` (token usage, stop reason) |
| Each subagent spawn | new subagent session created by the Manager's `agents_spawn` call | none explicit; inherits the session's model preset | not persisted individually; only what the subagent writes to `/workspace` survives |
| Reviewer-advanced model preset | `config.toml.tpl:33-38` | `max_context_length = 1000000`, `auto_compact_threshold = 800000` (1M window of `zai-glm-5-3` minus its 128k max output; AGENTS.md rule 10) — Vibe auto-compacts (lossy summarization) when input tokens cross 800k | n/a (config) |
| Other model presets (manager, architect, reviewer-basic, coder) | `config.toml.tpl:17-32` | provider default context window; no explicit compaction threshold | n/a |
| Durable handover state | files | none needed | `{checkout_root}/.agents/planning/{branch}/` (PDD artifacts), git history (commit grammar), `{checkout_root}.run/params.json` |

## Spawn and handover flow (one review round)

```mermaid
sequenceDiagram
    participant M as Manager session (long-lived)
    participant S as subagent instance (fresh context per spawn)
    participant F as files in /workspace (.agents/planning/{branch}, git log)
    M->>M: reconstruct phase from summary.md + git log
    M->>S: agents_spawn self-contained task (subagents cannot see M's context)
    S->>F: read summary.md, rough-idea.md, idea-honing.md, design/, implementation/, research/
    S->>F: write its artifacts (review file / design / plan notes)
    S-->>M: minimal text result (path + verdict); S's context is discarded
    M->>F: verdict.py on the review file; git add -f project_dir; git commit (grammar)
    Note over M,F: next round = next spawn; state carried only by files + commits
```

## What the harness exposes for detecting context pressure (relevant to the
"can we detect instead of schedule" question)

- Config-level limits only: `max_context_length` / `auto_compact_threshold`
  per `[[models]]` preset (`config.toml.tpl:36-37`; Vibe configuration
  reference, link above). Auto-compaction triggers silently inside a session
  and is lossy; it is a mitigation, not an observable signal.
- Post-hoc observability: `{checkout_root}.run/vibe/logs/vibe.log`
  (session-wide, DEBUG) and `vibe/export.json` (token usage, stop reason) —
  written into the run's Vibe home (`data_models.md` run-directory tree), not
  a per-subagent mid-session API the Manager can poll.
- Hard session bound: `--max-turns 400` (`run_manager.py:35`); resume is
  launcher-only and reconstructs from git + summary.md.

Consequence: there is no deterministic, per-subagent, in-session context-size
signal available to the Manager today, so a round-count schedule (respawn
after N delegations per agent config) is the only deterministic mechanism;
log/export token counts could later serve as an additional best-effort trigger.
