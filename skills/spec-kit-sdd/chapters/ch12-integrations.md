# Chapter 12: Integrations

## Core Idea

Spec Kit connects to 40+ AI coding agents through one shared contract: a single set of `specify integration` lifecycle commands renders common templates into agent-native command, prompt, recipe, or skill files, while each integration declares its output format, invocation spelling, multi-install safety, and (optionally) headless workflow dispatch. Only the **default** integration receives extension/preset registrations and shared-template alignment, so choosing and switching the default correctly is the central operational skill.

## Frameworks Introduced

- **Integration lifecycle command set**: one shared command family manages every agent integration in an initialized project.
  - When to use: any time you add, activate, refresh, inspect, or remove an agent integration.
  - How: `specify init <project> --integration <key>` for new projects; then `specify integration list [--catalog]`, `search [query] [--tag|--author]`, `info <id> [--versions]`, `install <key>`, `use <key>`, `switch <key>`, `upgrade [<key>]`, `uninstall [<key>]`, `status [--json]`, plus `catalog list|add|remove`. State lives in `.specify/integration.json` (`default_integration`, `installed_integrations`, `integration_settings`, `integration_state_schema`; legacy `integration` field is an alias for the default).
  - Failure-mode note: `install` of an additional integration never changes the default, and extensions/presets register only for the default — installing an agent and then wondering why its commands lack extension contributions is the classic symptom of a forgotten `use <key>`.

- **Delivery routes with execution consent**: built-in integrations ship inside the Specify CLI; external adapters are independently published packages (ZIP/tar.gz/tgz containing `integration.yml` plus a root `__init__.py` exporting exactly one concrete `IntegrationBase` subclass whose `key` matches `integration.id`).
  - When to use: built-ins for supported agents; external adapters for unlisted agents or custom hosts.
  - How: external installs require an install-enabled catalog and a trust decision **before** downloading/importing Python (`--trust-integration` pre-authorizes reviewed code). Consent is stored user-locally in `~/.specify/integration-trust.json`, bound to the project, integration ID, and verified package digest; packages live in `.specify/integrations/packages/<id>/` with provenance in `packages.json`.
  - Why it works: binding consent to verified package bytes means copied projects, changed users, or modified archives all require reauthorization — modified or unloadable packages fail explicitly rather than silently falling back.

- **Format bases and the registrar contract**: adapters subclass a format base from `specify_cli.integrations.base` that determines the installed output format.
  - When to use: authoring any built-in or external integration.
  - How: choose `MarkdownIntegration`, `TomlIntegration`, `YamlIntegration`, `SkillsIntegration`, or plain `IntegrationBase`; declare `key`, `config` (`name`, `folder`, `commands_subdir`, `install_url`, `requires_cli`), `registrar_config` (`dir`, `format`, `args` placeholder such as `$ARGUMENTS` or `{{args}}`, `extension`, optional `invoke_separator`, `legacy_dir`), and `multi_install_safe`. Override `options()` to declare `--integration-options` flags, and rendering hooks (`process_registered_command`, `post_process_command_content`, `post_process_skill_content`) for agent-specific transformations. Custom writes go through the supplied manifest (`record_file`, `record_existing`, `write_file_and_record`) with `whole`/`partial`/`shared` ownership, always recorded **before** overwriting existing content; external output roots cannot be home-relative, enter `.git`/`.specify`, contain traversal, or pass through symlinks (compared case-insensitively).

- **Command-invocation spelling contract**: the SDD steps are identical across integrations; only the spelling differs by agent and installed mode.
  - When to use: whenever you invoke process commands or read examples written in dotted notation.
  - How: use the form your agent exposes — `/speckit-specify` (hyphenated skills, e.g. Copilot default, Claude, Vibe), `/speckit.specify` (dotted commands, e.g. opencode, Qwen), `$speckit-specify` (Codex, Command Code, ZCode), or `/skill:speckit-specify` (Kimi). Skills-backed integrations embed hook-command guidance translating dotted hook names (e.g. `speckit.git.commit`) into the active integration's hyphenated invocation.

