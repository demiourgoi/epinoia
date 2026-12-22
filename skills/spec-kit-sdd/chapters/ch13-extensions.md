# Chapter 13: Extensions

## Core Idea

Extensions are modular, independently versioned packages that add commands, hooks, runtime events, templates, and scripts to Spec Kit without changing core source code. They install into `.specify/extensions/<id>/`, register with the active coding-agent integration, and are gated by a catalog trust model that separates discovery from installation.

## Frameworks Introduced

- **Extension manifest (`extension.yml`, `schema_version: "1.0"`)**: the declarative package contract — `extension` metadata, `requires` (`speckit_version`, `tools`, `commands`, `scripts`), `provides` (`commands`, `templates`, `scripts`, `config`), plus top-level `hooks`, `events`, `tags`, `defaults`.
  - When to use: packaging any new capability (tool integration, automation, quality gate).
  - How: at least one of `provides.commands`/`templates`/`scripts`, `hooks`, or `events` is required; command names must match `^speckit\.[a-z0-9-]+\.[a-z0-9-]+$`; `requires.speckit_version` is checked as a `packaging.specifiers.SpecifierSet` against the installed version.
  - Failure mode: a `strategy` key on a template or script entry is rejected with a `ValidationError` — extension contributions always resolve as `replace`; composable strategies are preset-only (Ch 14).

- **Catalog trust model**: a security boundary between install sources (`install_allowed: true` — catalogs you own and vet) and discovery-only catalogs (`install_allowed: false` — e.g. the built-in `community` catalog), which are searchable but not installable.
  - When to use: adding any catalog or installing third-party code.
  - How: vet the release archive, then either install that one release via `specify extension add <name> --from <archive-url>` or curate your own catalog marked `install_allowed: true`.
  - Failure mode: flipping an unvetted discovery-only catalog to `install_allowed` defeats the discovery/installation separation; a `verified` badge is maintainer-set metadata, not a code-audit guarantee.

- **Catalog stack resolution**: `SPECKIT_CATALOG_URL` env var → project `.specify/extension-catalogs.yml` → user `~/.specify/extension-catalogs.yml` → built-in defaults (`default` catalog at priority 1, install allowed; `community` at priority 2, discovery-only). Empty or malformed files (including `catalogs: []`) fail closed with a validation error. Within the stack, lower priority numbers win (first matching extension ID takes the entry); exact-version lookup never falls back to another catalog.

- **Hooks vs runtime events**: declarative hooks surface extension commands before/after Spec Kit commands (`after_tasks`, …) as prompts in the same session; runtime events (`session_start`, `pre_tool_use`, `post_tool_use`, `user_prompt_submit`, `stop`, `session_end`) react to coding-agent lifecycle and execute the referenced command template's `scripts` entry directly — its Markdown body is not sent to the agent. Each integration supports a subset of canonical events.

- **Layered configuration** (merged highest priority last): (1) extension defaults — top-level `defaults` merged with `config.defaults`, the latter winning conflicts; (2) project config `<id>-config.yml`; (3) gitignored `local-config.yml`; (4) `SPECKIT_{EXTENSION}_*` environment variables. `ConfigManager` performs the merge only when the extension calls it; Spec Kit does not inject merged config into commands, interpolate YAML `${...}` strings, or validate `config_schema`.

- **Community publishing contract**: submit via the Extension Submission issue template only — direct PRs editing `extensions/catalog.community.json` are closed. Flow: issue (`triage-must-have`) → maintainer applies `extension-submission` label → automated validation → draft catalog PR → maintainer merge. See the submission-validation table below.

## Key Concepts

