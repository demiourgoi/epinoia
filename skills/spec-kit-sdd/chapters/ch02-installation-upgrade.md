# Chapter 2: Installation & Upgrade

## Core Idea

The `specify` CLI installs through two official channels maintained by the Spec Kit maintainers — the `github/spec-kit` GitHub repository (source installs pinned to a release tag, the recommended route) or the `specify-cli` package on PyPI — using uv (recommended), pipx, or pip, with one-time `uvx` runs and offline wheel bundles for ephemeral and air-gapped environments. Upgrading is two separate tracks: the CLI tool (`specify self upgrade`) and the project files (`specify integration upgrade <key>` then `specify extension update`); upgrading one does not upgrade the other. Once initialized, the CLI scaffolds the core process **Specify → Plan → Tasks → Implement → Converge** into your project's agent folders as permanently installed skills — you run `specify init` once per project, not on every use.

## Frameworks Introduced

- **Install-route decision framework**:
  - When to use: choosing how to obtain the `specify` CLI. Both official routes are supported for normal installs and provide the same CLI.
  - How:
    1. **Persistent from source (recommended)** — pinned to a release tag, keep the leading `v` (e.g. `v0.12.11`, not `0.12.11`): `uv tool install specify-cli --from git+https://github.com/github/spec-kit.git@vX.Y.Z`
    2. **Persistent from PyPI** — `uv tool install specify-cli`, `pipx install specify-cli`, or `pip install specify-cli`; pin an exact version for reproducibility, e.g. `uv tool install specify-cli==0.12.11` (PyPI `0.12.11` corresponds to tag `v0.12.11`).
    3. **One-time (`uvx`)** — runs in an isolated, cached, disposable environment; does not install a persistent `specify` on PATH: `uvx --from git+https://github.com/github/spec-kit.git@vX.Y.Z specify init <PROJECT_NAME>` or, without Git, `uvx --from specify-cli specify init <PROJECT_NAME>`.
    4. **Air-gapped** — build a portable wheel bundle on a connected machine with the **same OS and Python version** as the target, transfer `dist/`, then `pip install --no-index --find-links=./dist specify-cli`.
  - Why it works: core assets are embedded in the Python package, so initialization works offline once the CLI is installed; pinned tags give reproducible installs.
- **Two-track upgrade framework**:
  - When to use: track 1 (CLI) for new features and bug fixes in the tool itself; track 2 (project files) for new slash commands, updated templates, or extension changes. Run both together for major version updates — the CLI and project files are designed to be compatible within the same major version.
  - How, track 1 (CLI): `specify self check` (read-only version lookup) → `specify self upgrade --dry-run` (preview) → `specify self upgrade` (in place, auto-detects `uv tool` vs `pipx`) → optionally `specify self upgrade --tag vX.Y.Z[suffix]` to pin a release. Manual fallbacks for older installs: `uv tool install specify-cli --force --from git+https://github.com/github/spec-kit.git@vX.Y.Z` or `pipx install --force git+https://github.com/github/spec-kit.git@vX.Y.Z`.
  - How, track 2 (project files), run inside the project directory: `specify integration status` → `specify integration upgrade <key>` (once per installed key, e.g. `claude`, `codex`) → `specify extension update` (all extensions, or `specify extension update <extension-id-or-name>` for one).
- **Manifest-aware project upgrade**:
  - When to use: the default project-file upgrade path for any existing Spec Kit project.
  - How: the integration upgrade command uses the install manifest to detect local edits. If a managed integration file was modified after install, the command stops and asks you to inspect the change or rerun with `--force`. Shared scripts and templates (`.specify/scripts/`, `.specify/templates/`) are refreshed only when unchanged from the previous managed copy.
  - Failure mode: projects that predate manifests or have missing integration metadata cannot use this path — fall back to `specify init --here --force --integration <your-agent>` as an escape hatch, not a default; it refreshes the selected integration and shared scaffolding without per-integration manifest checks, so commit or back up first to review the diff.
