# Chapter 17: Bundles

## Core Idea

A bundle composes existing Spec Kit extensions, presets, workflows, and workflow step types into one versioned, installable setup declared in `bundle.yml`; it adds no runtime behavior of its own — each component installs through its own machinery. The load-bearing contracts are the manifest schema, depth-first reference expansion into one flat plan, installed-record ownership in `.specify/bundle-records.json`, catalog precedence, and the community publishing pipeline.

## Frameworks Introduced

- **Bundle manifest contract (`bundle.yml`, schema `"1.0"` / `"1.1"`)**: a UTF-8 YAML mapping declaring bundle metadata, a Spec Kit version constraint, and the components or bundle references provided.
  - When to use: when existing extensions, presets, workflows, or steps should ship as one setup (extension = add capabilities, preset = customize them, workflow = automate a sequence, bundle = distribute them together).
  - How: declare metadata and exact pins, validate online, build a reproducible ZIP, install by catalog ID or local path; schema `"1.1"` adds `provides.bundles`. The bundle only declares — per-component machinery performs every install, so composition adds no runtime behavior.
- **Reference expansion (`provides.bundles`, schema `"1.1"`)**: references are walked depth-first in declaration order, then the declaring bundle's own components, flattened into one plan grouped extensions → presets → steps → workflows.
  - When to use: to reuse another bundle's exact published release instead of redeclaring its components.
  - How: pin `id` + exact `version` (optional `source` asserts the expected winning catalog); references resolve at command time through the effective bundle catalog stack, even for a local parent. Failure mode: cycles, >`10` nesting levels, >`50` distinct referenced IDs, or one bundle ID at two versions are hard errors.
- **Installed-record ownership model**: `.specify/bundle-records.json` separates `required_components` (the whole expanded plan) from `contributed_components` (what the bundle supplied — always a subset).
  - When to use: to predict what install, refresh, update, and remove will touch when components are independent or shared across bundles.
  - How: compatible independent installs satisfy requirements without being adopted; shared components persist while any bundle needs them; ownership transfers to a remaining requiring bundle on removal or refresh-drop.
- **Catalog precedence stack**: sources merge by ID across project → user → built-in scope, then sort by numeric priority (lower wins), then source ID; the first source containing a bundle ID wins.
  - When to use: to configure where bundles are discovered and installed from.
  - How: `specify bundle catalog add <url> --id <id> --priority <n> --policy <install-allowed|discovery-only>`; scope never outranks priority for distinct IDs, and a missing release, source mismatch, or discovery-only policy never falls through to a lower-priority catalog.
- **Community publishing pipeline**: Bundle Submission issue → maintainer applies `bundle-submission` during triage → automation validates metadata and the artifact, then opens a draft PR on `bundles/catalog.community.json` recording the archive's SHA-256 with `verified: false` → maintainer merges.
  - When to use: to distribute via the built-in community catalog; new entries, updates, and repairs share this one flow.
  - How: public GitHub repo with `bundle.yml`, `README.md`, and a license file; tagged release ZIP named `<id>-<version>.zip`; submit metadata and testing evidence; never hand-edit the catalog.

## Key Concepts

- **Bundle**: a versioned, installable composition of existing components declared in `bundle.yml`; no separate execution API or runtime behavior of its own.
- **Component pin**: exact `MAJOR.MINOR.PATCH` SemVer (optional prerelease/build, leading `v`/`V`); ranges and `latest` are rejected; only steps may omit a version (then the current step-catalog release is selected).
- **Bundle reference**: a `provides.bundles` entry (schema `"1.1"`) pinning another bundle's exact release; not a local path, not embedded by `build`, and keeps its own trust level.
- **Override**: a bundle's own declaration replacing a referenced one — wins at every level, takes its own position, and emits a warning with the replaced declarations' origin chains (shortest contribution routes).
- **Installed record**: the per-root-bundle entry in `.specify/bundle-records.json`; for reference-bearing bundles only the parent has a record, children recorded once under `bundle_references`.
- **Required vs contributed components**: `required_components` lists every component in the expanded plan, including independently supplied ones whose pins still join cross-bundle conflict checks; `contributed_components` lists only what the bundle owns, always a subset.
- **`installed_versions`**: optional known actual versions keyed by plural `kind:id`, recorded separately from the unchanged requested pins.
- **Packaged patch compatibility**: with no component `source` declared, a newer stable packaged patch within the pinned major/minor is accepted with a warning (packaged `bug` `1.0.1` satisfies a `1.0.0` pin); downgrades, major/minor or prerelease differences, explicit sources, and catalog-resolved releases keep exact pins.
- **Install policy vs trust**: `install-allowed` permits install/update from a source, `discovery-only` permits search and inspection only; `verified`/`community` trust is metadata and never changes installation policy.