- **Extension ID**: matches `^[a-z0-9-]+$` at runtime; community submissions require the stricter `^[a-z][a-z0-9-]*$`.
- **Namespaced command**: `speckit.{extension-id}.{command-name}`; legacy two-segment names are normalized with warnings. Manifests keep the dotted form; Copilot renders hyphenated skills (`/speckit-my-ext-hello`).
- **Version**: PEP 440 accepted (`1.0`, `v1.0.0`, `1.0.0-beta`), SemVer `X.Y.Z` recommended; community submissions require digits-only `X.Y.Z` with no `v` prefix.
- **Resolution priority**: integer, default 10, lower = higher precedence for contributed artifacts; ties by extension ID. Installation rejects command-name/alias collisions with installed extensions and normalized output-name collisions with core commands — priority never permits duplicate command names.
- **Registry** (`.specify/extensions/.registry`): JSON state — version, manifest hash, `enabled`, `priority`, provenance (`"local"` or `{"kind":"catalog","catalog":"<name>"}`), per-integration registered commands/skills.
- **Skill resources**: optional per-command `resources` list copying extension files into generated skills; a non-empty list enables copy mode — no path rewriting, hash-tracked copies, unowned/modified destinations kept unless `--force`.
- **`.extensionignore`**: single root gitignore-style file (pathspec) excluding development files from the installed copy; itself always excluded.

## Mental Models

- Think of the catalog trust model as a security boundary between discovery and installation — search results are leads, not endorsements.
- Use `--dev <path>` when iterating locally, `--from <url>` for one specific vetted release, and plain ID installs only from install-allowed catalogs.
- Think of hooks as "prompt around a Spec Kit command" and runtime events as "run a script when the agent lifecycle fires" — declared, validated, and executed differently.
- Use `__SPECKIT_COMMAND_<NAME>__` tokens when one command body references another, so rendering stays portable across integrations.

## Anti-patterns

- **Treating `verified` or community-catalog listing as a safety guarantee**: maintainers check catalog metadata, not code; vet the source and archive yourself. Direct `--from` installs show a security warning because they bypass catalog selection.
- **Relying on the `installed` list in `.specify/extensions.yml` as a version lock**: it is not one; `specify extension update` can install a newer version. Pin with `--version <v>` and record the install command.
- **Hard-coding another command's invocation in a command body**: breaks portability; use the `__SPECKIT_COMMAND_<NAME>__` token.
- **Adding `strategy` to extension-provided templates or scripts**: rejected with a `ValidationError`; use presets for `wrap`/`prepend`/`append`.
- **Expecting `settings.auto_execute_hooks` to automate hooks**: reserved and currently not consulted; current command templates surface hooks in configured YAML order and skip disabled hooks and hooks with non-empty `condition`.
- **Using `!` negation inside an excluded directory in `.extensionignore`**: excluded directories are never traversed (`tests/` + `!tests/important.py` loses the file); exclude contents individually.
- **Assuming `disable` blocks execution**: non-generic integrations can retain invocable generated files, and a failed best-effort runtime-event refresh can leave a stale native hook active (retry with `specify integration upgrade <key>`).

## Code Examples

```yaml
# extension.yml — manifest schema_version "1.0"
schema_version: "1.0"

extension:
  id: "my-ext"                          # ^[a-z0-9-]+$
  name: "My Extension"
  version: "1.0.0"                      # PEP 440; SemVer recommended
  description: "My custom extension"
  author: "Your Name"
  repository: "https://github.com/you/spec-kit-my-ext"
  license: "MIT"

requires:
  speckit_version: ">=0.1.0"            # parsed as a SpecifierSet
  tools:
    - name: "my-tool"
      required: true
      version: ">=1.0.0"
  commands:
    - "speckit.tasks"

provides:
  commands:
    - name: "speckit.my-ext.hello"      # speckit.{ext-id}.{cmd}
      file: "commands/hello.md"
      description: "Say hello"
  config:
    - name: "my-ext-config.yml"
      template: "my-ext-config.template.yml"
      description: "Extension configuration"
      required: false

hooks:
  after_tasks:
    command: "speckit.my-ext.hello"
    optional: true
    prompt: "Run hello command?"

events:
  session_start:
    command: speckit.my-ext.initialize  # command template with runnable scripts

tags: ["example", "utility"]
```

- **What it demonstrates**: the complete manifest contract — metadata, requirements, a namespaced command, a config template, a declarative hook, and a runtime event — with the exact patterns and defaults the installer validates.