- **Runtime classification for self-upgrade**: the CLI classifies your runtime as `uv tool`, `pipx`, `uvx (ephemeral)`, source checkout, or unsupported. Only `uv tool` and `pipx` are upgraded automatically (for `uv tool`, it runs `uv tool install specify-cli --force --from <git ref>` under the hood so pinned tags work); other paths print path-specific guidance and exit 0 without touching anything. On Windows, `uv` cannot replace the tool environment `specify` is running from, so for `uv tool` installs `specify self upgrade` prints the command for you to run once it exits — stop other processes from that environment first (e.g. a `specify mcp` server).

## Key Concepts

- **Two official channels**: the GitHub repository (source installs) and the `specify-cli` PyPI package, both published and maintained by the Spec Kit maintainers. Locally built wheels from the repository are also valid for offline/air-gapped environments.
- **`specify version` is only a local sanity check**: it confirms the `specify` command is available and reports its version, but cannot prove whether the executable came from PyPI or GitHub. To confirm install source, inspect package-manager metadata: `pipx list --json` reports the exact install specification; uv/pip installs record a PEP 610 `direct_url.json` in the `*.dist-info` directory (a Git/URL install records the repository/archive URL; a plain PyPI index install does not create that file). `pip show specify-cli` only prints package metadata and will not see uv/pipx-managed environments from the host interpreter.
- **Script types**: automation scripts ship as Bash (`.sh`), PowerShell (`.ps1`), and Python (`.py`) variants. Windows default: `ps`; other OS default: `sh`; interactive mode prompts unless you pass `--script sh|ps|py`. PowerShell scripts require PowerShell 7+ (`pwsh`); if you cannot install PowerShell, select `--script py`. Scripts install into `.specify/scripts/bash|powershell|python/` matching the chosen type.
- **Install manifest**: records managed files so upgrades can detect local modifications; `.specify/integration.json` lists installed integrations under `installed_integrations`.
- **Runtime resolution of the constitution** (behavior change): `/constitution` is scoped to its own artifact — it updates `.specify/memory/constitution.md` and writes a Sync Impact Report, and no longer edits `plan-template.md`, `spec-template.md`, `tasks-template.md`, command files, or guidance docs. `plan`, `tasks`, and `analyze` read the constitution live on every run; governed templates carry a pointer (`[Gates determined based on constitution file]`), not a copy. Presets and extensions — not in-place file edits — are how Spec Kit governs shared assets. The bundled `constitution-sync` preset (`specify preset add constitution-sync`) re-adds the old propagation behavior as an opt-in.
- **Pinned tag grammar for `specify self upgrade --tag`**: must start with `vMAJOR.MINOR.PATCH`; optional suffixes limited to dev, alpha/beta/rc, and/or build metadata forms (e.g. `v1.0.0-rc1`, `v0.8.0.dev0`, `v0.8.0+build.42`, `v1.0.0-rc1+build.42`). Branch names, hash refs, `latest`, and bare versions without `v` are rejected.
- **`SPECIFY_UPGRADE_TIMEOUT_SECS`**: caps the installer subprocess runtime (default: no timeout). If the internal timeout fires, `specify self upgrade` exits 124 with a timeout message; a real installer exit code 124 is propagated as `Upgrade failed. Installer exit code: 124.` — scripts should treat exit 124 as ambiguous and inspect the message.
- **Directory environment variables**: tool detection recognizes current and legacy default install directories plus `UV_TOOL_DIR`, `PIPX_HOME`, `XDG_DATA_HOME`. Keep them set when upgrading a relocated installation. `PIPX_HOME` expands a leading `~`; `UV_TOOL_DIR` treats `~` literally as part of a path relative to the working directory; `XDG_DATA_HOME` must be absolute (relative values, including `~`-prefixed, are ignored).

## Mental Models

- Think of the CLI tool and your project files as **two separate upgrade tracks** — upgrading one never upgrades the other.
- Use the **same tool for upgrade as the original install**; switching installers can create a second copy while the old `specify` stays first on `PATH`.
- Use `uvx` when **evaluating**, a persistent install when **adopting** — `uvx` runs a temporary copy for a single command and never updates a persistent install.
- Think of `specify init --here --force` as an **escape hatch that merges and can overwrite managed files**, not a routine upgrade path.
- Think of `specify self check` (read-only version lookup) and `specify check` (offline environment scan) as **different diagnostics** — one asks "is there a newer release?", the other asks "is my tool environment sane?".

