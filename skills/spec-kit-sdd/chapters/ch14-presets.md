# Chapter 14: Presets

## Core Idea

Presets are stackable, priority-ordered customizations of Spec Kit templates, commands, and scripts — extensions add capabilities, presets change how existing capabilities work. Each logical file name resolves independently through four layers (project-local overrides → enabled presets → enabled extensions → core defaults), and presets compose via explicit strategies (`replace`, `prepend`, `append`, `wrap`, `replace-section`) instead of forking core files.

## Frameworks Introduced

- **Preset manifest (`preset.yml`, `schema_version: "1.0"`)**: UTF-8 YAML mapping with `preset` metadata (`id` matching `[a-z0-9-]+`, `name`, quoted `version` accepted by `packaging.version.Version`, `description`), `requires` (`speckit_version` as a non-empty PEP 440 specifier; optional `extensions`), and `provides.templates` — a non-empty list of contribution mappings covering all three types (`template`, `command`, `script`).
  - When to use: enforcing organizational standards, adapting a process to your methodology, or changing terminology across projects.
  - How: declare each contribution with `type`, logical `name`, relative `file` (no parent traversal), optional `description`, `strategy` (default `replace`), and `selector` (for `replace-section` only). Duplicate `(name, type)` pairs are rejected; different types can share a name.
  - Failure mode: unquoted YAML values such as `version: 1.0` parse as numbers, not version strings — quote versions and constraints. The manifest's `file` is authoritative: a missing declared path does not fall back to a conventional file.

- **Layered file resolution stack**: each `(name, type)` resolves independently through (1) project-local overrides in `.specify/templates/overrides/`, (2) enabled presets ordered by priority then preset ID, (3) enabled extension contributions ordered by priority then extension ID, (4) core defaults. Lower priority numbers win; ties break alphabetically by ID; an extension cannot outrank the preset layer by choosing a smaller number. Safe unregistered extension directories participate at implicit priority `10`.
  - When to use: reasoning about which file wins, or debugging unexpected content (`specify preset resolve <name>`, `specify artifact info <name> --json`).
  - Templates and scripts resolve when needed; commands are materialized as command files or skills for the active integration during installation and reconciliation — agents do not resolve the stack per invocation, so enable/disable/priority changes do not rescaffold delivered outputs. The generic integration does not register preset overrides.

- **Composition strategies**: `replace` (use this layer entirely), `prepend` (before lower-priority content), `append` (after it), `wrap` (insert lower content at a `{CORE_TEMPLATE}` placeholder for templates/commands or `$CORE_SCRIPT` for scripts), and `replace-section` (swap one Markdown section body via a `selector` anchor).
  - When to use: `replace` for self-contained overrides; `append`/`prepend`/`wrap` to augment a lower layer; `replace-section` to change one section without copying the whole document.
  - How: a highest-precedence `replace` wins entirely; otherwise resolution finds the nearest lower `replace` base and applies only the layers above it, bottom-up. Prepend/append separate contents with a blank line; the wrap placeholder receives the effective lower content, which may already contain other presets' customizations. Without a `replace` base, composition cannot produce output — command registration warns and skips an uncomposable command; a wrapper missing its placeholder raises a preset validation error.
  - Failure mode: scripts support only `replace` and `wrap`; `selector` is rejected on other strategies; invalid section declarations below the winning `replace` base do not block resolution, but declarations in the contributing stack are strictly validated.
  - **`replace-section` contract**: the contribution file contains the entire replacement body, not the heading; an empty file deletes the body. The body runs from after the heading line to the next heading at the same or higher level; all other text and line endings are unchanged. Selectors are bounded GitHub-style anchors (lowercased, punctuation removed except hyphens/underscores, spaces → single hyphens, inline formatting stripped, fenced code and initial YAML metadata ignored; Setext/HTML headings unsupported). Exactly one heading must match: zero matches fail with `SECTION_NOT_FOUND`, multiple with `SECTION_AMBIGUOUS`.

- **Catalog configuration and trust**: the first usable level supplies the whole stack — `SPECKIT_PRESET_CATALOG_URL` (one catalog named `custom`, installation allowed) → project `.specify/preset-catalogs.yml` → user `~/.specify/preset-catalogs.yml` → built-in `default` (install allowed) + `community` (discovery-only). A config file with no valid entries falls through to the next level; malformed YAML or invalid URLs/priorities raise validation errors. Catalog priorities order sources independently of installed preset priorities.
  - Failure mode: a project's `.specify/preset-catalogs.yml` can select an install-allowed catalog you did not choose — run `specify preset catalog list` in unfamiliar projects. `install_allowed: true` is not evidence of code review; maintainers do not review, audit, endorse, or support community preset code.