- **Layered catalog resolution with install policy**: catalogs control where discovery commands look; policy controls whether installation is permitted.
  - When to use: publishing or consuming external adapters, or mirroring catalogs in an enterprise.
  - How: resolution order is (1) `SPECKIT_INTEGRATION_CATALOG_URL`, (2) project `.specify/integration-catalogs.yml`, (3) user `~/.specify/integration-catalogs.yml`, (4) built-in defaults (`catalog.json` + `catalog.community.json`); the first configured layer replaces lower layers, and within a layer lower numeric `priority` wins. Each external package carries an `integration.yml` descriptor (`schema_version: "1.0"`, `integration.id` matching `^[a-z0-9][a-z0-9-]*$`, PEP 440 `version`, mandatory `requires.speckit_version`). The default community catalog is **discovery-only**; `install_allowed: false` cannot be overridden by `--force` or `--trust-integration`.

- **Workflow CLI dispatch contract**: CLI-capable adapters construct a non-interactive invocation for workflow `command`/`prompt` steps.
  - When to use: running workflow steps headlessly through an agent CLI.
  - How: adapters implement `build_exec_args()` returning an argument vector (`None` = unsupported). Override executables/args with `SPECKIT_INTEGRATION_<KEY>_EXECUTABLE` and `SPECKIT_INTEGRATION_<KEY>_EXTRA_ARGS` (POSIX shell quoting; `<KEY>` uppercased, hyphens→underscores). Per-step `integration_args`/`integration_options` are rejected unless the adapter implements them (Docker Agent and OMP do). `reasoning_effort`/`context_size` follow one shared gate: the host validates each value (1–64 chars of letters/digits/`.`/`_`/`-`, starting alphanumeric) and passes it only to integrations declaring `supported_dispatch_settings`; otherwise the step fails before the CLI runs.

- **Runtime events contract**: event-capable integrations map Spec Kit handlers onto native agent hooks.
  - When to use: automating reactions to tool use, prompts, or session stop.
  - How: pass `--integration-options="--events true|false"` (default enabled); handlers come from integration defaults, installed extensions, and `.specify/integration-events.yml`. A valid project override **replaces the entire event map** for that integration (`events: {}` disables all); `--events false` takes precedence over every source. Each handler requires a non-empty `command`, with optional `matcher` and `timeout` (positive integer seconds).

- **Multi-install safety declaration**: an invariant deciding whether two integrations may coexist without `--force`.
  - When to use: before installing a second integration in one project.
  - How: safety requires static, unique, non-overlapping output paths, stable invocation settings, and a separate manifest (enforced by registry tests). Integrations sharing a command directory (e.g. the shared `.agents/skills/` used by Codex, Docker Agent, Muse, Zed, Antigravity), requiring dynamic paths (`generic --commands-dir`), or merging shared settings (Copilot) are **not** declared safe; `none` is safe because it generates no agent files. Check any integration's declaration with `specify integration list`.

- **Contribution contract**: three distinct paths exist for adding integrations, each with different review and validation obligations.
  - When to use: adding a built-in integration, publishing an external adapter, or listing one in the community catalog.
  - How: **Built-in** — implement against the public API in `specify_cli.integrations.base` (never private registries/loaders), add positive and negative tests, document setup/invocation/limitations in `docs/integrations/<key>.md`, link it from the integration index, and add catalog-schema discovery metadata; source registration follows the repository's contributor PR requirements. **External adapter** — package per the package contract and validate through the public path: register a local loopback test catalog, install, start a fresh CLI process, and exercise command/prompt dispatch with a harmless process double, covering lifecycle guarantees and file-ownership rules (tracked writes via `manifest.record_file`/`record_existing` with `whole`/`partial`/`shared` ownership, written before any overwrite). **Community catalog** — fork spec-kit, add an entry under `integrations` in `integrations/catalog.community.json` with a pinned archive URL (SHA-256 recommended), and open a PR; maintainers review listing metadata, not adapter implementations, and a listing grants no installation permission.

## Key Concepts