## Anti-patterns

- **Repeating `uv tool install specify-cli` (or `pipx install specify-cli` / `pip install specify-cli`) to upgrade**: if `specify-cli` is already installed, these commands keep the installed version even when a newer release exists. Use `specify self upgrade`, or the same tool with `--force`/`--upgrade`: `uv tool install --force specify-cli`, `pipx install --force specify-cli`, `pip install --upgrade specify-cli`.
- **Switching installers just to upgrade**: a different tool can install a second copy and leave the old `specify` first on `PATH`. Also note `uv tool upgrade` preserves an existing version pin — use an unpinned install command to move to the newest PyPI release.
- **Assuming `specify self upgrade` preserves a PyPI-route install**: it currently rebuilds `uv tool` and `pipx` installs from the GitHub source release URL; to stay on the PyPI route, use the package-manager commands. A plain `pip install specify-cli` is treated as an unmanaged install — upgrade it with `pip install --upgrade specify-cli`.
- **Using `specify init --here --force` as the default project-file upgrade**: it lacks per-integration manifest checks before overwriting; use `specify integration upgrade <key>` first and commit before any fallback refresh.
- **Running the air-gapped `pip download` step on a different OS/Python than the target**: `pip download` resolves platform-specific wheels (e.g. PyYAML native extensions); repeat the build step on each target OS and Python version.
- **Embedding secrets in package-index URLs**: credentials can leak through shell history, process listings, or logs — prefer credential environment variables, keyring, or netrc, and avoid committing secrets.
- **Expecting an old CLI to scaffold current projects**: with 0.1.6, for example, `specify init --integration ...` fails with `No such option: --integration`, and `specify init --ai ...` fails with `No matching release asset found`.
- **Transferring a bundle directory or ZIP to an air-gapped machine and expecting `specify bundle install --offline` to work**: the transferred bundle supplies the manifest, not the component payloads it names; components with an explicit catalog `source` still require network verification, and workflow step payloads resolve only through step catalogs.

## Code Examples

```bash
# Recommended persistent install from source, pinned to a release tag (keep the leading v)
uv tool install specify-cli --from git+https://github.com/github/spec-kit.git@vX.Y.Z

# Initialize a project and verify
specify init my-project --integration copilot
cd my-project
specify version        # local version/runtime sanity check
specify self check     # read-only: is a newer release available?
```

- **What it demonstrates**: the recommended install → initialize → verify path. `specify version` confirms the CLI runs but cannot prove install origin; `specify self check` is read-only and never modifies the installation.

```bash
# Air-gapped bundle, built on a connected machine with the SAME OS and Python version as the target
git clone https://github.com/github/spec-kit.git
cd spec-kit
pip install build
python -m build --wheel --outdir dist/
pip download -d dist/ dist/specify_cli-*.whl
# Transfer the entire dist/ directory to the target machine, then on the target:
pip install --no-index --find-links=./dist specify-cli
specify init my-project --integration copilot   # no network required; bundled assets used by default
```

- **What it demonstrates**: the four-step air-gapped installation — build wheel plus all runtime dependency wheels on a connected machine, transfer `dist/`, install offline with `--no-index --find-links`, initialize from embedded assets. Python 3.11+ is required.

## Reference Tables

**Prerequisites** (from `installation.md`):

| Requirement | Notes |
| --- | --- |
| Linux, macOS, or Windows | Works offline, behind firewalls |
| A supported AI coding agent | Or `none` for agent-neutral scaffolding |
| uv (recommended) or pipx | uv installs: `curl -LsSf https://astral.sh/uv/install.sh \| sh` (macOS/Linux); `powershell -ExecutionPolicy ByPass -c "irm https://astral.sh/uv/install.ps1 \| iex"` (Windows); also `brew install uv`, `winget install --id=astral-sh.uv -e`, `scoop install uv` |
| Python 3.11+ | Required |
| PowerShell 7+ (`pwsh`) | Only when running `ps` scripts (Windows default); e.g. `winget install --id Microsoft.PowerShell --source winget`; otherwise use `--script py` |
| Git on `PATH` | Only for `git+https://` URL installs or the optional Git extension; the PyPI install does not require Git |