- **Community publishing contract**: submit via the Preset Submission issue template (`preset_submission.yml`) — never a hand-edited catalog PR. Flow: issue (`triage-must-have`) → maintainer applies `preset-submission` → validation workflow (metadata, repository/license, README/install references, release pinning, archive availability, optional checksum, checklists; the verifier parses the manifest without executing archive content) → draft catalog PR recording the actual archive digest → maintainer merge. Defects report as `validation-failed`; permission/network/tooling blockers as blocked. See the submission-contract table below.

## Key Concepts

- **Contribution**: one `(name, type)` entry in `provides.templates`; `name` is the logical artifact being customized (e.g. `spec-template`, `speckit.specify`), not the source filename.
- **Strategy / selector**: how a contribution combines with lower layers (default `replace`, normalized to lowercase); `selector` is a non-empty lowercase section anchor (no leading `#`) required only for `replace-section`.
- **`{CORE_TEMPLATE}` / `$CORE_SCRIPT`**: wrap placeholders standing for the resolved lower-priority content — not necessarily unmodified core content. Priority is a positive integer (default `10`, lower wins) ordering entries within the preset layer only.
- **Advisory extension dependencies**: `requires.extensions` takes bare IDs (required, no constraint) or mappings (`id`, optional PEP 440 `version`, `required` default `true`). Never auto-installed; the CLI warns post-install about required extensions that are missing, corrupt, disabled, or version-incompatible. Optional dependencies are never warned about. Declare them in `preset.yml`, not just catalog metadata — `--dev` and `--from` do not consult catalogs.
- **Historical releases**: a catalog `releases` mapping keyed by version; each record needs its own HTTPS archive URL (loopback HTTP for development) and 64-digit SHA-256 digest (case-insensitive `sha256:` prefix allowed). Version keys must be distinct including PEP 440-equivalent spellings and cannot repeat the current version; never put `id`, `version`, nested `releases`, or `_catalog_name`/`_install_allowed` inside a record.
- **`.presetignore`**: UTF-8 (with or without BOM) gitignore-style file beside `preset.yml` filtering copied directories and extracted archives; only the root file is evaluated, and manifest/declared asset files are not exempt.
- **Constitution lifecycle**: init seeds `.specify/memory/constitution.md` once from the resolved `constitution-template`, preserving an existing constitution. By default stack changes do not rewrite it; the bundled `constitution-sync` preset opts into guarded propagation, using generated-content provenance (`.specify/memory/.constitution-template.json`) to protect hand-edited constitutions.

## Mental Models

- Think of each logical file name as resolved independently through four layers — a project-local override hides all preset layers for that name (and `resolve` lists the hidden presets and strategies on stderr).
- Use `replace` when your preset should win entirely; `append`/`prepend`/`wrap` only above a lower `replace` base; `replace-section` when only one section's body changes.
- Think of composition as "find the nearest lower `replace` base, then apply the layers above it bottom-up."
- Use `--dev` for local iteration, but remember it copies the source — it does not watch or link; reinstall after every edit.
- Think of `disable` as "opt out of future resolution," not "withdraw delivered overrides" — use `remove` when delivered commands/skills must stop taking effect.

## Anti-patterns

- **Treating `specify preset update` as safe or in-place**: it is a destructive remove-then-add with no source preflight, staging, rollback, or recovery transaction. With `--from`/`--dev` the replacement manifest's ID is not checked before removal, so a different preset can be installed; a failed replacement leaves the preset removed (the command prints a copy-pastable retry).
- **Expecting `enable`/`disable`/`set-priority` to rewrite delivered command or skill files**: they update resolution state only; removal reconciles outputs against the surviving stack.
- **Using `wrap`/`prepend`/`append` without a lower `replace` base**, or shipping a wrapper missing its `{CORE_TEMPLATE}`/`$CORE_SCRIPT` placeholder.
- **Putting `selector` on strategies other than `replace-section`**, or expecting scripts to support `prepend`/`append`/`replace-section`.
- **Leaving versions unquoted in YAML** (`version: 1.0` is a number) or assuming runtime validation implies community-submission readiness (submission is stricter: ID `[a-z][a-z0-9-]*`, numeric `X.Y.Z`, repository/documentation/license/release info).
- **Declaring extension dependencies only in catalog metadata**: `--dev` and `--from` never consult catalogs; a self-contained namespaced replacement command is still delivered without its similarly named extension.
- **Treating `install_allowed: true` or project catalog configuration as evidence of review**, or assuming warned-about dependencies are auto-installed.
- **Filtering out `preset.yml` or declared contribution files with `.presetignore`**, or relying on `!` negation inside an excluded directory (excluded directories are not traversed; exclude contents individually, e.g. `docs/*` + `!docs/api.md`).