- **Integration key**: the exact identifier passed to `--integration <key>` (e.g. `cursor-agent`, `kiro-cli`, `command-code`); external IDs must match `integration.id` in the descriptor.
- **Default integration**: the single active integration recorded in `.specify/integration.json`; sole recipient of extension/preset registration and shared-template alignment.
- **Delivery route**: built-in (ships with CLI, no descriptor) versus external adapter (versioned package + descriptor + catalog entry + trust consent).
- **Format base**: the Python base class (`MarkdownIntegration`, `TomlIntegration`, `YamlIntegration`, `SkillsIntegration`, `IntegrationBase`) determining installed file format and default dispatch flags.
- **Skills layout vs commands layout**: directory-per-skill `speckit-<command>/SKILL.md` versus flat command files; some integrations (Copilot, Bob) support both and reject layout-changing upgrades while preset artifacts are registered.
- **Invocation separator**: the character between `speckit` and the command name in invocations — defaults to `.`, or `-` for `SkillsIntegration`; overridable per class or per mode.
- **Manifest**: hash-tracked record of generated files; uninstall/upgrade remove only unmodified tracked files (matching SHA-256) unless `--force`.
- **Discovery-only catalog**: a catalog source that permits `search`/`info`/`list --catalog` but not installation; the default community catalog is discovery-only.
- **Execution consent**: user-local trust bound to project + integration ID + verified package digest; copying a project does not transfer it.
- **Dispatch settings**: per-step `reasoning_effort`/`context_size` values gated by `check_dispatch_settings()` and translated only by opted-in adapters; violations raise `DispatchSettingsError` (a `ValueError` whose `setting` attribute names the setting).
- **`metadata.version`**: generated `SKILL.md` frontmatter records the supplying component's version when known; it does not perform stale-skill detection or upgrades.
- **Process double**: a harmless stand-in used to validate external adapters through the public install/dispatch path without real agent execution.

## Mental Models

Think of an integration as **renderer + registrar + optional dispatcher**: it renders shared templates into agent-native files, registers them in the agent's discovery location, and — only if CLI-capable — constructs headless invocations for workflow steps. IDE setup alone never implies dispatch support.

Use `switch <key>` when replacing the default with a not-yet-installed integration (it removes the outgoing default, installs the target, and registers enabled contributions); use `use <key>` when the target is already installed; use `upgrade <key>` after upgrading Spec Kit itself to refresh managed files.

Think of multi-install safety as a **static-path invariant**: safe integrations write to unique, fixed, non-overlapping roots with separate manifests, so two agents can coexist without cross-talk; anything dynamic, shared, or settings-merging needs `--force` and accepts the risk that agents see each other's instructions.

Think of the default integration as a **spotlight**: extensions and presets follow only the default, so switching the default re-scaffolds every enabled contribution for the newly active agent — and upgrading a non-default integration refreshes its core commands without re-registering its extension/preset layers.

## Anti-patterns

- **Manually editing generated agent commands or skills**: changes are overwritten by upgrades and break manifest hash tracking; maintain customizations in reviewed presets or project-local overrides instead.
- **Assuming IDE setup implies workflow CLI dispatch**: Cline, Firebender, Kilo Code, Lingma, Trae, Zed, SHAI, `none`, and `generic` explicitly cannot dispatch workflow command/prompt steps; Bob, Copilot, and Cursor need their separate CLI for dispatch even though IDE setup needs none.
- **Expecting installation from the default community catalog**: it is discovery-only; neither `--force` nor `--trust-integration` bypasses `install_allowed: false`. Review external adapter code before authorizing execution — catalog listing is not a security endorsement.
- **Editing installed external adapter code in place**: modified packages fail explicitly; publish a new archive/version and upgrade instead.
- **Passing `--integration-options` to `upgrade` without repeating kept options**: the value replaces all stored options (`--integration-options=""` clears them); re-running `specify init` likewise stores only the options passed to it.
- **Treating `--no-model-invocation` as a hard block**: it writes `disable-model-invocation: true` into core command skills, but the model can still read the `SKILL.md` as an ordinary file (Copilot CLI) or invoke a named skill through its Skill tool (Droid); extension skills stay model-invocable because mandatory extension hooks rely on the model invoking them.
- **Running `integration install --version`**: no such flag exists; catalog `releases` history is metadata only, and installs resolve the current release from an install-enabled catalog.
- **Uninstalling Hermes or legacy Kimi skills expecting modified-file protection**: Hermes uninstall removes every global `~/.hermes/skills/speckit-*` directory even if edited and without `--force`; Kimi legacy cleanup removes `.kimi/skills/speckit-*`/`speckit.*` directories identified by `metadata.author`/`metadata.source` without hash comparison. Back up first.

## Code Examples

