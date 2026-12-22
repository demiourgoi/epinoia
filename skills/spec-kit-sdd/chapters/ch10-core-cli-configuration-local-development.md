# Chapter 10: Core CLI, Configuration & Local Development

## Core Idea
`specify` keeps configuration explicit and safe by default: project and feature selection are two independent axes, every asset is inspectable through a read-only JSON artifact surface, and HTTP authentication is opt-in and host-scoped.

## Frameworks Introduced

- **Two-axis project/feature resolution**: `SPECIFY_INIT_DIR` selects the **project** (directory containing `.specify/`); `SPECIFY_FEATURE_DIRECTORY` or `.specify/feature.json` selects the **feature** — independent, project first, then feature.
  - When to use: CI/non-interactive runs, monorepo targeting, concurrent agents on one checkout.
  - How: set `SPECIFY_INIT_DIR` to the project root (must exist and contain `.specify/`; invalid values error, never fall back); pin the feature via `SPECIFY_FEATURE_DIRECTORY`; add `SPECIFY_FEATURE_NO_PERSIST=1` when agents share a checkout so none overwrites another's `.specify/feature.json`.

- **Persisted filesystem policy**: only `specify init` accepts `--allow-symlinks`; it records `allow_symlinks: true` in `.specify/init-options.json` (omitted → `false`, even on re-init), read fresh per invocation.
  - When to use: migrated FileHelper operations must persist contained symlinks; default is deny.
  - How: pass the flag at init or edit the JSON boolean (edits take effect immediately); missing key = deny; non-boolean or unreadable config = error, not fallback; `.specify/` and `init-options.json` must stay non-symlinked below the trusted root even in allow mode.
  - Failure mode (migration limit): only FileHelper operations enforce this today — not every filesystem operation.

- **Artifact introspection**: `specify artifact` answers "what exists and what is the full composition stack?"; `specify preset resolve <name>` answers "which file wins for this preset-managed name?".
  - When to use: debugging which layer (built-in, preset, extension, project override) supplies a command/template/script/hook, or auditing an unfamiliar project.
  - How: `specify artifact list --json`, `specify artifact info <name|kind:name> --json` (`--kind` narrows), `specify artifact lookup <lookupId> --json`. All require `--json`; omitting it exits `2` with usage on stderr.
  - Why it works: each stack row carries provenance (`layer`, `sourceId`, `manifestPath`, `sourcePath`, `lookupId`), so composition is inspectable rather than implicit.

- **Opt-in host-scoped authentication**: no credentials are sent unless `~/.specify/auth.json` maps hosts to providers and schemes.
  - When to use: private catalogs, extension downloads, release checks (GitHub / Azure DevOps / Bitbucket).
  - How: create `auth.json` (`providers` array: `hosts`, `provider`, `auth`, `token_env`), `chmod 600` it, set the named variable — a token variable alone configures nothing.
  - Why it works: credentials attach only after hostname matching, strip on redirects leaving declared hosts, and unsafe URLs are rejected before any request.

- **Experimental stdio MCP server** (`specify mcp`): read-only, local-only MCP over **stdio only** — no HTTP/SSE/daemon; stdout carries protocol frames, so no banner or logs print there.
  - When to use: an MCP host inspecting version, artifacts, and installed workflows offline.
  - How: launch `specify mcp` as a subprocess; call `specify_version`, `specify_artifact_list`, `specify_artifact_info`, `specify_workflow_list`.
  - Failure mode: no mutations or workflow execution; no `specify_artifact_lookup` tool; generic list/describe/run tools support only `version`; contracts may change before stability.

- **Isolated local-development loop**: separate `.venv` per checkout or worktree, editable install, explicit executable paths; environment activation is not required.
  - When to use: contributing to the CLI, helpers, or docs.
  - How: `uv sync --extra test` → `uv pip install --python .venv/bin/python -e .` → run pytest and the CLI only via `.venv/` paths → test in a disposable project initialized *outside* the checkout → `uv build` for packaging. Python source edits need no reinstall; explicit paths isolate local changes from global releases.

## Key Concepts