## Mental Models

- Think of a bundle as a packing list, not a program: it declares what to install, and each component's own machinery does the installing.
- Think of reference expansion as depth-first flattening: references in declaration order first, then your own components, emitted as one flat plan grouped extensions → presets → steps → workflows.
- Think of ownership as attribution, not possession: requirements record what the plan needs, contributions record what the bundle brought, and independent installs are never adopted.
- Use `source` as an assertion of the expected winning catalog, never a selector: it cannot change precedence, bypass discovery-only, or point at bundle-local payloads.

## Anti-patterns

- **Treating `verified: true` or a catalog listing as a security endorsement**: maintainers check metadata completeness and format only; they do not review, audit, endorse, or support community code — vet bundles and component catalogs yourself.
- **Reinstalling to apply local manifest edits**: ordinary reinstall rejects changes to the recorded version or owned-component metadata (even removing an owned component); use `install <path> --refresh` or `update <id>`.
- **Passing an archive URL directly to `bundle install`**: download it, vet it, and pass the local path, or use an install-allowed catalog.
- **Expecting bundle-local `steps/<id>/` directories or relative step `source` values to resolve as payloads**: step payloads resolve exclusively through step catalogs, so bundling a step directory does not make it installable offline.
- **Assuming install, update, refresh, or removal is transactional**: record writes follow component operations; failures can leave partial disk state, rollback errors are swallowed, and refresh-modified components are not restored.
- **Building long-lived exact references on first-party catalogs**: they keep no release history, so an exact reference can stop resolving when the catalog advances.
- **Hand-editing `bundles/catalog.community.json`**: new entries, updates, and repairs all go through a Bundle Submission issue; the docs directory is generated from the catalog.

## Code Examples

The composed manifest (schema `"1.1"` with a bundle reference):

```yaml
schema_version: "1.1"
bundle:
  id: team-setup
  name: Team setup
  version: 1.0.0
  role: developer
  description: A composed team setup
  author: Example team
  license: MIT
requires:
  speckit_version: ">=0.9.0"
provides:
  bundles:
    - id: bugfix
      version: 1.0.2
      source: default
```

- **What it demonstrates**: schema `"1.1"` composition — an exact reference resolved through the effective bundle catalog; `source` asserts the expected winner, not a URL or precedence override.

The installed record in `.specify/bundle-records.json`:

```json
{
  "schema_version": "1.0",
  "updated_at": "2026-01-01T00:00:00Z",
  "bundles": [
    {
      "bundle_id": "team-setup",
      "version": "1.0.0",
      "installed_at": "2026-01-01T00:00:00Z",
      "required_components": [
        {"kind": "extensions", "id": "bug", "version": "1.0.0"}
      ],
      "contributed_components": [
        {"kind": "extensions", "id": "bug", "version": "1.0.0"}
      ],
      "installed_versions": {
        "extensions:bug": "1.0.1"
      }
    }
  ]
}
```

- **What it demonstrates**: the ownership split — requested pins stay in `required_components`/`contributed_components` (plural `kind` names) while an actual packaged-patch version is recorded separately under `installed_versions`, keyed by `kind:id`.

## Reference Tables

### Manifest top-level fields

| Field | Requirement |
| --- | --- |
| `schema_version` | Required; `"1.0"` or `"1.1"` (`"1.1"` required for nonempty `provides.bundles`) |
| `bundle` | Required metadata mapping; `id`, `name`, `version`, `role`, `description`, `author`, `license` all required and nonempty |
| `requires.speckit_version` | Required nonempty constraint, e.g. `">=0.9.0,<2.0.0"`; enforced at install/update, not checked against the running CLI by `validate` |
| `requires.tools`, `requires.mcp` | Optional lists, default empty; warnings only — they install and verify nothing |
| `integration` | Optional mapping with nonempty `id`; omitted or null makes the bundle integration-agnostic |
| `provides` | Optional component/reference mapping; absent or null treated as empty |
| `tags` | Optional list of strings |

IDs match `^[a-z0-9](?:[a-z0-9._-]*[a-z0-9])?$` (no path separators or traversal). A present non-mapping `requires`/`provides` is invalid; string lists cannot be bare strings or contain non-string members.

### Component reference fields (`provides.*`)