**Install routes compared**:

| Route | Command | Persistent? | Git required? |
| --- | --- | --- | --- |
| Source, pinned (recommended) | `uv tool install specify-cli --from git+https://github.com/github/spec-kit.git@vX.Y.Z` | Yes | Yes |
| PyPI via uv | `uv tool install specify-cli` | Yes | No |
| PyPI via pipx / pip | `pipx install specify-cli` / `pip install specify-cli` | Yes | No |
| One-time via uvx | `uvx --from git+https://github.com/github/spec-kit.git@vX.Y.Z specify init ...` or `uvx --from specify-cli specify init ...` | No (cached, disposable) | Only for the GitHub form |
| Air-gapped | `pip install --no-index --find-links=./dist specify-cli` (after transferring a built `dist/`) | Yes | No (on target) |
| Custom/private index | `UV_DEFAULT_INDEX=<url> uv tool install specify-cli`, `uv tool install --default-index <url> specify-cli`, `pipx install specify-cli --index-url <url>`, `pip install specify-cli --index-url <url>` | Yes | No |

**Upgrade quick reference** (from `upgrade.md`):

| What to upgrade | Command | When to use |
| --- | --- | --- |
| CLI tool (recommended) | `specify self upgrade` | Latest stable release, in place; auto-detects `uv tool` vs `pipx` |
| CLI tool — pin a version | `specify self upgrade --tag vX.Y.Z[suffix]` | Specific release tag; suffixes limited to dev, alpha/beta/rc, and/or build metadata |
| CLI tool — manual fallback | `uv tool install specify-cli --force --from git+https://github.com/github/spec-kit.git@vX.Y.Z` | Older installs without `self upgrade`, or explicit control |
| CLI tool — manual fallback (pipx) | `pipx install --force git+https://github.com/github/spec-kit.git@vX.Y.Z` | Same, for pipx installs |
| Project files | `specify integration upgrade <key>`, then `specify extension update` | Refresh installed integration files and extensions |
| Both | CLI upgrade, then project update | Recommended for major version updates |

**Project-file upgrade: what gets updated vs. what stays safe** (manifest-aware path):

| Updated | Never touched |
| --- | --- |
| Integration command/skill files (`.claude/skills/`, `.github/skills/`, `.agents/skills/`, etc.) | Your specifications (`specs/001-my-feature/spec.md`, etc.) — the `specs/` directory is completely excluded from template packages |
| Managed shared scripts and templates (`.specify/scripts/`, `.specify/templates/`) when unchanged from the previous managed copy | Your implementation plans (`plan.md`, `tasks.md`, etc.) |
| Installed extensions (via `specify extension update`) | Your constitution (`.specify/memory/constitution.md`) under `specify integration upgrade`; your source code; your git history |

**`specify init` flags for non-interactive and existing-directory runs**:

| Flag | Effect |
| --- | --- |
| `--integration <key>` | Selects the coding-agent integration explicitly (e.g. `copilot`, `claude`, `gemini`, `codebuddy`, `pi`, `omp`); interactive terminals prompt, non-interactive sessions default to Copilot |
| `--script sh\|ps\|py` | Forces the script type; otherwise Windows defaults to `ps`, other OS to `sh`, interactive mode prompts |
| `--non-interactive` | Never waits on a picker; unspecified choices use documented defaults (Copilot) — for CI and agent harnesses without a keyboard or PTY |
| `--ignore-agent-tools` | Skips the agent executable check when the agent will run elsewhere |
| `--force` | Acknowledges the non-empty-directory merge warning ("Template files will be merged with existing content and may overwrite existing files"); only Spec Kit infrastructure files are overwritten — `specs/`, source code, and `.git/` stay untouched; an existing constitution is preserved |
| `--here` | Initializes in the current directory instead of creating a new one |

**Air-gapped component-install limits** (from `install/air-gapped.md`): built-in integrations and bundled components work without network. Catalog-based installation of external adapters, extensions, presets, workflows, workflow steps, and bundles needs both catalog metadata and referenced release artifacts — unless the component type supports a direct or local source. Exception: `specify integration install` has **no** direct or local source option; it must resolve through an install-allowed integration catalog and download the archive, so keep an approved internal catalog and adapter archive reachable, or install the adapter before disconnecting.

