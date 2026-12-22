# Chapter 11: Catalogs, Trust & Community

## Core Idea
Discovery in Spec Kit runs through per-component-type catalogs governed by an explicit trust policy: a catalog listing is not an audit or endorsement, community sources stay discovery-only, and installation happens only through sources you have vetted and marked install-allowed.

## Frameworks Introduced

- **Per-component catalog stacks**: each component type — integrations, extensions, presets, workflows, workflow steps, bundles — has its own catalog schema, command group, configuration, and resolution stack; a catalog is not one shared registry.
  - When to use: any search, inspection, or install; an organization curating several types normally publishes one catalog file per type.
  - How: `specify <type> search <query>`, `specify <type> info <id> --versions`, `specify <type> catalog list|add|remove`.

- **Two precedence models**: integrations, extensions, presets, workflows, and workflow steps select **one configuration layer** — an environment-variable override replaces everything; otherwise a project catalog file replaces the user and built-in layers, a user file replaces the built-in layer, and built-ins apply only when no higher layer is configured. Within the selected layer, entries are ordered by numeric priority, so adding a first project catalog removes built-in sources from the active stack unless you also list them. **Bundles** instead merge built-in, user, and project sources by source ID: a higher-scope definition replaces a lower-scope source with the same ID, survivors sort by priority, and a project source does not automatically outrank a differently named built-in.
  - When to use: reasoning about which source wins for an identifier; confirm with `catalog list` rather than plain `info` output.
  - Failure mode: among catalogs that load successfully the higher-priority entry providing an identifier wins, but some readers skip ordinary fetch failures and continue — an unreachable higher-priority source can let a lower-priority source resolve the same identifier. Do not treat source priority as a fail-closed security control.

- **Install-allowed vs discovery-only**: every source is either install-allowed (trusted for installation by component ID) or discovery-only (searchable for evaluation, blocked from installation by ID through that catalog).
  - When to use: community catalogs are discovery surfaces and should remain discovery-only; to make reviewed components reusable across a team, copy their vetted entries into a catalog your organization controls rather than changing an unvetted public catalog to install-allowed.
  - How: check the active source and install policy with `catalog list`; set policy at `catalog add` time — defaults differ by component type (table below). A discovery-only release remains non-installable by ID even when it appears in the `--versions` list.
  - Failure mode: discovery-only does not block a separately requested direct-source installation such as a `--from` URL or `--dev` path; review that source independently.

- **Generated community directories**: community pages are generated at documentation build time from each type's `catalog.community.json`, using catalog metadata only.
  - When to use: browsing what the community published — and understanding what maintainers did and did not check.
  - How: read listings as metadata snapshots: author-declared category/effect labels and integration filters, star counts captured at the last build, catalog-listed releases rather than live repository releases; missing metadata is explicitly marked, and complete listings remain readable without JavaScript.
  - Why it works: maintainers verify only that submission metadata is complete and correctly formatted — they do not review, audit, endorse, or support the code, so the directory's trust signal is provenance, not approval.

- **Community contribution routes**: each type has its own submission path and validation scope — catalog PRs for integrations and workflows, submission issue forms for bundles and workflow step types (table below).
  - When to use: publishing your own integration, extension, preset, workflow, step type, or bundle.
  - How: follow the type's publishing guide or submission route, including the evidence it requires (for workflows: release metadata, documentation, required integrations and side effects, and end-to-end testing evidence with gate and resume behavior). Step-type automation applies `triage-must-have`, a maintainer applies `workflow-step-submission` to start automated metadata validation, and successful validation proposes a draft catalog PR; automation never installs, imports, executes, or reviews submitted Python.

- **Private and offline hosting**: host reviewed catalogs and artifacts on approved internal HTTPS endpoints; in a fully disconnected environment, transfer the CLI and reviewed component artifacts through your approved process.
  - When to use: firewalled or air-gapped organizations.
  - How: (1) review and approve entries and release artifacts before registering an install-allowed source, (2) follow the component's catalog schema or publishing guide, (3) publish the catalog JSON at an HTTPS URL, (4) add it with `catalog add`, (5) confirm source, precedence, and install policy with `catalog list`. Catalog metadata alone is not enough offline — every selected release artifact and any bundle-provided dependency must also be reachable or transferred.

## Key Concepts