| Field | Extensions | Presets | Steps | Workflows |
| --- | --- | --- | --- | --- |
| `id` | Required | Required | Required | Required |
| `version` | Required | Required | Optional | Required |
| `source` | Optional catalog name | Optional catalog name | Optional catalog name | Optional catalog name |
| `priority` | Optional; default `10`, explicit ≥ `1` | Required integer ≥ `1` | Not used | Not used |
| `strategy` | Not used | Required: `replace`, `prepend`, `append`, `wrap` | Not used | Not used |

Each `(kind, id)` may appear only once per manifest, even with identical pins; the same ID in different kinds is distinct. Bundle references take `id` (unique in the manifest, different from the parent ID), an exact `version`, and an optional `source` (expected winning bundle catalog ID, not a URL).

### Reference expansion: ordering, conflicts, and limits

| Aspect | Rule |
| --- | --- |
| Ordering | References walked depth-first in declaration order, then the declaring bundle's own components; one flat plan, not nested installations |
| Grouping | Final plan preserves grouping: extensions, presets, steps, then workflows |
| Repeated `(kind, id)` | Installed at most once; declarations agree only when versions and sources match (omitted and explicit sources differ); extensions/presets must also agree on `priority`, presets on `strategy`; omitted extension priority equals its default `10` |
| Sibling conflicts | Fail unless the declaring bundle resolves them with its own component declaration |
| Own-declaration override | At every level the bundle's own declaration wins over its references, takes its own declaration position, and emits an override warning with the replaced declarations' origin chains |
| Bundle ID versions | One bundle ID can have only one version in an expansion; a second version is an error, not another installation |
| Cycles | Rejected with their reference chain |
| Nesting depth | At most `10` levels of reference nesting |
| Referenced count | At most `50` distinct referenced bundle IDs, excluding the root |
| Spec Kit version gate | Install and update enforce `requires.speckit_version` for every bundle in the graph |
| Integration gate | The root bundle is the only integration gate; referenced integration differences or indeterminate targets are warnings |
| Tools / MCP | Requirements unioned across the graph for warnings |
| Discovery-only references | `info` can expand them for inspection; install, update, and online validate reject them as non-installable |

### Built-in catalog sources

| Source ID | URL | Priority | Policy |
| --- | --- | --- | --- |
| `default` | `builtin://default` | `1` | `install-allowed` |
| `community` | `builtin://community` | `20` | `discovery-only` |

The default catalog is `bundles/catalog.json`; community submissions appear in `bundles/catalog.community.json`. Both are fetched online; offline discovery uses packaged wheel snapshots, which enable discovery only — the manifest `download_url` still requires network access. An added source defaults to priority `10` (ahead of `community` at `20`, behind `default` at `1`). First-party bundles are `bugfix` (`bug` extension + `bugfix` workflow — guided assess, assessment gate, fix, and test) and `assess` (`assess` extension + `assess` workflow — idea triage before Spec-Driven Development), with entries marked `verified: true`; installing a workflow does not run it. Catalog entries sit in a JSON `bundles` mapping keyed by bundle ID (entry `id` must match its key; `provides` holds component counts, not lists); download URLs must use HTTPS (or HTTP on localhost) and resolve to a manifest or ZIP with root-level `bundle.yml` whose ID and version match the entry — local paths and `file://` are not accepted; verify artifact bytes with a `sha256` digest. Configuration is written to `.specify/bundle-catalogs.yml` (project scope; CLI add/remove write project scope only), same shape at `~/.specify/bundle-catalogs.yml` (user scope).

### `specify bundle` command map

| Command | Key options | Project requirement |
| --- | --- | --- |
| `search [query]` | `--offline`, `--json` | None |
| `info <bundle_id>` | `--offline`, `--json`, `--versions` | None; local paths not supported |
| `install` / `add <id-or-path>` | `--integration`, `--offline`, `--refresh`, `--version` | Initializes on demand |
| `update <bundle_id>` / `update --all` | `--integration`, `--offline` | Required; install-allowed source |
| `remove <bundle_id>` | — | Required |
| `list` | `--json` | Required |
| `init [bundle_id]` | `--integration`, `--offline` | Initializes on demand |
| `validate` | `--path`, `--offline` | None; operates on a local source |
| `build` | `--path`, `--output` | None; operates on a local source |
| `catalog list/add/remove` | `add`: `--policy`, `--priority`, `--id` | Required |

`add` aliases `install` with the same arguments and options; only `search`, `info`, and `list` support `--json`. `install` accepts a catalog ID, local directory, manifest file, or built ZIP with `bundle.yml` at its root. `info` downloads and fully expands the current manifest — failing rather than substituting catalog component counts — while `--versions` lists the current release first, then historical releases newest first, without downloading a manifest. `--version` selects an exact current or historical catalog release: never blank, never with a local source or `--refresh`, never overriding component pins, and a missing version does not fall through to a lower-priority source. `update` re-resolves the current catalog release and pinned references (no retained historical `--version`); `--all` processes sequentially, stops on failure, and does not roll back earlier successes.