## Code Examples

```yaml
# preset.yml — append a traceability section to the effective spec template
schema_version: "1.0"

preset:
  id: "team-traceability"
  name: "Team Traceability"
  version: "1.0.0"             # quoted: YAML 1.0 would be a number
  description: "Adds team traceability requirements to specifications"
  author: "Example Team"
  repository: "https://github.com/example/team-traceability"
  license: "MIT"

requires:
  speckit_version: ">=0.9.0"
  extensions:                  # advisory; never auto-installed
    - "companion-extension"    # bare ID = required, no constraint
    - id: "other-extension"
      version: ">=1.2.0,<2"
      required: false

provides:
  templates:                   # contributions of all three types live here
    - type: "template"
      name: "spec-template"    # logical artifact name, not the filename
      file: "templates/spec-addendum.md"
      description: "Traceability section"
      strategy: "append"

tags: ["traceability", "governance"]
```

- **What it demonstrates**: the manifest contract — quoted version, PEP 440 specifier, both extension-dependency forms, and a typed contribution with an explicit composition strategy.

```yaml
# Replace only the ## Requirements section body of the composed spec template
provides:
  templates:
    - type: template
      name: spec-template
      file: templates/team-requirements.md   # body only, no heading
      strategy: replace-section
      selector: requirements                 # anchor of "## Requirements"
```

- **What it demonstrates**: `replace-section` — the file holds the entire replacement body (empty file deletes it); exactly one normalized heading must match or resolution fails with `SECTION_NOT_FOUND` / `SECTION_AMBIGUOUS`.

## Reference Tables

### Resolution layer precedence

| Precedence | Layer |
| --- | --- |
| Highest | Project-local overrides in `.specify/templates/overrides/` |
| Next | Enabled presets, ordered by priority, then preset ID |
| Next | Enabled extension contributions, ordered by priority, then extension ID |
| Lowest | Spec Kit core defaults |

### Composition strategy support by type

| Type | `replace` | `prepend` | `append` | `wrap` | `replace-section` |
| --- | --- | --- | --- | --- | --- |
| Template | Default | Supported | Supported | `{CORE_TEMPLATE}` | Supported |
| Command | Default | Supported | Supported | `{CORE_TEMPLATE}` | Supported |
| Script | Default | Not supported | Not supported | `$CORE_SCRIPT` | Not supported |

Composed command bodies use the highest-priority available frontmatter and inherit `scripts`, `agent_scripts`, and `argument-hint` from the base when absent; the internal `strategy` key is removed from composed output.

### Conventional locations

| Type | Project-local override | Conventional preset subdirectory |
| --- | --- | --- |
| Template | `.specify/templates/overrides/<name>.md` | `templates/` (with legacy root lookup) |
| Command | `.specify/templates/overrides/<name>.md` | `commands/` |
| Script | `.specify/templates/overrides/scripts/<name>.<ext>` | `scripts/` |

Command lookup can map `speckit.<stem>` to the core `<stem>.md` filename, allowing composition against core commands without a project-local copy. Legacy lookup uses conventional paths only when a manifest is absent or does not declare the requested name.

### `specify preset` CLI (run inside an initialized project or set `SPECIFY_INIT_DIR`)

| Command | Purpose | Key options / behavior |
| --- | --- | --- |
| `search [query]` | Search active catalogs | `--tag`, `--author`; discovery-only results visible but not installable by ID |
| `add <id>` | Install preset | `--dev <path>`, `--from <url>` (`.zip`/`.tar.gz`/`.tgz`), `--version <v>` (ID installs only), `--priority <N>` (positive int, default 10); no `--force`; one source form |
| `update <id>` | Destructive remove-then-add | `[--from <url>] [--dev <path>] [--priority <N>]`; no `--version`; no rollback |
| `remove <id>` | Delete preset + registry entry, clean recorded outputs, reconcile surviving stack | can restore outputs in previously active integration directories |
| `list` | Installed presets ordered by precedence (lowest priority number, then ID) | `--json` |
| `info <id>` | Installed preset first, else catalog entry | `--versions` (current first, then historical descending), `--json` (not combinable) |
| `resolve <name>` | Show winning layer path/source plus composition chain | extensionless template name or dot-separated command name; no script-type selector |
| `enable` / `disable <id>` / `set-priority <id> <N>` | Toggle resolution participation / change priority (positive integer) | delivered commands/skills remain in place; no rescaffolding |
| `catalog list / add <url> / remove <name>` | Manage `.specify/preset-catalogs.yml` | `add`: `--name` (required), `--priority` (default 10), `--install-allowed`/`--no-install-allowed` (default discovery-only), `--description` |