- **Artifact**: any command, template, script, or hook exposed in a project from any layer — built-in, preset, extension, or `.specify/templates/overrides/`; Skills (`.github/skills/**/SKILL.md`) are excluded as integration-specific output.
- **Composition stack**: ordered layers per artifact; index `0` wins for commands/templates/scripts (strategies `replace`/`wrap`/`prepend`/`append`); hooks are additive (`additive`, `hidden: false`), keyed `hook:{encodedEventName}:{encodedTargetCommand}` with UTF-8 percent-encoding, their `active`/`registered` flags reflecting registration in `.specify/extensions.yml`.
- **active vs hidden**: independent labels — `active` is `true` only at index `0` for named artifacts; only layers below the first `replace` are `hidden`.
- **lookupId vs id**: `lookupId` = `{layer}:{sourceId}:{kind}:{name}` using the *installed* provider ID (may differ from the manifest's logical `id`); project overrides use synthetic `project:_:{kind}:{name}`; built-ins have none. `artifact info` round-trips on `id` (`{kind}:{name}`).
- **Feature label vs directory**: `SPECIFY_FEATURE` overrides only the label core helpers report (verbatim, never inspecting Git); with only it set, `get_feature_paths` fails — use `SPECIFY_FEATURE_DIRECTORY` or `.specify/feature.json`.
- **Managed `.specify/.gitignore`**: excludes machine-local `feature.json` and `extensions/*/local-config.yml` while keeping the rest shareable; tracked in the shared-infrastructure manifest (edits survive re-init); kept by `specify integration uninstall`.
- **Feature naming helpers**: UTF-8 names retain Unicode letters/digits (`添加用户` → `001-添加用户`); `--short-name` (Bash/Python) / `-ShortName` (PowerShell) overrides; punctuation-only input can yield an empty suffix (`001-`) with a stderr warning; non-ASCII Bash names need a UTF-8 locale and Python 3, and a non-empty `LC_ALL` is enforced.

## Mental Models

- Think of project and feature selection as two independent dials — project first, then feature; neither implies the other.
- Think of the artifact stack as a layered cake: index `0` is the slice you get, and "not active" ≠ "cut out" unless a `replace` sits above.
- Use `specify artifact` for "what exists and how is it composed"; use `specify preset resolve` for "which file wins".
- Think of authentication as a host-gated credential dispenser: no matching `hosts` entry means no `Authorization` header, period.

## Anti-patterns

- **Expecting `SPECIFY_FEATURE` to locate the feature directory**: it only overrides the reported label.
- **Assuming `allow_symlinks: true` protects the whole project**: only FileHelper operations enforce it today.
- **Setting `GH_TOKEN` without `auth.json`**: all requests stay unauthenticated.
- **Inline `token` or loose permissions on `auth.json`**: prefer `token_env` and `chmod 600`.
- **Testing a checkout through a global `specify`**: use the checkout's absolute `.venv` path so tests exercise your changes.
- **Expecting `specify init` to enable git workflows**: the git extension is not installed by default — run `specify extension add git`.
- **Using the deprecated `--skip-tls` flag**: it is a no-op; configure `SSL_CERT_FILE` / `HTTPS_PROXY` / `HTTP_PROXY` instead.

## Code Examples

```bash
# Non-interactive project + feature selection from a monorepo root
export SPECIFY_INIT_DIR=apps/web            # project root: directory containing .specify/
export SPECIFY_FEATURE_DIRECTORY=specs/001-photo-albums
export SPECIFY_FEATURE_NO_PERSIST=1         # concurrent agents: don't overwrite feature.json
specify extension list                      # project-scoped commands honor SPECIFY_INIT_DIR
```
- **What it demonstrates**: the two resolution axes together — project first, then feature — with persistence disabled for concurrent agents.

```json
{
  "providers": [
    {
      "hosts": ["github.com", "api.github.com", "raw.githubusercontent.com", "codeload.github.com"],
      "provider": "github",
      "auth": "bearer",
      "token_env": "GH_TOKEN"
    }
  ]
}
```
- **What it demonstrates**: opt-in host-scoped authentication — credentials attach only to listed hosts; the token stays in the environment, not the file.

## Reference Tables

### Core commands

| Command | Purpose | Key notes |
| --- | --- | --- |
| `specify init [<project_name>]` | Scaffold a project | `--here`, `--force`, `--integration <key>`, `--script sh\|ps\|py`, `--preset <id>`, `--allow-symlinks` (only `init`), `--ignore-agent-tools`; non-interactive default: `copilot` |
| `specify check` | Report available agent tools | Offline; exits successfully when the scan completes; honors `SPECIFY_INIT_DIR`; works projectless |
| `specify version` | Version/runtime/system info | `--features`, `--json` (complete JSON); `runtime.openssl` `null` when unavailable; failures: empty stdout + one sanitized JSON error on stderr; `specify --version` / `-V` |
| `specify self check` | Compare local CLI to latest release | Run when behavior looks like an older version |
| `specify mcp` | Experimental MCP server | stdio only; read-only tools |
| `specify artifact list\|info\|lookup` | Artifact introspection | `--json` required; exit `2` = usage error (plain stderr), exit `1` = JSON error envelope on stderr |

### Environment variables

| Variable | Effect |
| --- | --- |
| `SPECKIT_INTEGRATION_DEFAULT` | Fallback integration when `--integration` omitted; unknown key → warning + `copilot`; explicit flag wins |
| `SPECIFY_INIT_DIR` | Project root for project-scoped commands and helpers; must exist and contain `.specify/`; `init` uses its explicit target instead |
| `SPECIFY_FEATURE_DIRECTORY` | Active feature directory, overriding `.specify/feature.json`; relative joins project root without containment check; absolute used as-is |
| `SPECIFY_FEATURE` | Feature **label** only, returned verbatim by helpers; does not locate the directory |
| `SPECIFY_FEATURE_NO_PERSIST` | `1`/`true` stops core scripts writing `.specify/feature.json` |
| `GIT_BRANCH_NAME` | With the optional Git extension, exact branch name (≤ 244 UTF-8 bytes) |
| `SPECKIT_INTEGRATION_CATALOG_URL`, `SPECKIT_CATALOG_URL`, `SPECKIT_PRESET_CATALOG_URL`, `SPECKIT_WORKFLOW_CATALOG_URL`, `SPECKIT_STEP_CATALOG_URL` | Each replaces the entire active catalog stack for its type — **the resulting source allows installation**, so use only a trusted catalog; unset restores normal resolution. Bundles have no environment override |
| `SPECKIT_INTEGRATION_<KEY>_EXECUTABLE` / `_EXTRA_ARGS` | Override executable / add POSIX-quoted args for integration dispatch (`<KEY>` = uppercased key, hyphens → underscores: `kiro-cli` → `KIRO_CLI`) |
| `SPECKIT_COPILOT_ALLOW_ALL_TOOLS` | Copilot dispatch adds `--yolo` by default; set `0` to prevent (`SPECKIT_ALLOW_ALL_TOOLS` = deprecated fallback). Antigravity: `SPECKIT_INTEGRATION_AGY_ALLOW_ALL_TOOLS` / `SPECKIT_AGY_ALLOW_ALL_TOOLS` = `1`/`true`/`yes`/`on` adds `--dangerously-skip-permissions` |
| `SPECKIT_WORKFLOW_RUN_ID` | Overrides the generated run ID (ASCII letter/digit start; letters/digits/hyphens/underscores only; reuse overwrites saved run state). `SPECKIT_WORKFLOW_DIR` is set by Specify in shell steps — an output, not an override |
| `SPECKIT_<EXTENSION>_<KEY>` | `ConfigManager` extension config: uppercased ID, hyphens → underscores, remaining components form nested keys (`SPECKIT_JIRA_PROJECT_KEY` → `project.key`); overrides other layers |
| `SPECKIT_PYTHON_EXECUTABLE` | Python interpreter for core helpers (Python 3 + PyYAML for preset manifests); `SPECKIT_PYTHON` = deprecated fallback |
| `SPECIFY_UPGRADE_TIMEOUT_SECS` | Positive finite timeout for the `specify self upgrade` installer subprocess; default none. `UV_TOOL_DIR`, `PIPX_HOME`, `XDG_DATA_HOME`, `APPDATA`, `LOCALAPPDATA` affect uv/pipx detection |
| `PATH`, `HOME`/`USERPROFILE`, `TMPDIR`/`TEMP`/`TMP`, `LC_ALL`/`LC_CTYPE`/`LANG`, `USER`/`USERNAME`, `HTTP(S)_PROXY`/`NO_PROXY`, `SSL_CERT_FILE`/`SSL_CERT_DIR`, `NO_COLOR`/`FORCE_COLOR` | System variables for tool discovery, home config (`~/.specify/auth.json`, catalogs), temp dirs, locale, Git author fallback, proxies, certificate trust, color |

Most child processes inherit the environment; the self-upgrade installer is the exception — Specify removes GitHub credential-shaped variables from it.

### Authentication (`~/.specify/auth.json`)

| Provider | Schemes | Notes |
| --- | --- | --- |
| `github` | `bearer`, `github-cli` | `github-cli` runs fixed `gh auth token --hostname <first host>` without a shell, caches in memory only; first hostname must be exact, not a wildcard; acquisition failure ends the request immediately — no fallback |
| `azure-devops` | `basic-pat`, `bearer`, `azure-cli`, `azure-ad` | `azure-ad` requires `tenant_id`, `client_id`, `client_secret_env`; `azure-cli` needs prior `az login` |
| `bitbucket` | `bearer`, `basic` | Point catalog URLs at `api.bitbucket.org`, not `bitbucket.org/.../raw/...`; `basic` username = Atlassian account email; app passwords removed 2026-07-28 |

`hosts` allows exact hostnames or a leading `*.` subdomain wildcard only (`*.visualstudio.com` matches `foo.visualstudio.com`, not `visualstudio.com`). For GHES list the **bare** host plus any `raw.`/`codeload.` subdomains (wildcards never match the bare host); release downloads resolve via `/api/v3`. For GHE.com list both `tenant.ghe.com` and `api.tenant.ghe.com`. Request flow: match hostname → attach header → on 401/403 try the next entry → after all entries, one unauthenticated fallback → strip `Authorization` on redirects leaving declared hosts. URLs must be HTTPS (HTTP only for unambiguous loopback); **catalogs require HTTPS even on loopback**. For a private CA, `SSL_CERT_FILE` *selects* a PEM bundle rather than appending to Python's defaults — keep public roots in it and verification enabled.

### MCP tools (`specify mcp`, experimental)

| Tool | Purpose |
| --- | --- |
| `specify_version` | CLI version, runtime, system, features; no arguments |
| `specify_artifact_list` | Paginated inventory; optional absolute `project_directory`, `limit` 1–1000 (default 100), `cursor`; result: `rows`, `next_cursor`, `truncated` |
| `specify_artifact_info` | One artifact + full composition stack; `identifier` (bare or `kind:name`), optional `kind` |
| `specify_workflow_list` | Installed workflows + warnings in registry order; `limit` 1–1000; `items` + `truncated`, no cursor; malformed entries appear as `kind: "warning"` (`invalid_registry_entry`) |
| `specify_list_commands` / `specify_describe_command` / `specify_run_command` | Generic tools supporting only `version`; run invokes `specify version --json` in an isolated child process, returning its direct JSON (`cli_version`, `runtime`, `system`, `features`) |

All tools are read-only, local-only, and reject unexpected arguments. Responses over 1 MiB return retryable `response_too_large`; input-validation failures are text-only errors with no structured `error.code`. Error codes include `invalid_project_directory`, `not_a_spec_kit_project`, `unknown_artifact`, `ambiguous_artifact`, `workflow_registry_read_failed`, `unsafe_workflow_storage`, `internal_error`.

### Local development and docs build

| Task | Command (macOS/Linux; Windows uses `.venv\Scripts\` paths) |
| --- | --- |
| Setup (Python 3.11+, uv, Git; PowerShell 7+ for `ps`) | `uv sync --extra test` → `uv pip install --python .venv/bin/python -e .` |
| Tests | `.venv/bin/python -m pytest tests/<file> -q` (full suite: `tests`; macOS: prefix `LC_ALL=en_US.UTF-8`) |
| Lint at CI's version | `uvx ruff@0.15.0 check src tests` |
| Disposable test project | `.venv/bin/specify init /tmp/spec-kit-test --integration <key> --script sh` (unused directory per test; `--script ps`/`py` for those variants) |
| Script permissions | `ls -l .specify/scripts/bash/*.sh` in the generated project — owner execute bit should be set |
| Packaging | `uv build`, inspect `dist/` |
| Docs build | `dotnet tool install -g docfx`; run `python3 docs/generate_{extensions,integrations,presets,bundles,workflows,workflow_steps}.py --fetch-stars`; `cd docs && docfx docfx.json --serve` → `http://localhost:8080` |

`--fetch-stars` reads GitHub star counts once per repository (`GH_TOKEN`/`GITHUB_TOKEN` for authenticated limits); counts reflect the last build, failed lookups show "Stars unavailable", never an invented zero; omit for offline builds. Generated community pages are rebuilt from the catalogs — do not edit them. Docs changes on upstream `main` deploy via `.github/workflows/docs.yml` (upstream only) plus a weekly Monday 04:17 UTC refresh; star counts are never written back to catalogs.

## Worked Example

**Scenario**: your organization hosts a private catalog on GitHub Enterprise Server (`ghes.example.com`); you need authenticated fetches and release-asset downloads.

1. **Choose the scheme**: PAT in the environment → `auth: "bearer"` + `token_env`; interactive login → `auth: "github-cli"` (run `gh auth login --hostname ghes.example.com` first).
2. **List hosts correctly**: include the bare `ghes.example.com` (release-download URLs live there) plus `raw.`/`codeload.` subdomains if used — a `*.ghes.example.com` wildcard never matches the bare host. For `github-cli`, put the login hostname **first**; it is passed verbatim to `gh auth token --hostname`.
3. **Create and protect**: write the entry to `~/.specify/auth.json`, `chmod 600`, `export GH_ENTERPRISE_TOKEN=…`.
4. **On the wire**: hostname match → token resolved → header attached; listed hosts are recognized as GitHub Enterprise and release downloads resolve through `/api/v3`. On 401/403 the next matching entry is tried; after all entries, one unauthenticated fallback — but a `github-cli` acquisition failure ends the request immediately under the existing URL-error category (callers keep normal handling, e.g. warn and skip an unavailable catalog).
5. **Failure modes**: non-HTTPS catalog URLs are rejected before credential resolution (HTTPS required even on loopback); a browser-trusted corporate CA may be untrusted by Python — set `SSL_CERT_FILE` to a bundle with that CA *and* public roots; redirects off declared hosts strip `Authorization` by design — pin a `sha256` in catalog entries so the final hop stays integrity-checked.

## Key Takeaways

1. Project first, then feature: `SPECIFY_INIT_DIR` and `SPECIFY_FEATURE_DIRECTORY`/`feature.json` are independent axes; invalid project paths error, never fall back.
2. `SPECIFY_FEATURE` is a label override, not a locator.
3. `specify artifact` subcommands are JSON-only contracts; stacks carry full provenance and `active`/`hidden` are independent.
4. Authentication is opt-in per host: no `auth.json` means no credentials; prefer `token_env`, `chmod 600`, and remember redirect stripping.
5. Catalog-URL environment overrides replace the whole stack **and allow installation** — treat them as trust decisions (Ch 11).
6. Develop through a per-checkout `.venv` with explicit absolute paths; test in disposable projects outside the checkout.

## Connects To

- **Ch 02**: `SPECIFY_UPGRADE_TIMEOUT_SECS`, uv/pipx detection variables, `specify self check` / `self upgrade` belong to installation and upgrade.
- **Ch 03**: the quickstart starts with `specify init`; this chapter defines what init scaffolds.
- **Ch 09**: artifact composition stacks are how presets and project overrides reshape commands and templates.
- **Ch 11**: catalog-URL overrides and `auth.json` are the configuration half of the catalog trust model.
- **Ch 12**: `SPECKIT_INTEGRATION_DEFAULT`, `<KEY>_EXECUTABLE`/`_EXTRA_ARGS`, and allow-all-tools variables configure integration dispatch.
- **Ch 15 / Ch 16**: `SPECKIT_WORKFLOW_RUN_ID`, `SPECKIT_WORKFLOW_DIR`, and shell-step env inheritance govern workflow execution.
- **Model Context Protocol (MCP)** and **PKI/TLS trust stores** (`SSL_CERT_FILE`/`SSL_CERT_DIR`, proxies): the external standards behind `specify mcp` and all catalog HTTPS.

<!-- Sources: overview/core.md; overview/artifacts.md; overview/mcp.md; env-vars.md; reference/authentication.md; how-to/local-development.md; README.md -->