```python
from pathlib import Path
from specify_cli.extensions import ConfigManager

config = ConfigManager(Path.cwd(), "my-ext").get_config()
endpoint = config.get("api", {}).get("endpoint")
```

- **What it demonstrates**: the supported way to load layered configuration (defaults → project → local → `SPECKIT_MY_EXT_*` env vars, env components becoming nested keys); run from the project root. Values remain strings and `${...}` is never expanded.

## Reference Tables

### `specify extension` CLI (all require an initialized project)

| Command | Purpose | Key options |
| --- | --- | --- |
| `search [query]` | Search all active catalogs at once; results annotated with source catalog and install status | `--tag`, `--author`, `--verified` |
| `add <name>` | Install from catalog, URL, or local directory | `--dev <path>`, `--from <url>`, `--version <v>`, `--force`, `--priority <N>` (default 10) |
| `remove <name>` | Remove; config backed up by default | `--keep-config`, `--force` |
| `list` | List installed extensions | `--json`, `--available`/`--all` (installed + hint; no catalog query) |
| `info <name>` | Details for installed or available extension | `--versions`, `--json` (not combinable; usage error exit 2) |
| `update [<name>]` | Update one or all; bundled extensions (e.g. `agent-context`, `git`) install from the shipped copy | — |
| `enable` / `disable <name>` | Toggle participation in resolution | disable is not a universal execution block |
| `set-priority <name> <N>` | Change artifact resolution priority | lower wins; ties by extension ID |
| `catalog list / add <url> / remove <name>` | Manage `.specify/extension-catalogs.yml` | `add`: `--name` (required), `--priority` (default 10), `--install-allowed`/`--no-install-allowed` (default off), `--description` |

Install pipeline: download advertised archive (bundled extensions use the shipped copy) → validate manifest → check version compatibility → install to `.specify/extensions/<id>/` → register commands with the coding agent → scaffold config templates without overwriting existing configuration. `--version` cannot combine with `--dev` or `--from`; it uses only the winning catalog source and verifies the downloaded archive's ID and version. Catalog caches expire after one hour; catalog URLs must use HTTPS, including localhost.

### Manifest validation rules

| Field | Rule | Valid | Invalid |
| --- | --- | --- | --- |
| `extension.id` | `^[a-z0-9-]+$` | `my-ext`, `tool-123` | `MyExt`, `my_ext`, `my ext` |
| `extension.version` | PEP 440 | `1.0.0`, `1.0`, `v1.0.0`, `1.0.0-beta` | `latest`, `not-a-version` |
| `requires.speckit_version` | non-empty specifier string | `>=0.1.0`, `>=0.1.0,<2.0.0`, `==0.1.0` | `0.1.0`, `latest` |
| `provides.commands[].name` | `^speckit\.[a-z0-9-]+\.[a-z0-9-]+$` | `speckit.my-ext.hello` | `other-ext.hello`, `speckit.my-ext.Create` |
| `provides.templates/scripts[].name` | `^[a-z0-9-]+$` (plain slug, not namespaced) | `myext-template` | `speckit.my-ext.template` |
| contribution `file` | relative to extension root | `commands/hello.md` | `/abs/path.md`, `../outside.md` |
| `provides.*.strategy` | not authorable | (omitted — always `replace`) | any `strategy` key → `ValidationError` |

### Configuration layers (highest priority last)

1. **Extension defaults** — top-level `defaults` merged with `config.defaults` (`config.defaults` wins conflicts)
2. **Project config** — `.specify/extensions/<id>/<id>-config.yml`
3. **Local overrides** — `local-config.yml` (gitignored)
4. **Environment variables** — `SPECKIT_{EXTENSION}_{KEY}`: ID uppercased, hyphens → underscores; each later underscore-separated component becomes a nested lowercase key (`SPECKIT_JIRA_PROJECT_KEY` sets `project.key`); values remain strings

### Hook events, fields, and runtime events