## Worked Example

**Scenario: upgrading a project with customized templates** (reconstructed from `upgrade.md`, Scenario 2). You installed Spec Kit months ago, customized files in `.specify/templates/`, and want new slash commands.

1. **Commit or back up customizations first**: `git status`, then `cp -r .specify/templates /tmp/templates-backup` (and likewise for `.specify/scripts/` if customized).
2. **Upgrade the CLI**: `specify self upgrade` — it auto-detects your `uv tool` or `pipx` install and upgrades in place to the latest stable. Preview first with `specify self upgrade --dry-run` if unsure; check afterward with `specify self check` (`Up to date: X.Y.Z` or `Update available: X.Y.Z → vY.Z.W`).
3. **Inspect project state**: `specify integration status` reports the default integration, all installed integrations, and any modified or missing managed files.
4. **Use the manifest-aware project update**: `specify integration upgrade <key>` (once per installed key) then `specify extension update`. If the upgrade reports modified managed files, inspect the diff before considering `--force` — local customizations are preserved unless you explicitly force a refresh.
5. **Merge your customizations back manually** from the backup if a forced refresh overwrote them.
6. **Verify**: restart your IDE completely (not just reload window) if slash commands don't appear; IDE-based agents like Kilo Code or Cline may show duplicate old and new commands — delete the old command files from the agent's folder (e.g. legacy `.kilocode/workflows/` entries) and restart.

Decision points walked: same-tool upgrade (not a fresh install command), manifest-aware path before the `init --here --force` fallback, backup before any broad refresh, and `--force` only after inspecting the diff. Your `specs/` directory, plans, constitution, source code, and git history are never touched by the manifest-aware path.

## Key Takeaways

1. Two official channels — GitHub source (pinned tag, recommended) and PyPI `specify-cli` — provide the same `specify` CLI; keep the leading `v` in Git tags (`v0.12.11`), while PyPI pins drop it (`specify-cli==0.12.11`).
2. Repeating the original install command does **not** upgrade; use `specify self upgrade` or the same tool with `--force`/`--upgrade`, and never switch installers mid-stream.
3. Upgrade the CLI and the project files as separate tracks: `specify self upgrade`, then `specify integration upgrade <key>` + `specify extension update`; do both for major versions.
4. The manifest-aware project upgrade preserves `specs/`, plans, constitution, source code, and git history, and blocks on locally modified managed files unless `--force`.
5. `specify version` cannot prove install origin — use `pipx list --json` or PEP 610 `direct_url.json`; `specify self check` (read-only) vs `specify check` (offline environment scan) are different diagnostics.
6. For CI/harnesses: `--non-interactive` (defaults to Copilot), `--ignore-agent-tools`, and `--force` for non-empty directories; PowerShell scripts need PowerShell 7+ or use `--script py`.
7. Air-gapped installs work because core assets are embedded in the package — build the wheel bundle on a machine matching the target OS/Python; catalog-based component installs and external integration adapters have extra offline limits.
8. `/constitution` no longer propagates into templates (runtime resolution instead); opt back in with the bundled `constitution-sync` preset if your team treats materialized templates as reviewed artifacts.

## Connects To

- **Ch 01**: overview of what Spec Kit is and the processes this CLI scaffolds.
- **Ch 03**: the SDD quickstart picks up immediately after `specify init`.
- **Ch 10**: core CLI/configuration reference — `specify check`, `specify version`, `specify self *`, environment variables.
- **Ch 12**: integrations — `--integration` keys, per-agent install requirements, and command invocation syntax.
- **Ch 11**: catalogs, trust, and authentication — required reading for air-gapped component installs and private indexes.
- **Ch 14**: presets — including the `constitution-sync` opt-in mentioned in the upgrade behavior change.
- **External standards**: PEP 610 (`direct_url.json`), semantic versioning, uv/pipx/pip tooling, PowerShell 7.

<!-- Sources: installation.md, upgrade.md, install/air-gapped.md, install/one-time.md, install/pipx.md, install/pypi.md, install/uv.md -->