### Validation and build behavior

| Check | `validate` (online) | `validate --offline` | `build` |
| --- | --- | --- | --- |
| Manifest structure | Checked | Checked | Checked; requires regular, non-symlinked `bundle.yml` and `README.md` |
| Component resolution | Checked; explicit `source` asserted against the winning catalog, not local components | Against packaged/installed components only | Not resolved |
| Bundle references | Expanded; cycles, versions, sources, conflicts, install policies checked across the plan; fetch failures fail validation | Not expanded; warns once per declared reference | Neither resolved nor embedded |
| Fail vs warn | Missing releases, mismatched/ambiguous sources, discovery-only sources, malformed catalog metadata fail; unverifiable component references warn (an unreachable higher-priority catalog cannot be settled by a lower-priority match) | Success with warnings is not proof of an installable full graph | Structural checks only; not a substitute for online validation |
| `requires.speckit_version` | Not checked against the running CLI; install/update enforce that gate | Same | Same |

### Community submission contract

| Requirement | Rule |
| --- | --- |
| Repository | Public GitHub repo with `bundle.yml`, `README.md`, and a license file (`LICENSE`, `LICENSE.md`, or `LICENSE.txt`) as regular files, not symlinks |
| Submission version | Numeric `X.Y.Z`, no `v` prefix — narrower than the manifest parser's general SemVer support |
| Tags | Two to five lowercase tags |
| Download URL | `https://github.com/<owner>/<repo>/releases/download/<tag>/<id>-<version>.zip`, belonging to the submitted repository; the release and exact ZIP asset must exist |
| Tag | Must match the submitted version: `v1.0.0`, `1.0.0`, or a scoped tag with matching suffix such as `team-setup-v1.0.0`; floating `releases/latest/` URLs and source archives are not the contract |
| Checksum | Optional `sha256` in the proposed catalog entry or beneath an appended `### SHA-256` heading; exactly 64 hexadecimal characters; both locations, if supplied, must agree after trimming whitespace and normalizing case |
| Updates and repairs | New immutable tagged release, retested; versions must advance unless the issue explicitly explains a metadata-only correction at the same version |

### Installed-record fields (`.specify/bundle-records.json`)

| Record field | Meaning |
| --- | --- |
| `bundle_id`, `version` | Installed root bundle identity |
| `installed_at` | Original installation time, preserved across refresh/update |
| `required_components` | Every required component in the expanded plan, including independently supplied components |
| `contributed_components` | Components attributed to the bundle; always a subset of its requirements |
| `installed_versions` | Optional known actual versions keyed by plural `kind:id`, distinct from requested pins |
| `bundle_references` | Optional direct/transitive references, each with `id`, `version`, and resolved catalog `source` |

Record component entries use plural `kind` names with `id`, `version`, and any declared `source`, `priority`, `strategy`. Older records without `required_components` retain their known contributed pins until a successful reinstall/refresh records full requirements. Missing records are treated as no bundles; malformed records and incompatible schema major versions are errors. Shared requirements must agree on version and source, extension/preset priority, and preset strategy; a bundle update cannot replace a pin another bundle requires, and an unpinned refresh cannot replace a version another bundle requires at a pin.

## Worked Example

**From manifest to removal: the `team-setup` lifecycle.**