- Core hook events: `before_`/`after_` × `specify`, `plan`, `tasks`, `implement`, `analyze`, `checklist`, `clarify`, `constitution`, `converge`; the bundled `bug` extension adds `before_`/`after_` × `bug_assess`, `bug_fix`, `bug_test`.
- Hook fields: `command`, `priority` (integer ≥ 1, default 10 — `HookExecutor` sort metadata; current command templates use configured YAML order instead), `optional` (default `true`), `prompt`, `description`, `condition` (`config.<path>` or `env.<VAR>` with `is set`, `==`, `!=`; current templates skip non-empty conditions). Each event accepts a single mapping or a list; a repeated `command` in one list is deduped last-wins.
- Canonical runtime events: `session_start`, `pre_tool_use`, `post_tool_use`, `user_prompt_submit`, `stop`, `session_end`; events execute the referenced command's `scripts` entry directly.

### Command-reference tokens and script path rewriting

| Command file | Token | Copilot rendering |
| --- | --- | --- |
| `speckit.bug.fix.md` | `__SPECKIT_COMMAND_BUG_FIX__` | `/speckit-bug-fix` |
| `speckit.agent-context.update.md` | `__SPECKIT_COMMAND_AGENT-CONTEXT_UPDATE__` | `/speckit-agent-context-update` |

Encoding: uppercase the name, drop the `speckit.` prefix, turn each dot into `_`; hyphens inside a segment are kept. Script paths: a reference with two or more `../` segments (e.g. `../../scripts/bash/helper.sh`) targets project core scripts (`.specify/scripts/bash/helper.sh`); a bare `scripts/helper.sh` targets `.specify/extensions/<id>/scripts/helper.sh`. Use `{SCRIPT}` in the body to invoke the selected variant; `$ARGUMENTS` holds user input.

### Catalog entry schema (selected fields)

| Field | Required | Notes |
| --- | --- | --- |
| `name`, `version`, `description` | Yes | description under 200 characters for community submissions; the mapping key is the authoritative extension ID |
| `download_url` | For archive releases | bundled entries (`bundled: true`) can omit it |
| `sha256` | No | verified before install when supplied; case-insensitive `sha256:` prefix allowed |
| `requires.speckit_version` / `requires.tools` | For submission / No | tools: objects with required `name`, optional `version`, `required` (default `false`) |
| `releases` | No | historical releases keyed by version; each needs its own `download_url` + `sha256`; must not repeat the current version; PEP 440-equivalent spellings (`v1.0`/`1.0`) select the same release |

### Community submission validation (stricter than runtime)

- ID matches `^[a-z][a-z0-9-]*$`; version is `X.Y.Z` digits only, no `v` prefix (the release tag may carry a `v` prefix or scope, but its version must match the submitted version).
- Repository is public and contains `extension.yml`, `README.md`, and `LICENSE`.
- Download URL belongs to that same repository and uses `https://github.com/<owner>/<repo>/archive/refs/tags/<tag>.zip` or `https://github.com/<owner>/<repo>/releases/download/<tag>/<asset>.zip`; floating `releases/latest/` URLs are rejected.
- The archive must be accessible; a submitted SHA-256 must match the downloaded archive (automation records the digest even when none was submitted). These are metadata and archive-provenance checks, not a review of extension code.

### Python API (`specify_cli.extensions`)

- `ExtensionManifest(path)`: properties `id`, `name`, `version`, `requires_speckit_version`, `commands`, `templates`, `scripts`, `hooks`; `get_hash()`
- `ExtensionRegistry(extensions_dir)`: `add`/`remove`/`get`/`list`/`is_installed` over the JSON registry
- `ExtensionManager(project_root)`: `install_from_directory`, `install_from_zip`, `remove(keep_config=...)`, `list_installed`, `check_compatibility`
- `CatalogEntry` / `ExtensionCatalog(project_root)`: `get_active_catalogs`, `search`/`get_extension_info` (annotated `_catalog_name`, `_install_allowed`), `clear_cache`
- `HookExecutor(project_root)`: `register_hooks`, `get_hooks_for_event` (ascending `priority`, stable ties), `should_execute_hook`; `CommandRegistrar`: `register_commands_for_claude`, `parse_frontmatter`
- `version_satisfies(version, specifier)`; exceptions `ExtensionError` (base), `ValidationError`, `CompatibilityError`