```python
from specify_cli.integrations.base import SkillsIntegration


class SampleIntegration(SkillsIntegration):
    key = "sample-agent"
    config = {
        "name": "Sample Agent",
        "folder": ".sample-agent",
        "commands_subdir": "skills",
        "install_url": "https://example.com/sample-agent",
        "requires_cli": False,
    }
    registrar_config = {
        "dir": ".sample-agent/skills",
        "format": "markdown",
        "args": "$ARGUMENTS",
        "extension": "/SKILL.md",
    }
    multi_install_safe = True
```
- **What it demonstrates**: the minimal skills adapter — class metadata and registrar config that install `skills/speckit-<command>/SKILL.md` for an IDE-based agent; external packages pair this with an `integration.yml` whose ID/name match and whose `requires.speckit_version` covers tested host versions. It does not support non-interactive CLI dispatch.

```yaml
# .specify/integration-events.yml — project override for one integration
integrations:
  <key>:
    events:
      post_tool_use:
        - command: speckit.my-extension.check
          matcher: "*"
          timeout: 60
```
- **What it demonstrates**: runtime-event configuration — a valid override replaces the integration's entire event map (not just the listed events); `events: {}` disables all handlers, and `--events false` overrides every source.

```yaml
# Per-step Docker Agent dispatch configuration in a workflow step
- id: specify
  type: command
  command: speckit.specify
  integration: docker-agent
  integration_args:
    - ./agent.yaml
  integration_options:
    agent: root
    safety: balanced
  input:
    args: "Describe the feature"
```
- **What it demonstrates**: the structured per-step runtime configuration only a few adapters accept — `integration_args` takes at most one non-empty reference not starting with `-`; `integration_options` supports `agent` and `safety` (`strict`, `balanced`, `restricted`, `autonomous`); dispatch uses `run --exec` with the prompt placed after `--`.

## Reference Tables

### Integration coverage (all keys)

MIS = declared multi-install safe. "Shared" marks the common `.agents/skills/` directory. Dispatch entries name the exact CLI form; `--model`/output flags are forwarded only where listed.