Install rules: download URLs must use HTTPS with a hostname (HTTP only for `localhost`, `127.0.0.1`, `::1`); archives must contain `preset.yml` at the root or inside one top-level directory; `--version` cannot combine with `--from`/`--dev`, uses only the winning catalog, and verifies the archive's `preset.yml` ID and version before modifying installed presets; historical releases require a SHA-256 digest verified on download. Without `--version`, ID installation uses a locally bundled preset when available, else the advertised current catalog release. Required extension dependencies produce warnings, not failures.

### Anchor normalization examples (`replace-section` selectors)

| Heading | Selector |
| --- | --- |
| `## Requirements` | `requirements` |
| `## Review & Approval!` | `review--approval` |
| `## API_v2 - Notes` | `api_v2---notes` |
| `## **Café** Guide` | `café-guide` |

Selectors match exactly — no leading `#`, fuzzy matching, or duplicate numbering; two headings with the same normalized anchor are ambiguous even at different levels. Backtick/tilde fenced code is ignored for matching and section boundaries; an unclosed fence protects the remainder of the document.

### Catalog stack and entry schema

Stack order: `SPECKIT_PRESET_CATALOG_URL` → `.specify/preset-catalogs.yml` → `~/.specify/preset-catalogs.yml` → built-in `default` (install allowed) + `community` (discovery-only). Catalog JSON has `schema_version` and a `presets` object keyed by preset ID; catalog `provides` holds contribution **counts** (unlike the manifest's list). Catalogs are checked in ascending priority; the highest-precedence entry for an ID supplies both release metadata and install permission — a lower-priority source cannot supply a missing historical version or override a discovery-only decision. Catalogs cache for one hour in `.specify/presets/.cache/`; private sources use the shared opt-in auth in `~/.specify/auth.json` (a token env var alone enables nothing).

| Entry field | Meaning |
| --- | --- |
| `url` | HTTPS catalog URL, including local development; plain HTTP rejected |
| `name` / `priority` | Source name used for provenance / lower numbers checked first |
| `install_allowed` | Whether ID-based installation is permitted; default `false` |
| `download_url` / `sha256` | Current release archive; digest optional for current releases, required for historical ones |
| `releases` | Historical records keyed by version, each with own URL + digest; optional per-release `requires`/`provides` do not inherit current values |
| `bundled` | `true` for first-party presets shipped inside Spec Kit; no download URL needed |

### Installed state

| Location | Role |
| --- | --- |
| `.specify/presets/<id>/preset.yml` | Installed manifest |
| `.specify/presets/<id>/` | Copied package files |
| `.specify/presets/.registry` | JSON registry (`schema_version: "1.0"`, `presets` mapping): version, manifest hash, enabled, priority, `installed_at`, source, registered outputs — CLI-managed state, not the stable JSON API |
| `.specify/presets/.cache/` | Catalog cache and download working files |
| `.specify/memory/.constitution-template.json` | Generated-constitution provenance when materialized |

`list --json` items carry `id`, `name`, `description`, `version`, `author`, `priority`, `enabled`, `source` (`{"kind":"local"}` or `{"kind":"catalog","catalog":"<name>"}`), and `provides` counts; `info --json` replaces counts with `commands`/`templates`/`scripts` arrays whose entries carry `name`, `description`, `source` (`{"layer":"preset","presetId":"<id>"}`), `sourcePath`, and `strategy`. Local directories, direct URLs, and bundled installs are recorded as `local` provenance.

### Community submission contract

- Public repository with working `preset.yml`, usage README, and open-source `LICENSE`; letter-leading lowercase-hyphenated ID; numeric `X.Y.Z` version; description under 200 characters; 2–5 lowercase tags.
- Pinned ZIP URLs only: `https://github.com/<owner>/<repo>/archive/refs/tags/<tag>.zip` or `.../releases/download/<tag>/<asset>.zip`. Tags may be `vX.Y.Z`, `X.Y.Z`, or a scope with matching version suffix; floating `releases/latest/` rejected; the GitHub release must exist. (The CLI also accepts `.tar.gz`/`.tgz`, but submission requires a tag-pinned ZIP.)
- Documentation URL must be a GitHub `blob`/`raw` or `raw.githubusercontent.com` URL ending in `README.md` (case-insensitive) containing a valid install command; a `--from` URL must exactly match the submitted Download URL; stale release URLs for the same preset fail validation.
- Optional checksum: append a `### SHA-256` heading to the issue with exactly 64 hexadecimal characters; a mismatch is a validation failure, not silently replaced.

## Worked Example

Adopt the `team-traceability` preset end to end:

1. **Scaffold**: copy the repository's preset scaffold — `cp -r presets/scaffold my-preset` — then edit ID, name, version, description, and `requires.speckit_version`, removing unused examples.
2. **Declare one contribution**: the `preset.yml` from Code Examples above appends a traceability section to `spec-template` via `strategy: "append"`. If a command references a template section, ensure the effective template actually contains it.
3. **Test locally** in an initialized project with your integration and command/skill mode:
   ```bash
   specify preset add --dev /path/to/my-preset --priority 5
   specify preset info team-traceability
   specify preset resolve spec-template
   specify artifact info template:spec-template --json
   ```
   Confirm the contribution appears in generated artifacts, not just in `.specify/presets/team-traceability/`; for command overrides, invoke the delivered command or skill with the agent.
4. **Stack presets**: install `team-base` at priority 10 and `compliance` at priority 5. If both provide `spec-template` with the default `replace`, `compliance` wins entirely while files provided only by `team-base` still resolve from it; `specify preset set-priority compliance 3` reorders precedence, and equal priorities resolve alphabetically by preset ID.
5. **Remove and restore**: `specify preset remove team-traceability` deletes the preset and registry entry, cleans recorded command/skill outputs, and reconciles affected names against the surviving stack.
6. **Iterate**: after editing the source, install a fresh copy — `specify preset remove team-traceability && specify preset add --dev /path/to/my-preset --priority 5` — because `--dev` copies rather than links. Prefer this over `update --dev`, whose remove-then-add semantics can leave the preset removed if the new source is invalid.

Why it works: the contribution targets a logical name (`spec-template`) with a strategy (`append`) that composes over the core `replace` base, so the preset augments rather than forks the template. Failure modes to test explicitly: overlapping presets at different and equal priorities, project-local overrides, removal/restoration, missing dependencies or composition bases, and — for `replace-section` — renamed targets and duplicate normalized headings, both of which must fail rather than silently publish an unchanged document.

## Key Takeaways

1. Choose the right building block: project-local override for a one-off change, preset for distributable customization, extension for new capabilities.
2. Resolution is per `(name, type)` through four layers; lower priority numbers win, ties break by ID, and extensions can never outrank the preset layer.
3. Composition requires a lower `replace` base; scripts support only `replace` and `wrap`; `replace-section` targets exactly one normalized heading or fails loudly.
4. `update` is destructive remove-then-add with no rollback, and `disable` does not withdraw delivered overrides — use `remove` when outputs must stop taking effect.
5. Catalog trust is a boundary: community is discovery-only, `install_allowed` is not evidence of review, and unfamiliar projects should be inspected with `catalog list`.
6. Quote versions, declare extension dependencies in `preset.yml` (advisory, never auto-installed), keep all declared files present, and use `.presetignore` without excluding the manifest or assets.
7. Publish through the Preset Submission issue flow with a pinned ZIP URL and a README containing a valid, exactly matching install command.

## Connects To

- **Ch 13 (extensions)**: presets resolve above extension contributions; extension templates/scripts are `replace`-only while presets add composable strategies; presets declare advisory dependencies on extensions.
- **Ch 09 (contracts/evolution/customization)**: presets are the mechanism for evolving templates, commands, and terminology without forking core files.
- **Ch 11 (catalogs/trust/community)**: the same discovery-only vs install-allowed trust boundary and submission-via-issue flow govern preset catalogs.
- **Ch 12 (integrations)**: command/skill materialization targets the recorded active integration; switching with `specify integration use <key>` rescaffolds enabled presets; the generic integration registers no preset overrides.
- **Ch 17 (bundles)**: bundle pins can select historical preset releases from the winning catalog source, using that release's own archive and digest.
- **Ch 03 (SDD foundations/quickstart)**: the constitution lifecycle — init seeds `constitution.md` once; `constitution-sync` opts into guarded propagation on stack changes.

<!-- Sources: presets/overview.md, presets/cli.md, presets/catalogs.md, presets/developing.md, presets/api.md, presets/publishing.md -->