## Worked Example

Build and install the minimal extension from the development guide, end to end:

1. **Scaffold** `my-extension/` with `extension.yml`:
   ```yaml
   schema_version: "1.0"
   extension:
     id: "minimal"
     name: "Minimal Extension"
     version: "1.0.0"
     description: "Minimal example"
   requires:
     speckit_version: ">=0.1.0"
   provides:
     commands:
       - name: "speckit.minimal.hello"
         file: "commands/hello.md"
   ```
2. **Author the command** `commands/hello.md`: YAML frontmatter (`description`) plus a Markdown body using `$ARGUMENTS`; reference other commands only via `__SPECKIT_COMMAND_<NAME>__` tokens.
3. **Install in development mode** from an initialized project configured for Copilot skills:
   ```bash
   specify integration install copilot --integration-options="--skills"
   specify extension add --dev /path/to/my-extension
   ```
4. **Verify**: `specify extension list` shows `✓ Minimal Extension (v1.0.0)`; the generated skill exists at `.github/skills/speckit-minimal-hello/SKILL.md`.
5. **Invoke** in Copilot chat (not the terminal): `/speckit-minimal-hello world`.
6. **Layer configuration** (for extensions with config): copy the template to `<id>-config.yml`, add a gitignored `local-config.yml`, set `SPECKIT_<EXT>_*` env vars — the extension's own `ConfigManager` call resolves the merge.
7. **Iterate or remove**: reinstall with `--dev` after edits; `specify extension remove minimal` backs up configuration by default (`--keep-config` leaves it, `--force` skips confirmation).

Why it works: the manifest declares one namespaced command, the ID and command name satisfy the validation patterns, and the dev install copies the package into `.specify/extensions/minimal/` and registers it with the active integration. Failure mode to avoid: shipping a content change without a version bump — update offers are version-driven, so installed copies never receive it automatically.

## Key Takeaways

1. Vet before installing: the community catalog is discovery-only, `verified` is metadata not audit, and direct `--from` installs bypass catalog selection by design.
2. Keep manifests canonical: lowercase-hyphenated IDs, `speckit.{ext-id}.{cmd}` names, PEP 440 versions, relative file paths — legacy forms are only normalized with warnings.
3. Extension templates and scripts always resolve as `replace`; use presets (Ch 14) for `wrap`/`prepend`/`append` composition.
4. Hooks prompt around Spec Kit commands; runtime events execute scripts on agent lifecycle — do not rely on `auto_execute_hooks`.
5. Configuration layering happens only when the extension loads it (`ConfigManager` or equivalent); env vars become nested string keys and `${...}` is never interpolated.
6. Pin versions explicitly for reproducible installs and bump the version on every content change (update offers are version-driven).
7. Publish through the Extension Submission issue template with a pinned archive URL — never a hand-edited catalog PR.

## Connects To

- **Ch 11 (catalogs/trust/community)**: same discovery-vs-install trust boundary and submission-via-issue flow for community content.
- **Ch 12 (integrations)**: extension commands register with the active coding-agent integration; layout and invocation syntax are integration-specific.
- **Ch 14 (presets)**: presets compose over extension contributions; composable strategies are preset-only, and presets can declare advisory dependencies on extensions.
- **Ch 10 (core CLI/configuration)**: `specify extension` runs alongside core CLI configuration, `~/.specify/auth.json` authentication, and TLS settings (`SSL_CERT_FILE`) used by private catalogs.
- **Agent Skills specification (agentskills.io)**: generated skills follow this standard, which does not guarantee the shell's working directory is the skill root.

<!-- Sources: extensions/overview.md, extensions/cli.md, extensions/catalogs.md, extensions/developing.md, extensions/api.md, extensions/publishing.md -->