| Key | Installed output | Invocation | MIS | Workflow dispatch |
| --- | --- | --- | --- | --- |
| `alquimia` | `.alquimia/skills/speckit-<cmd>/SKILL.md` | `/speckit-specify` | yes | `alquimia -p <prompt>`, `--model`, `--output-format json` |
| `amp` | `.agents/commands/` Markdown | `/speckit.specify` | no | `amp --execute <prompt>` + `--stream-json`; model **not** forwarded (`--mode` is agent mode) |
| `agy` | `.agents/skills/` (shared) | `/speckit-specify` | no | `agy --print <prompt>` + `--add-dir <root>`, `--model`, `--output-format json`; headless approval via `SPECKIT_AGY_ALLOW_ALL_TOOLS=1` |
| `auggie` | `.augment/commands/` Markdown | `/speckit.specify` | yes | `auggie -p <prompt>`, `--model`, `--output-format json` |
| `bob` | `.bob/skills/` (default) or legacy `.bob/commands/*.md` | intent-activated (`speckit-specify`) | no | `bob run --trust --accept-license <prompt>`, `-f pretty\|json`; model via `session.model` |
| `claude` | `.claude/skills/speckit-<cmd>/SKILL.md` | `/speckit-specify` | yes | `claude -p <prompt>`, `--model`, `--output-format json`; no permission-bypass flag |
| `cline` | `.clinerules/workflows/speckit-<cmd>.md` | `/speckit-specify` | yes | none (IDE only) |
| `codebuddy` | `.codebuddy/commands/` Markdown | `/speckit.specify` | yes | `codebuddy -p <prompt>`, `--model`, `--output-format json` |
| `codex` | `.agents/skills/` (shared) | `$speckit-specify` | yes | `codex exec <prompt>`, `--model`, `--json` |
| `command-code` | `.commandcode/skills/` | `$speckit-specify` | yes | `command-code -p <prompt>`, `--model`, `--output-format json` |
| `copilot` | `.github/skills/` (default); `--commands`: `.github/agents/*.agent.md` + `.github/prompts/*.prompt.md` + merged `.vscode/settings.json` | `/speckit-specify` | no | Copilot CLI; skills mode puts `/speckit-<cmd>` in the prompt, commands mode uses `--agent speckit.<cmd>`; headless adds `--yolo` |
| `cursor-agent` | `.cursor/skills/` | `/speckit-specify` | yes | `cursor-agent -p --trust --approve-mcps --force` (bypasses trust/MCP/tool prompts) |
| `devin` | `.devin/skills/` | `/speckit-specify` | no | `devin -p <prompt>`, `--model`; plain-text stdout even when JSON requested |
| `docker-agent` | `.agents/skills/` (shared) | `/speckit-specify` | no | `run --exec` with agent YAML; prompt after `--`; per-step `integration_args`/`integration_options` |
| `droid` | `.factory/skills/` | `/speckit-specify` | yes | `droid exec <prompt>`, `--model`, `--output-format json`; no permission-bypass flag |
| `dsh` | `.dsh/skills/` | `/speckit-specify` | yes | `dsh --profile headless <prompt>`; ignores model and structured output |
| `firebender` | `.firebender/commands/speckit.<cmd>.mdc` | `/speckit.specify` | yes | none (IDE only) |
| `forge` | `.forge/commands/speckit.<cmd>.md` (hyphenated frontmatter names) | `/speckit-specify` | no | `forge -p <prompt>`; no model or output flags |
| `gemini` | `.gemini/commands/speckit.<cmd>.toml` | `/speckit.specify` | yes | `gemini -p <prompt>`, `-m`, `--output-format json` |
| `goose` | `.goose/recipes/speckit.<cmd>.yaml` | recipe interface | no | `goose run --recipe <path>` for `/speckit.<cmd>` prompts, else `goose run -t <prompt>`; `--model`, `--output-format json` |
| `grok` | `.grok/skills/` | `/speckit-specify` | yes | `grok -p <prompt> --always-approve`; `--model`, `--output-format json` |
| `hermes` | `~/.hermes/skills/` **global** + empty project marker `.hermes/skills/` | `/speckit-specify` | no | `hermes chat -Q` with `-s` (skill preload) / `-q` (query), `-m`, `--format stream-json` |
| `junie` | `.junie/commands/speckit-<cmd>.md` | `/speckit-specify` | yes | `junie --task <prompt>`, `--model`, `--output-format json` |
| `kilocode` | `.kilo/commands/` Markdown (legacy `.kilocode/workflows/` fallback) | `/speckit.specify` | yes | none (IDE only) |
| `kimi` | `.kimi-code/skills/` (legacy `.kimi/skills/`) | `/skill:speckit-specify` | no | `kimi -p <prompt>`, `--model`, `--output-format stream-json` (not `json`) |
| `kiro-cli` | `.kiro/prompts/` Markdown prompts | dotted names via prompt interface | yes | `kiro-cli -p <prompt>`, `--model`, `--output-format json`; `kiro` accepted for detection only |
| `lingma` | `.lingma/skills/` | `/speckit-specify` | yes | none (IDE only) |
| `mcode` | `.minimax/skills/` | `/speckit-specify` | yes | `mcode exec <prompt>` with `--permission full`; `--model`, `--output-format json` |
| `muse` | `.agents/skills/` (shared) | `/speckit-specify` | no | `muse exec <prompt>`, `--model`, `--json` |
| `none` | shared `.specify/` scaffolding only; empty manifest | n/a | yes | none |
| `omp` | `.omp/commands/` Markdown | `/speckit.specify` | yes | `omp --print <prompt>` (positional), `--model`, `--mode json`; per-step `profile`/`thinking`/`tools` options |
| `opencode` | `.opencode/commands/` Markdown (legacy `.opencode/command/` fallback) | `/speckit.specify` | yes | `opencode run`; slash prompts become `--command <name>`; `-m`, `--format json` |
| `pi` | `.pi/prompts/` Markdown prompts | `/speckit.specify` | yes | `pi -p <prompt>`, `--model`, `--mode json` (JSONL); no MCP configuration |
| `qodercli` | `.qoder/skills/` (replaces legacy `.qoder/commands/`) | `/speckit-specify` | yes | `qodercli -p <prompt>`, `--model`, `--output-format json` |
| `qwen` | `.qwen/commands/` Markdown | `/speckit.specify` | yes | `qwen -p <prompt>`, `--model`, `--output-format json` |
| `rovodev` | `.rovodev/skills/` + `.rovodev/prompts/` wrappers + `.rovodev/prompts.yml` | `/speckit-specify` | no | `acli rovodev run <prompt>`; `--output-schema`; model **not** forwarded |
| `shai` | `.shai/commands/speckit.<cmd>.md` | dotted names | yes | none — adapter explicitly declines (CLI never loads `.shai/commands/`) |
| `tabnine` | `.tabnine/agent/commands/speckit.<cmd>.toml` | `/speckit.specify` | yes | `tabnine -p <prompt>`, `-m`, `--output-format json` |
| `trae` | `.trae/skills/` | `/speckit-specify` | yes | none (IDE only) |
| `vibe` | `.vibe/skills/speckit-<cmd>/SKILL.md` (Vibe ≥ v2.0.0) | `/speckit-specify` | yes | `vibe -p <prompt>`, `--output json`; model via `active_model`/`VIBE_ACTIVE_MODEL` |
| `zcode` | `.zcode/skills/` | `$speckit-specify` | yes | `zcode -p <prompt>`, `--output-format json`; model via in-session `/model` |
| `zed` | `.agents/skills/` (shared) | `/speckit-specify` | no | none (editor skills only) |
| `generic` | `--commands-dir <path>`: flat `speckit.<cmd>.md`, or `--skills` directories | `/speckit.specify` or `/speckit-specify` | no | none — selecting a directory teaches Spec Kit no executable |