- **Catalog**: an index letting Specify discover components of one type; each type has its own schema, commands, configuration, and resolution stack.
- **Install-allowed / discovery-only**: the two install policies for a catalog source — trusted for installation by ID, or searchable but blocked from installation by ID through that catalog.
- **Direct-source installation**: a separately requested `--from` URL or `--dev` path install, which discovery-only policy does not block; review the source independently.
- **External integration adapter**: a community integration package with its own package and catalog contracts, separate from built-in agents; it has no direct or local installation route — installing one requires both an install-allowed integration catalog and its referenced archive to remain reachable.
- **Author-declared labels**: extension `category` (`docs`, `code`, `process`, `integration`, `visibility`) and `effect` (`read-only`, `read-write`), and workflow integration filters — labels, not enforced permissions, execution restrictions, or verified compatibility; missing declarations do not imply support.
- **Generated directory**: a build-time listing produced from catalog metadata; repository stars reflect the last documentation build and are not a safety assessment; preset versions shown are catalog-listed releases, not live repository releases.
- **First-party project**: an explicit marking (for example, `spec-kit-copilot`) distinguishing GitHub-maintained friend projects from community ones that are not reviewed, endorsed, or supported.
- **Walkthrough**: a community-contributed, read-only example of a completed SDD flow — useful for seeing the workflow in action, but not an official golden output for generated specs, plans, or tasks.

## Mental Models

- Think of a catalog listing as a menu, not a certification — the publisher didn't taste your meal.
- Use `catalog list` before installing anything from an unfamiliar project: project catalog configuration under `.specify/` is untrusted input, and its presence does not mean its sources were approved.
- Think of discovery-only as "readable, not installable by ID" — and remember direct-URL installs bypass it.
- Treat stars, categories, effects, and compatibility declarations as metadata snapshots, not safety signals.

## Anti-patterns

- **Treating source priority as a fail-closed security control**: fetch failures can be skipped, letting a lower-priority source resolve the same identifier.
- **Registering an unreviewed source "now, approve later"** on integrations, workflows, workflow steps, or bundles: their `catalog add` default is install-allowed, so installation is permitted immediately.
- **Assuming discovery-only blocks all installation**: direct-source routes (`--from`, `--dev`) remain open and need independent review.
- **Reading stars or author-declared labels as safety assessments**: stars reflect the last docs build; labels are not enforced permissions or verified compatibility.
- **Assuming maintainer metadata validation is code review**: for every community type, maintainers check form and completeness only.
- **Assuming per-file catalog digests verify a release archive** (workflow step types): follow the checksum-before-install guidance for archives.
- **Assuming step-package installation is inert**: installation copies and validates files without importing Python, but later `specify workflow add`, `update`, `run`, and `resume` load installed step packages and execute import-time code with your privileges — even before checking for workflow updates or executing a particular custom step.
- **Editing generated community pages or maintaining a second Markdown listing**: directories are generated from the catalogs; submit catalog changes instead.

## Code Examples

```bash
# Inspect before you install: active sources, search, advertised releases
specify extension catalog list
specify extension search <query>
specify extension info <id> --versions

# Register a reviewed catalog as install-allowed (extensions/presets default to discovery-only)
specify extension catalog add https://catalog.example.com/extensions.json \
  --name approved-extensions \
  --priority 5 \
  --install-allowed
```
- **What it demonstrates**: the inspect-then-trust workflow — confirm the active stack and install policy first, then add a vetted source with explicit install permission.

## Reference Tables

### Catalog commands per component type

| Component type | Search / versions | List active catalogs |
| --- | --- | --- |
| Integrations | `specify integration search` / `info <id> --versions` | `specify integration catalog list` |
| Extensions | `specify extension search` / `info <id> --versions` | `specify extension catalog list` |
| Presets | `specify preset search` / `info <id> --versions` | `specify preset catalog list` |
| Workflows | `specify workflow search` / `info <id> --versions` | `specify workflow catalog list` |
| Workflow steps | `specify workflow step search` / `info <id> --versions` | `specify workflow step catalog list` |
| Bundles | `specify bundle search` / `info <id> --versions` | `specify bundle catalog list` |

Each group also provides `catalog add` and `catalog remove`; options, identifiers, install policies, and configuration filenames differ by type, so consult the type's reference before changing a stack. The version view lists current and historical releases and, where supported, labels the winning source installable or discovery-only.

### `catalog add` trust defaults

| Component type | Default when added |
| --- | --- |
| Integrations | Install-allowed |
| Extensions | Discovery-only; requires `--install-allowed` to enable installation |
| Presets | Discovery-only; requires `--install-allowed` to enable installation |
| Workflows | Install-allowed |
| Workflow steps | Install-allowed |
| Bundles | Install-allowed; use `--policy discovery-only` to restrict it |

### Precedence models

| Model | Applies to | Behavior |
| --- | --- | --- |
| Single-layer selection | Integrations, extensions, presets, workflows, workflow steps | Environment override replaces all; else project file replaces user + built-in; else user file replaces built-in; else built-in. Entries ordered by numeric priority within the layer |
| Merge by source ID | Bundles | Built-in + user + project merged; higher scope replaces same-ID lower scope; survivors sorted by numeric priority |

### Community surfaces and contribution routes