1. **Declare.** Create `team-setup/` with `bundle.yml`, `README.md`, and `LICENSE` at the root. The minimal schema `"1.0"` manifest pins the packaged `bug` extension at `1.0.2` and the `bugfix` workflow at `1.0.0`, with `requires.speckit_version: ">=0.9.0"` — pins chosen from releases you have tested.
2. **Validate and build.** `specify bundle validate --path ./team-setup` checks structure and resolution (online it also expands references and checks cycles, versions, sources, conflicts, and policies, but not the running CLI against `requires.speckit_version`). `specify bundle build --path ./team-setup --output ./dist` produces `dist/team-setup-1.0.0.zip` (manifest, README, local assets) — reproducible for identical inputs: POSIX-sorted paths, fixed timestamps, normalized permissions; symlinks, `.git`, `__pycache__`, `.DS_Store`, prior versioned artifacts, and nested output directories excluded. Build resolves no components and downloads no references.
3. **Install in a clean project.** `specify init --here --integration copilot`, register vetted component catalogs, then `specify bundle install /path/to/dist/team-setup-1.0.0.zip`. With no project, install resolves the manifest and hard gates first, then initializes, choosing integration by explicit `--integration`, then the bundle's declared `integration`, then the CLI default; in an existing project the recorded active integration is authoritative and `--integration` cannot switch it. On success the record is written with `required_components` and `contributed_components` both listing `extensions:bug` and `workflows:bugfix`. Had the manifest pinned `bug` `1.0.0` while the packaged extension was `1.0.1`, that newer stable patch would be accepted with a warning (no `source` declared); the requested pin stays in the record and the actual version appears as `"extensions:bug": "1.0.1"` under `installed_versions`.
4. **Compose with a reference.** Revise to schema `"1.1"` and add `provides.bundles` with `- {id: bugfix, version: 1.0.2, source: default}`. The reference resolves through the effective bundle catalog even for a local parent; expansion walks `bugfix`'s components depth-first before `team-setup`'s own, emitting one flat plan grouped extensions → presets → steps → workflows. Only `team-setup` gets an installed record; `bugfix` is recorded once under `bundle_references` with its resolved `source`. If `team-setup` also declares `bug` itself, its own declaration wins at its own position with an override warning; incompatible siblings fail unless the parent resolves them; one bundle ID at two versions is an error.
5. **Refresh after edits.** Ordinary reinstall rejects changed owned metadata, so apply a revised local manifest with `specify bundle install ./team-setup/bundle.yml --refresh`. Refresh reapplies owned components through primitive update paths (preserving overrides such as preset priority), repairs version drift owned exclusively by this bundle, removes omitted owned components unless another bundle still needs them, leaves independent components untouched, and reports refreshed/removed counts. It is not fully rolled back on failure — test in a disposable project.
6. **Remove.** `specify bundle remove team-setup` uninstalls only contributed components no other bundle still needs; retained components transfer ownership to a remaining requiring bundle, and independent components are never adopted. Removal is not transactional: a component failure can leave a partially uninstalled project with the record unchanged.

## Key Takeaways

1. Use an extension to add capabilities, a preset to customize them, a workflow to automate a sequence — and a bundle only when those pieces should be distributed and installed together.
2. Declare exact SemVer pins (only steps may omit a version) and use schema `"1.1"` whenever `provides.bundles` is nonempty.
3. Expect depth-first expansion — references in declaration order, then your own components — flattened into one plan grouped extensions → presets → steps → workflows; own declarations override references with warnings, while sibling conflicts and duplicate bundle-ID versions fail.
4. Respect the hard gates: no cycles, at most `10` nesting levels, at most `50` distinct referenced bundle IDs, and `requires.speckit_version` enforced graph-wide at install/update.
5. Read ownership from the record: requirements are not contributions; independent components are never adopted, shared components persist while needed, and ownership transfers on removal or refresh-drop.
6. Treat catalogs as policy-gated discovery channels: lower priority numbers win, the first source containing an ID wins with no fallback, `verified` is metadata rather than trust, and the built-in community source is discovery-only.
7. Publish through the Bundle Submission issue flow with a tagged release ZIP named `<id>-<version>.zip` (numeric `X.Y.Z` versions, two to five lowercase tags); automation records the actual archive's SHA-256 and keeps `verified: false` until a maintainer merges.

## Connects To

- **Ch 13 (Extensions), Ch 14 (Presets), Ch 15 (Workflows), Ch 16 (Workflow steps)**: bundles compose these component types; each installs through its own machinery, and preset `priority`/`strategy` effects are defined by the preset composition contract.
- **Ch 11 (Catalogs, trust, community)**: bundle catalog precedence, install policies, release history, and the community trust model.
- **Ch 12 (Integrations)**: the root bundle is the integration gate at install time; integration-agnostic bundles inherit the active integration.
- **Ch 10 (Core CLI and configuration)**: the `specify bundle` command group and `.specify/` project state (`bundle-records.json`, `bundle-catalogs.yml`, `integration.json`).
- **Ch 05 (Bug fixing) and Ch 06 (Idea assessment)**: the first-party `bugfix` and `assess` bundles install the setups those guides use.
- **SemVer, PEP 440, and SHA-256**: exact `MAJOR.MINOR.PATCH` pins throughout; catalog history keys must be strict SemVer that is PEP 440-comparable (equivalent spellings like `1.0.0-rc.1` and `1.0.0-rc1` cannot coexist); SHA-256 digests verify catalog and submission artifacts.

<!-- Sources: bundles/overview.md, bundles/cli.md, bundles/developing.md, bundles/api.md, bundles/catalogs.md, bundles/publishing.md -->