### Command invocation spellings

| Integration or mode | SDD example | Extension example |
| --- | --- | --- |
| GitHub Copilot, default skills mode | `/speckit-specify` | `/speckit-bug-assess` |
| Dotted slash-command notation used in the references | `/speckit.specify` | `/speckit.bug.assess` |
| Codex, Command Code, ZCode skills | `$speckit-specify` | `$speckit-bug-assess` |
| Kimi skills | `/skill:speckit-specify` | `/skill:speckit-bug-assess` |

### Format bases (output-format contract)

| Base | Installed format | Typical command path | Default CLI dispatch |
| --- | --- | --- | --- |
| `MarkdownIntegration` | Markdown commands | `commands/speckit.plan.md` | `-p <prompt>`, `--model <model>`, `--output-format json` (when `requires_cli`) |
| `TomlIntegration` | TOML commands | `commands/speckit.plan.toml` | same, but model flag is `-m <model>` |
| `YamlIntegration` | YAML recipes | `recipes/speckit.plan.yaml` | none (`None`) |
| `SkillsIntegration` | Agent skills | `skills/speckit-plan/SKILL.md` | same as Markdown |
| `IntegrationBase` | Custom layout | defined by adapter | none (`None`) |

### Lifecycle commands

| Command | Key options | Behavior |
| --- | --- | --- |
| `specify integration install <key>` | `--script sh\|ps\|py`, `--force`, `--integration-options`, `--trust-integration` | Installs into current project; multi-install automatic only when all declared safe; failed setup rolls back; does not change the default |
| `specify integration use <key>` | `--force` | Sets default without uninstalling others; refreshes shared templates and registers enabled extensions/presets |
| `specify integration switch <key>` | `--force`, `--refresh-shared-infra`, `--integration-options`, `--trust-integration` | Target not installed: removes current default, installs target, makes it default. Target installed: behaves like `use` and rejects setup options |
| `specify integration upgrade [<key>]` | `--force`, `--script`, `--integration-options`, `--trust-integration` | Reinstalls with updated templates; blocks on modified files without `--force`; re-registers extensions/presets only for the active integration; rejects layout changes while presets are registered; missing manifest = nothing to upgrade |
| `specify integration uninstall [<key>]` | `--force` | Removes default (or named) integration; unmodified manifest-tracked files removed, modified preserved; extensions/presets stay installed; last removal does not auto-install `none` |
| `specify integration status [--json]` | `--json` | Read-only report: default, installed set, multi-install safety, missing/modified managed files, manifest and shared-infrastructure health; exits 0 for `ok`/`warning`, 1 for `error` |
| `specify integration list [--catalog]` / `search` / `info <id> [--versions]` | `--tag`, `--author` | Discovery; catalog commands never execute adapter code; `CLI Required` reflects `config.requires_cli`, not IDE-only status |

### Catalog resolution order