| Surface | What it is | Maintainer verification | Contribution route |
| --- | --- | --- | --- |
| Integrations | External adapters connecting Spec Kit to additional coding agents | Catalog entry metadata, not adapter implementations | PR editing `integrations/catalog.community.json` (built-ins follow a separate path) |
| Extensions | New capabilities: domain commands, external tool integrations, quality gates | Entry completeness and format, not the extension code | Extension Publishing Guide |
| Presets | Template, command, and terminology customization without changing tooling | Entry completeness and format, not the preset code | Preset Publishing Guide |
| Workflows | Reusable, resumable processes composing steps with inputs and review gates | Form and completeness, not code, scripts, or dependencies | Focused PR editing `workflows/catalog.community.json`; no submission issue form |
| Workflow step types | Executable Python `type:` packages beyond built-in step types | Submission metadata and package shape; automation never installs, imports, executes, or reviews code | Workflow Step Type Submission issue form |
| Bundles | Role or team stacks composing extensions, presets, workflows, and steps | Submission metadata complete and correctly formatted only | Bundle Submission issue form |
| Walkthroughs | Read-only examples of completed flows — greenfield and brownfield demos across .NET, Spring Boot/React, Java, Go, and custom preset/extension scenarios | Not reviewed, endorsed, or supported | Community-contributed guides |
| Friends | Companion projects: IDE extensions, agent plugins, TUI dashboards, hosted apps, converters | Not reviewed, endorsed, or supported unless explicitly marked first-party | Community-maintained projects |

For all six catalog-generated directories, the built-in community source is discovery-only: `search` and `info` can inspect entries, but installing by ID requires an explicitly added, vetted, install-allowed catalog (or an explicitly reviewed direct source). Workflow contributions go through a PR, not the Workflow Step Type Submission form — that form is for executable custom step packages, not workflow definitions.

## Worked Example

**Scenario**: your organization wants to adopt a community extension safely.

1. **Discover**: `specify extension search <query>` searches all active catalogs; the built-in community source appears but is discovery-only. `specify extension info <id> --versions` lists advertised releases — a discovery-only release remains non-installable by ID even when listed.
2. **Evaluate**: the generated community page is metadata only (author-declared category/effect, last-build stars). Review the extension's source repository, the exact release, its scripts, hooks, and dependencies — the listing is not an audit or endorsement.
3. **Choose the trust route**: do not flip the unvetted public community catalog to install-allowed; instead copy the vetted entry into a catalog your organization controls.
4. **Register**: `specify extension catalog add https://catalog.example.com/extensions.json --name approved-extensions --priority 5 --install-allowed` — extensions default to discovery-only, so the flag is required.
5. **Verify**: `specify extension catalog list` confirms the resulting source, precedence, and install policy. Remember that a project catalog file replaces the user and built-in layers, so re-list built-in sources in the project file if they must stay active — and remember priority is not fail-closed, since an unreachable higher-priority source can let a lower-priority one resolve the same identifier.

## Key Takeaways

1. One catalog per component type — schema, commands, configuration, and resolution stack are per type; curate one file per type.
2. A listing is not an audit or endorsement: community sources are discovery-only, and installation requires an explicitly install-allowed, vetted source.
3. Know the two precedence models — single-layer selection for five types, merge-by-source-ID for bundles; adding a first project catalog can silently drop built-in sources.
4. Check `catalog add` defaults before registering anything: four of six types are install-allowed by default.
5. Priority is not a security boundary; ordinary fetch failures can be skipped.
6. Generated community directories are metadata snapshots: stars at build time, author-declared labels, advisory compatibility, catalog-listed releases.
7. Step packages execute import-time code with your privileges on later workflow commands — vet the exact release, and verify archives with checksums rather than trusting per-file digests.

## Connects To

- **Ch 10**: catalog-URL environment overrides replace entire stacks (and allow installation); `~/.specify/auth.json` authenticates private catalog fetches and downloads.
- **Ch 08**: adopting Spec Kit in an unfamiliar project means treating its project catalog configuration as untrusted input and running `catalog list` first.
- **Ch 12**: community integrations are external adapters with their own package/catalog contracts and no direct-install route.
- **Ch 13 / Ch 14**: extension and preset catalog schemas, publishing guides, and trust details.
- **Ch 15 / Ch 16**: workflow and workflow-step catalogs, releases, and trust — including the step-package execution risk.
- **Ch 17**: bundle catalogs merge by source ID and carry their own policies and release history.
- **Software supply-chain security**: install-allowed vs discovery-only is an explicit trust boundary; metadata validation is not a code audit.

<!-- Sources: overview/catalogs.md; community/overview.md; community/bundles.md; community/extensions.md; community/friends.md; community/integrations.md; community/presets.md; community/walkthroughs.md; community/workflow-steps.md; community/workflows.md -->