| Order | Layer | Notes |
| --- | --- | --- |
| 1 | `SPECKIT_INTEGRATION_CATALOG_URL` | Overrides all catalogs with a single URL |
| 2 | `.specify/integration-catalogs.yml` (project) | First configured layer replaces lower layers; `catalog add` requires HTTPS (plain HTTP rejected even on loopback); project sources removable by 0-based index |
| 3 | `~/.specify/integration-catalogs.yml` (user) | Same file format; `install_allowed: false` permits discovery only |
| 4 | Built-in defaults | `catalog.json` (maintained, always installable) + `catalog.community.json` (discovery-only by default) |

### Dispatch-settings mappings (per-step `reasoning_effort` / `context_size`)

| Integration | `reasoning_effort` | `context_size` |
| --- | --- | --- |
| GitHub Copilot | `--reasoning-effort <value>` (`none`, `minimal`, `low`, `medium`, `high`, `xhigh`, `max` in CLI 1.0.106) | `--context <value>` (`default`, `long_context`) |
| Codex CLI | `-c model_reasoning_effort="<value>"` (passed through unchanged) | `-c model_context_window=<value>` (positive whole number, ≤ 9223372036854775807; clamped to model max) |
| Claude Code | `--effort <value>` (`low`, `medium`, `high`, `xhigh`, `max` in 2.1.318) | not mapped — a step setting it fails; choose a long-context `model` instead |
| All others | step fails before the CLI runs unless the adapter declares `supported_dispatch_settings` | same |

Unsupported values fail before the agent CLI starts (the value can come from captured output, so Spec Kit keeps it out of error messages); pass newer values through `SPECKIT_INTEGRATION_<KEY>_EXTRA_ARGS` instead.

### Native runtime-event paths

| Integration | Native event file | Notes |
| --- | --- | --- |
| Copilot | `.github/hooks/speckit.json` | `session_start` stdout supplies context; `user_prompt_submit` stdout suppressed |
| Claude | `.claude/settings.json` | combine `--events false` with `--no-model-invocation` as needed |
| Codex | `.codex/config.toml` | same comment-preservation deletion rule as Vibe |
| Vibe | `.vibe/hooks.toml` | only `pre_tool_use`/`post_tool_use`/`stop` → `pre_tool`/`post_tool`/`post_agent`; entries carry `speckit_marker = true` |
| Cursor | `.cursor/hooks.json` | — |
| Devin | `.devin/hooks.v1.json` | — |
| Gemini / Qwen / Tabnine | `.gemini/settings.json` / `.qwen/settings.json` / `.tabnine/agent/settings.json` | prompt-submit/stop mapped to `BeforeAgent`/`AfterAgent`; timeouts converted to milliseconds |
| opencode | `.opencode/plugin/speckit-events.ts` | TypeScript plugin; reference merged into `opencode.json` |

## Worked Example

**Scenario**: a mixed-agent team wants one shared, agent-neutral repository baseline while each developer uses a different coding agent locally.

1. **Bootstrap neutral**: `specify init my-project --integration none`. This installs shared `.specify/` scaffolding (templates, scripts, constitution, bundled workflows) and no agent-specific files; the `none` integration's generated-file manifest is empty and it is declared multi-install safe.
2. **Developer A (Claude Code)** runs `specify integration switch claude` in their local checkout. Because `claude` is not yet installed, switch removes the current default (`none`), installs `.claude/skills/speckit-<command>/SKILL.md`, and makes `claude` the default — registering any enabled extensions/presets for it.
3. **Developer B (Copilot)** runs `specify integration switch copilot`, getting `.github/skills/` in their own checkout.
4. **Development proceeds**; each checkout carries only its own agent's generated files.
5. **Before staging a commit**, each developer runs `specify integration switch none`. Switch removes the outgoing default's unmodified manifest-tracked files (modified ones are preserved for review) and restores the neutral baseline.
6. **Verify**: `specify integration status` must show `none` as the only installed and default integration; review the Git diff and any retained agent files before committing. Teams can add CI checks on the committed baseline and optional pre-commit checks of staged files.

**Why it works**: `none` generates no agent files, so the committed baseline is agent-neutral; switch's modified-file preservation means local customizations survive the round-trip and surface in the diff rather than being silently deleted. **Failure mode**: committing while an agent integration is still the default leaks agent-specific commands into the shared baseline, and preserved modified files can linger unnoticed without the `status` check.

## Key Takeaways

1. Always invoke process commands **inside the agent**, using its native spelling (`/speckit-specify`, `/speckit.specify`, `$speckit-specify`, or `/skill:speckit-specify`); terminal commands are only for installation and lifecycle management.
2. Installing an integration never changes the default — run `specify integration use <key>` (or `switch`) and remember extensions/presets register only for the default.
3. Check multi-install safety with `specify integration list` before adding a second integration; shared-directory integrations (`.agents/skills/`) and dynamic-path ones (`generic`) need `--force` and carry cross-agent visibility risk.
4. Treat the default community catalog as discovery-only: review external adapter code, then install from an install-enabled catalog with `--trust-integration`; consent is bound to project + ID + package digest and does not survive project copies.
5. Use `upgrade` after Spec Kit updates, `switch` to replace the default, `use` for an already-installed target; repeat all desired `--integration-options` on every `upgrade` because the flag replaces stored options.
6. Do not assume workflow dispatch from IDE setup: verify the agent guide's dispatch row, and expect per-step `reasoning_effort`/`context_size` to fail unless the adapter explicitly translates them (Copilot and Codex translate both; Claude only `reasoning_effort`).
7. Never hand-edit generated files or installed adapter packages — use presets/project-local overrides for customization and publish new adapter versions for code changes; back up before uninstalling Hermes (global skills) or legacy Kimi skills, which bypass modified-file protection.

## Connects To

- **Ch 02 (installation/upgrade)**: CLI prerequisites, `specify init`, and the upgrade guide that `integration upgrade` depends on; a one-shot `uvx` invocation does not update the persistent `specify` executable.
- **Ch 03 (SDD foundations/quickstart)**: the first SDD process is invoked through the chosen integration's command spelling.
- **Ch 09 (contracts/evolution/customization)**: project-local overrides and presets are the sanctioned alternative to editing generated integration files.
- **Ch 10 (core CLI/configuration/local development)**: the `specify` CLI surface and the checkout setup required for built-in integration development.
- **Ch 11 (catalogs/trust/community)**: shared catalog discovery, trust, and private-source guidance; the community integrations directory generated from the catalog.
- **Ch 13 (extensions)**: extension commands and skill resources register only for the default integration; `generic` documents extension add/remove behavior in a custom `--commands-dir`.
- **Ch 14 (presets)**: preset overrides follow the default integration and block layout-changing upgrades until removed.
- **Ch 15–16 (workflows/workflow steps)**: workflow CLI dispatch, per-step `integration_args`/`integration_options`, and the `reasoning_effort`/`context_size` contract execute through these adapters.
- **Ch 17 (bundles)**: `specify bundle` commands carrying presets re-register skills and can revert `--no-model-invocation` customizations.
- **PEP 440**: version strings and specifiers required in descriptors and catalog entries.
- **Agent Skills convention**: the `speckit-<command>/SKILL.md` directory layout with YAML frontmatter used by most skills-backed integrations.
- **POSIX shell quoting / SHA-256**: parsing rules for `SPECKIT_INTEGRATION_<KEY>_EXTRA_ARGS` and the content hashes underlying manifest cleanup and package trust.

<!-- Sources: integrations/index.md, integrations/cli.md, integrations/api.md, integrations/catalog.md, integrations/contributing.md, integrations/generic.md, integrations/none.md, integrations/agy.md, integrations/alquimia.md, integrations/amp.md, integrations/auggie.md, integrations/bob.md, integrations/claude.md, integrations/cline.md, integrations/codebuddy.md, integrations/codex.md, integrations/command-code.md, integrations/copilot.md, integrations/cursor-agent.md, integrations/devin.md, integrations/docker-agent.md, integrations/droid.md, integrations/dsh.md, integrations/firebender.md, integrations/forge.md, integrations/gemini.md, integrations/goose.md, integrations/grok.md, integrations/hermes.md, integrations/junie.md, integrations/kilocode.md, integrations/kimi.md, integrations/kiro-cli.md, integrations/lingma.md, integrations/mcode.md, integrations/muse.md, integrations/omp.md, integrations/opencode.md, integrations/pi.md, integrations/qodercli.md, integrations/qwen.md, integrations/rovodev.md, integrations/shai.md, integrations/tabnine.md, integrations/trae.md, integrations/vibe.md, integrations/zcode.md, integrations/zed.md -->
