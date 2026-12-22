# Chapter 15: Workflows

## Core Idea

Workflows automate multi-step Spec Kit processes through YAML definitions that chain agent commands, prompts, shell tasks, control flow, and human review gates into repeatable, resumable runs. The engine checkpoints each step occurrence to disk, so `specify workflow resume` replays completed occurrences into their expression contexts without re-executing them and continues at the unfinished one. Workflows are distinct from the manual `/speckit.*` processes and from GitHub Actions workflows.

## Frameworks Introduced

- **Workflow definition (`workflow.yml`)**: a `schema_version: "1.0"` YAML document combining `workflow` metadata, advisory `requires`, typed `inputs`, declared `outputs`, and a non-empty `steps` list.
  - When to use: automating a repeatable multi-step process as a versioned, installable package — or as a local file run directly with `specify workflow run ./workflow.yml`.
  - How: declare inputs with `type`/`required`/`default`/`enum`/`prompt`; give every step a unique `id` without `:`; wire data forward with `{{ inputs.* }}` and `{{ steps.<id>.output.* }}`. `run` validates and then executes — it is not a dry-run validator, and there is no `specify workflow validate` command; test mutating examples in a disposable initialized project.
  - Why it works: each run persists the definition it started with (overlays applied) at `.specify/workflows/runs/<run_id>/workflow.yml`, so editing or reinstalling a workflow never changes an in-flight run, and updating an installed workflow does not add new inputs to existing runs.

- **Run–pause–resume lifecycle with review gates**: run states are `created`, `running`, `completed`, `paused`, `failed`, `aborted`; a `gate` step prompts on an interactive terminal or pauses otherwise, and a declared `verdict_input` can decide it without a prompt.
  - When to use: human approval at meaningful decision points, including non-interactive/CI runs.
  - How: declare a string input defaulting to `""`, bind it with `verdict_input:`, and supply the verdict on `run`/`resume` (for example `--input speckit_review_spec_verdict=approve`). Resume works only for `paused` or `failed` runs; run only one `specify workflow resume` per run ID at a time — overlapping resumes can repeat steps or overwrite checkpoints.
  - Failure mode: verdict inputs are per-gate — approving the specification does not approve the plan review — and an omitted or empty verdict input keeps the prompt-on-TTY-or-pause behavior.

- **Expression language**: a dedicated `{{ ... }}` language — not full Jinja2 or Python — with dot-path lookups, literals, comparisons, boolean logic, membership tests, and pipe filters over `inputs.*`, `steps.*`, `item`, `fan_in`, and `context.*`.
  - When to use: passing inputs and prior step outputs into later steps' `args`, `message`, `condition`, `env`, and `run` fields.
  - How: compose lookups with the built-in filters (`default`, `join`, `contains`, `map`, `from_json`, `to_json`, `upper`, `lower`, `split`, `length`) or installed workflow functions; parenthesize a filtered operand before comparing it (`{{ (inputs.items | length) >= 2 }}`); use `default` rather than `or` for fallbacks.
  - Failure mode: interpolation is plain string substitution with no quoting or escaping, so a value spliced into a shell `run` field is interpreted as shell syntax — prefer `strict: true` with `env` bindings for any dynamic value.

- **Workflow functions**: project-installed Python callables exposed as pipe filters, packaged as a `function.yml` manifest plus an `__init__.py` module under `.specify/workflows/functions/<id>/`.
  - When to use: a reusable transformation the built-in filters do not cover.
  - How: declare each export with `min_args`/`max_args` (`0 <= min_args <= max_args <= 16`, counting arguments after the piped value; both default to `0`); the handler is called as `handler(value, *args)`. Install with `specify workflow function add <id> --dev <directory>` or `--from <archive-url>` (exactly one source option required).
  - Trust note: function modules are imported before workflow validation on `run`/`resume`/`add`/`update`, so installing a package is a code-execution decision. Names share a flat namespace with built-in filters and other packages — collisions are errors and built-ins are never shadowed. Handlers must be stateless and thread-safe (fan-out evaluates filters concurrently), and resume is at-least-once.

- **Overlays and slots**: an overlay is a YAML list of edit operations (`insert_after`, `insert_before`, `replace`, `remove`) applied to an installed workflow's step list when the workflow is loaded; a `type: slot` step is a named no-op extension point that an overlay fills with a `replace` edit.
  - When to use: customizing an installed workflow without editing its package, so local changes survive `specify workflow add` and bundle upgrades (overlays live outside the installed directory and are preserved).
  - How: anchor each edit on a base step `id` (anchors resolve recursively inside `then`/`else`/`steps`/`cases.*`/`default`; fan-out `step` templates are not valid anchors). Precedence is lower-number-wins: higher `priority` numbers apply first, lower numbers apply last and win conflicts; equal priorities apply alphabetically by ID with the last ID winning; `priority` defaults to `10`. The composed result is validated like any other workflow definition.

- **Catalogs, releases, and publishing**: catalogs are prioritized JSON sources that `search` and `add` merge; entries advertise a current `version`/`url`/optional `sha256` plus an optional `releases` mapping of historical versions, each with its own pinned URL and SHA-256 digest.
  - When to use: discovering, installing, and exact-version-pinning shared workflows (`specify workflow add <id> --version <v>`).
  - How: the first usable configuration level — environment `SPECKIT_WORKFLOW_CATALOG_URL`, project `.specify/workflow-catalogs.yml`, user `~/.specify/workflow-catalogs.yml`, built-in defaults — supplies the whole stack, not an additive layer; `url` requires HTTPS; lower numeric priority wins with the first source breaking ties; `install_allowed` defaults to `false` in hand-authored configuration. Publish from a tag matching `workflow.version` with pinned release URLs (never branch URLs or `releases/latest`) and a computed SHA-256 digest; submit community entries by pull request editing `workflows/catalog.community.json`.

## Key Concepts

- **Run**: one execution with its own ID and state directory `.specify/workflows/runs/<run_id>/` containing `state.json` (run state and step outputs), `inputs.json` (resolved inputs), `workflow.yml` (definition snapshot with project overlays applied), and `log.jsonl` (append-only event log). Auto-generated run IDs are 8-character hex from `uuid4`; a local-file run outside a project stores state under the current directory's `.specify/workflows/runs/<run_id>/`.
- **Occurrence**: one execution of a step in the persisted execution tree. An authored step `id` is a local expression alias, not a global execution ID; qualified occurrence IDs such as `fan:template:0` (fan-out item) and `loop:step:1` (later loop iteration) are reporting views, not expression names. `current_step_index` is the root-sequence index; `current_step_id` is a compatibility view that during parallel fan-out may name an already-completed item.
- **Checkpoint/replay**: selected expansions and workflow bindings are saved before their child side effects, and results before work is marked complete; a failed checkpoint stops execution. On resume, completed occurrences replay without re-executing; a side effect interrupted before its completion checkpoint may repeat — resume is at-least-once, so make external writes safe to retry.
- **Verdict input**: a declared workflow input bound to a gate with `verdict_input`. A non-empty value matching an option (case-insensitive) auto-decides the gate; a non-matching non-empty string or a non-string fails it immediately; missing or empty prompts on a TTY or pauses. These inputs exist in bundled `speckit` workflow 1.0.2 and `bugfix` 1.0.1 with Specify CLI 0.15.1 or later.
- **`continue_on_error`**: a literal-boolean step field (coerced strings like `"true"` are rejected at validation) that records a returned `StepStatus.FAILED` result and continues to the next sibling; a non-zero exit code remains at `steps.<id>.output.exit_code`. It covers returned failures only — unhandled exceptions from `execute()` abort regardless — and never overrides a gate abort.
- **`on_reject`**: gate rejection policy — `abort` (default: reject → `StepStatus.FAILED` with `output.aborted = True`, run halts), `skip` (reject → `COMPLETED`; the author must branch on `steps.<gate-id>.output.choice` downstream; it does not auto-skip subsequent siblings), `retry` (reject → `PAUSED` so the next resume re-runs the gate).
- **Overlay anchor and slot**: an anchor is the `id` of a base-workflow step an edit targets (step IDs must not contain `:`; overlays cannot change metadata, `inputs`, `outputs`, `requires`, or defaults, cannot target steps added by other overlays, and an unknown anchor fails validation at resolve time). A `type: slot` step pairs a unique `id` anchor with a required human-readable `name`; unfilled it completes as `skipped` with `output: {slot: <name>}`, and a filling `replace` must reuse the `id` and preserve every output key later steps or `fan-in.wait_for` consume. Slots are not supported inside `fan-out.step` templates.
- **Workflow package**: `workflow.yml` plus companion scripts, modules, or resources. Directory and archive (`.zip`, `.tar.gz`, `.tgz`) installs preserve the complete package — archives may contain `workflow.yml` at the root or inside one top-level directory — while a raw YAML URL downloads no adjacent repository files. Resolve companions with `context.workflow_dir` or the shell's `SPECKIT_WORKFLOW_DIR`, not the caller's working directory.
- **Discovery-only catalog**: a source whose entries appear in `search`/`info` but cannot be installed from; the built-in `community` catalog is discovery-only. Catalog listing and install permission are not evidence of code review — maintainers check entries for form and completeness, not workflow code.
- **Workflow-call boundary**: workflow defaults do not cross a `workflow` step call; the child binds private inputs and its own defaults, and call results expose only declared JSON-safe `outputs` plus engine-owned status fields — not child inputs, internal step records, or logs.

## Mental Models

- Think of a run as a persisted execution tree, not a script log: resume replays completed occurrences and continues at the unfinished one, so design every side effect to be idempotent.
- Use `strict: true` with `env` bindings whenever a shell step needs dynamic values — treat every interpolated value as shell syntax, not data; there is no shell-escaping filter and no sandbox around a `shell` step.
- Use the `default` filter, not `or`, for fallbacks: `and`/`or` return booleans, so `{{ inputs.retries or 3 }}` is `true`, not `3`; `default` treats only `None` and `""` as missing — `0`, `false`, `[]`, `{}` pass through unchanged.
- Think of overlays as a lower-number-wins patch stack composed at load time, not edits to the installed package — which is exactly why they survive upgrades.

## Anti-patterns

- **Interpolating unconstrained values into a non-strict shell `run` field**: caller-supplied `inputs.*` and captured agent output can inject `;`, `|`, `&`, `$( )`, backticks, or quotes. Constrain inputs with `enum` allowlists, keep unconstrained values out of `run`, and remember quoting is not a security boundary.
- **Interpolating untrusted data into a gate `message`**: it is printed verbatim with no control-character stripping, so agent or caller output can inject terminal/ANSI escapes that alter or hide the approval prompt; surface untrusted material via `show_file` (control/ANSI-stripped) instead. Gates do not inspect or sanitise the command that follows them.
- **Treating catalog listing, install permission, or `requires` as safety evidence**: `requires` is advisory (no sandbox; `requires.permissions` is rejected at validation precisely because it would imply one), and maintainers do not audit workflow code. Review every shell step's `run` and `env` — including strict steps, nested branches, and fan-out templates — plus companion scripts, called workflows, custom step packages, and active overlays before executing.
- **Expecting exactly-once side effects across resume**: an interruption before a completion checkpoint repeats the side effect; make external writes idempotent.
- **Customizing an installed workflow by editing its `workflow.yml`**: upgrades overwrite the edit; use an overlay, which is preserved because it lives outside the installed workflow directory.
- **Using `continue_on_error` to override operator decisions or exceptions**, or **`or` to supply a fallback / an unparenthesized filter chain in a comparison**: gate aborts always halt the run and unhandled exceptions abort regardless of the flag; the operators return booleans, and `{{ inputs.items | length > 0 }}` raises an "ambiguous filter precedence" `ValueError` — parenthesize the filtered operand.

## Code Examples

```yaml
schema_version: "1.0"
workflow:
  id: "speckit"
  name: "Full SDD Cycle"
  version: "1.0.2"
  author: "GitHub"
  description: "Runs specify → plan → tasks → implement with review gates"

requires:
  speckit_version: ">=0.15.1"
  integrations:
    any:
      - "alquimia"
      - "claude"
      - "copilot"
      - "gemini"
      - "opencode"

inputs:
  spec:
    type: string
    required: true
    prompt: "Describe what you want to build"
  integration:
    type: string
    default: "auto"
    prompt: "Integration to use (e.g. claude, copilot, gemini; 'auto' uses the project's initialized integration)"
  speckit_review_spec_verdict:
    type: string
    default: ""
  speckit_review_plan_verdict:
    type: string
    default: ""

steps:
  - id: specify
    command: speckit.specify
    integration: "{{ inputs.integration }}"
    input:
      args: "{{ inputs.spec }}"

  - id: review-spec
    type: gate
    verdict_input: speckit_review_spec_verdict
    message: "Review the generated spec before planning."
    options: [approve, reject]
    on_reject: abort

  - id: plan
    command: speckit.plan
    integration: "{{ inputs.integration }}"
    input:
      args: "{{ inputs.spec }}"

  - id: review-plan
    type: gate
    verdict_input: speckit_review_plan_verdict
    message: "Review the plan before generating tasks."
    options: [approve, reject]
    on_reject: abort

  - id: tasks
    command: speckit.tasks
    integration: "{{ inputs.integration }}"
    input:
      args: "{{ inputs.spec }}"

  - id: implement
    command: speckit.implement
    integration: "{{ inputs.integration }}"
    input:
      args: "{{ inputs.spec }}"
```

- **What it demonstrates**: the bundled Full SDD Cycle workflow — typed inputs including two optional verdict inputs, advisory `requires`, command steps dispatching through `{{ inputs.integration }}`, and gate steps with `verdict_input` + `on_reject: abort` between phases.

## Reference Tables

### Bundled workflows and review-gate verdict inputs

| ID | Purpose | Main input |
| --- | --- | --- |
| `speckit` | Full SDD delivery cycle with specification and plan review gates | `spec` |
| `bugfix` | Bug assessment, fixing, and validation | `report` |
| `assess` | Idea intake, research, definition, shaping, and decision | `idea` |

| Workflow | Review gate | Verdict input |
| --- | --- | --- |
| `speckit` | `review-spec` | `speckit_review_spec_verdict` |
| `speckit` | `review-plan` | `speckit_review_plan_verdict` |
| `bugfix` | `review-assessment` | `bug_review_assessment_verdict` |

The `speckit` workflow declares `spec`, optional `integration`, and the two verdict inputs — not a `scope` input. Verdict inputs are optional strings defaulting to `""`: omitting one or supplying an empty value keeps the prompt on an interactive terminal or pause otherwise. Use `specify workflow info <id>` for metadata, inputs, and the step graph.

### Input types

| Type | Accepts | Example |
| --- | --- | --- |
| `string` | Any string | `"user-auth"` |
| `number` | Numeric strings → int/float; integers and integer strings preserved exactly, even above `2**53`; decimal/exponent strings use floating-point conversion with whole-valued results stored as integers | `"42"` → `42` |
| `boolean` | `true`/`1`/`yes` → `True`; `false`/`0`/`no` → `False` | `"true"` → `True` |

Booleans, non-numeric values, and non-finite numbers are rejected for `number`. Required inputs must be supplied or prompted; defaults and enum membership are validated.

### Expression namespaces and filters

| Namespace | Description |
| --- | --- |
| `inputs.spec` | Workflow input values |
| `steps.specify.output.file` | Output from a previous step |
| `item` | Current item in a fan-out iteration |
| `fan_in` | Fan-in aggregation context |
| `context.run_id` | Current workflow run ID; empty string outside a run context |
| `context.workflow_dir` | Resolved absolute path to the workflow source directory; empty string for string-loaded workflows; preserved on resume |

| Filter | Behavior |
| --- | --- |
| `default` | Fallback for `None` or the empty string only — other falsy values (`0`, `false`, `[]`, `{}`) pass through unchanged |
| `join` / `contains` / `map` | Older, permissive filters: `join` stringifies unsupported values; `map`/`contains` return fallbacks rather than raising |
| `from_json` | Parse a JSON string; rejects bare `NaN`/`Infinity`/`-Infinity` (quoted `"NaN"` remains valid) |
| `to_json` | Serialize deterministically (keys sorted, non-ASCII unescaped); rejects non-finite floats and non-string mapping keys |
| `upper` / `lower` | Accept strings only |
| `split` | Requires a string value and a non-empty string separator |
| `length` | Accepts lists and strings; rejects mappings |

Types are validated, not coerced — mismatches raise a `ValueError` naming the problem, and a wrong argument count is reported as a known filter misused, distinct from an unknown filter name.

### Expression syntax rules

- Forms: dot-path lookup (`{{ inputs.name }}`, `{{ steps.test.output.exit_code }}`), literals (strings, numbers, `true`/`false`, `none`/`null`, lists such as `[1, 2]`), comparisons (`==`, `!=`, `>`, `<`, `>=`, `<=`), boolean logic (`and`, `or`, `not`), membership (`in`, `not in`), and filters (`{{ inputs.tags | split(',') | length }}`). Numeric literals accept scientific notation (`1e3`, `-2E-3`) and forms such as `5`, `-5`, `+5`, `1_000`, `0.5`, `.5`, `5.`, `1.5e3`. A list from a named value can be indexed repeatedly, including with negative indices (`{{ inputs.matrix[0][-1] }}`); an out-of-range index raises `IndexError` and indexing a non-list raises `TypeError`.
- Precedence, loosest to tightest: `or`, `and`, `not`, then the comparisons. All comparisons share one level and chain as in Python and Jinja2: `{{ 0 <= inputs.n <= 10 }}` means `{{ 0 <= inputs.n and inputs.n <= 10 }}`, with the shared operand evaluated once and evaluation stopping at the first false pair; explicit parentheses end a chain. `and`/`or` evaluate their right side only when the left side does not decide the result, but when the right side is evaluated its errors still fail the run.
- Comparisons follow Python's equality and ordering semantics, with numeric-string coercion when both operands are numbers or numeric strings (captured stdout `"10"` compared with `10` or `"9"`). Booleans are not coerced against strings (`"0" == false` and `"1" == true` are `false`, while `true == 1` is `true`), and ordering comparisons between incompatible types evaluate to `false` rather than raising.
- The body of every `{{ }}` block must be a valid expression: prose (`{{ some text }}`), a key with characters other than letters, digits, `_` and `-` (`{{ inputs.weird:key }}` — earlier releases could resolve it when the key existed; it now fails at runtime), or arithmetic (`{{ count + 1 }}`) raises a `ValueError` naming the offending token. Quoted-key lookup is not supported, and workflow validation may not detect these expressions before execution.
- Typed values: a single expression (`{{ expr }}` by itself) returns its value without string conversion; mixed templates (`prefix {{ expr }}`) return text, with an embedded null becoming empty text. Use `to_json` when a structured value must cross a text boundary.

### Workflow function contract

- Manifest: `id`, `name`, `version`, `description`, and a `functions` list of exports with `name`, `handler`, `min_args`, `max_args`, `description`. Export names are lowercase identifiers (`a-z`, `0-9`, `_`), unique in a package; package IDs use the same safe path-component validation as custom workflow steps.
- Call forms: a bare filter is accepted only when `min_args` is zero; parenthesized calls must contain at least one argument and stay within the declared bounds. Bounds are enforced when the expression is evaluated — filter names and argument counts in wrapped `{{ ... }}` expressions are not checked during workflow validation. The handler receives the piped value followed by the explicit filter arguments: `handler(value, *args)`.
- Installation follows the custom-step package rules: files are validated and copied through a private staging directory, symlinks and unsupported file types are rejected, `.git`/`__pycache__`/`.DS_Store` are not copied, and a package may contain at most 512 entries, 50 MiB, and 32 directory levels. A `--from` install shows an untrusted-source prompt with the URL before any request and requires the URL, final URL, and `Content-Type` to agree on the archive format. `--force` replaces an existing package with the same package ID but cannot replace a function export owned by another package.
- Loading and collisions: installing validates and copies but does not import; running, resuming, adding, or updating a workflow loads installed function modules before workflow validation. Installation rejects a name that is a built-in filter or already provided by another package (whether in the registry or only on disk); runtime loading also fails on a collision, naming every colliding function and both sources, before any package code is imported — built-in filters are never replaced. Packages with an invalid or unreadable manifest, or whose module fails to import, are skipped, so their filters may later be reported as unknown.
- Registry and errors: `list` reads the persisted registry only and does not import package code; a package hand-copied into `.specify/workflows/functions/` is loaded when a workflow runs but is not listed. The filter registry is process-global while a workflow is loaded. Handler exceptions are normalized as `ValueError` messages prefixed with the function name (`BaseException` subclasses are not intercepted); return values follow the existing expression consumer rules rather than a function-specific type contract.

### Overlay edit operations and fields

| Operation | `step` required | Effect |
| --- | --- | --- |
| `insert_after` | yes | Insert `step` immediately after the anchor step |
| `insert_before` | yes | Insert `step` immediately before the anchor step |
| `replace` | yes | Replace the anchor step with `step` |
| `remove` | no | Remove the anchor step from the list |

Fields: `id` (required; lowercase letters/digits/hyphens only — no dots, underscores, path separators, or `overlays`), `extends` (required; same safe-id format; `overlays`, `runs`, `steps` reserved), `priority` (integer, default `10`; lower wins; missing/invalid falls back to `10`), `enabled` (boolean, default `true`), `edits` (required non-empty list). Project overlays live at `.specify/workflows/overlays/<extends>/<id>.yml`; `specify workflow overlay add <file> --priority <n>` validates and copies the file, with `--priority` defaulting to `10` and overriding the file's `priority` field.

### Catalog configuration levels

| Level | Workflows |
| --- | --- |
| Environment override | `SPECKIT_WORKFLOW_CATALOG_URL` (selects one install-allowed source) |
| Project | `.specify/workflow-catalogs.yml` |
| User | `~/.specify/workflow-catalogs.yml` |
| Default | Official and community workflow catalogs |

The first usable level supplies the whole stack; empty configurations fall through, while malformed YAML and invalid URLs/priorities report errors. Lower numeric priorities win; the first source wins ties. `specify workflow catalog add <url>` creates install-allowed project entries with priority after existing entries (re-adding the same URL with the same name succeeds; a different name is rejected); adding a project stack replaces implicit defaults unless included explicitly. `catalog remove <index>` uses the priority-ordered listing index (ascending priority, YAML declaration order breaking ties, entries without a URL skipped) and cannot remove sources supplied by `SPECKIT_WORKFLOW_CATALOG_URL`.

### Catalog resolution and releases

- Lookups merge all active catalogs, even for an exact ID — sources are processed in reverse priority order so higher-precedence entries overwrite lower-precedence ones. Vet every active source, not just the one expected to win.
- The winning entry supplies its metadata, releases, and installation policy together; a lower-priority entry cannot supply a missing version or override a winning discovery-only decision. A source that fails to fetch contributes no entries, so a lower-priority source can supply the ID when the preferred source is unavailable; if every catalog fails, lookup reports an error. A fetched catalog must be a JSON object whose `workflows` collection accepts mapping or list forms; unsupported shapes and non-mapping entries are skipped (not fetch failures).
- The requested `--version` must exist in the highest-priority catalog that provides the workflow — no fallback to another source, and discovery-only catalogs cannot be installed from. The downloaded workflow ID, version, and declared digest are verified before installation. `--version` does not apply to local paths, direct URLs, or `--from` installs; equivalent spellings such as `v1.0` select an advertised `1.0.0` release. Each historical release needs its own URL and SHA-256 digest; `requires`, when present, must match the downloaded definition. First-party entries marked `bundled: true` use packaged definitions rather than a network download.
- Catalog JSON and freshness metadata are cached for one hour in `.specify/workflows/.cache/`, keyed by URL hash; cache I/O does not follow symlinks, writes atomically replace cache files, and unsafe writes log a warning without discarding the fetched result. Private downloads use shared opt-in authentication from `~/.specify/auth.json` — a token environment variable alone does not enable it; never embed credentials in catalog JSON or URLs.

### Publishing and release rules

- Prepare: a valid `workflow.yml` with a unique ID, descriptive name, and quoted `X.Y.Z` version; a README describing the process, inputs, step graph, required integrations, tools, credentials, outputs, failure behavior, and side effects; an open-source license and preferably a changelog; and evidence from running the workflow on a real project, including relevant rejection, failure, and resume paths.
- Package and tag: publish from a version tag matching `workflow.version` (`git tag v1.0.0 && git push origin v1.0.0`). A single-file workflow can use a tag-pinned raw URL; a definition needing scripts or resources ships as a `.zip`, `.tar.gz`, or `.tgz` package. Use pinned release URLs, not branch URLs or `releases/latest`, and compute and publish a SHA-256 digest for downloadable content, especially when advertising historical releases.
- Test the published artifact in an initialized test project (`specify workflow add <id> --from <pinned-url>`, `info`, `run`), exercising gates and resume, not just installation — `info` shows metadata, inputs, and steps, not a safety proof.
- Submit: a pull request editing `workflows/catalog.community.json`, adding the entry under the `workflows` mapping sorted alphabetically by workflow ID (fields include `id`, `name`, `description`, `author`, `version`, `url`, `sha256`, `repository`, `license`, `requires`, `tags`, and timestamps). There is no workflow-definition submission issue form — the separate Workflow Step Type Submission form is for executable custom step packages. The community workflow directory and its detail pages are generated from this catalog during documentation builds (preview with `python3 docs/generate_workflows.py`, adding `--fetch-stars` to refresh build-time repository stars); do not maintain a separate Markdown listing or edit generated pages.
- Trust and updates: the community catalog is discovery-only by default — acceptance makes a workflow discoverable with `specify workflow search`, not automatically installable by ID; after vetting, install its pinned URL explicitly or use a separately configured catalog you trust and allow for installation. Maintainers check catalog entry form and completeness, which is not a security review, an endorsement, or a support commitment. For release updates, bump `workflow.version`, retest (including failure and resume paths), publish a new tag and versioned artifact, and submit a catalog PR updating the current `version`, `url`, digest, and requirements while preserving advertised historical releases; repeat source review on every update.

### CLI command map

| Command | Contract |
| --- | --- |
| `specify workflow run <source>` | Run an installed, enabled ID or a local YAML file; `-i`/`--input key=value` (repeatable); `--json` emits a single outcome object on stdout (step output, including gate prompts, goes to stderr) |
| `specify workflow resume <run_id>` | Resume a `paused`/`failed` run; `--input` merges over stored root inputs and is re-validated; unknown root input names are ignored; updated values affect only unfinished work |
| `specify workflow status [<run_id>]` | Show one run or list all runs; `--json` |
| `specify workflow definition <run_id> --json` | Emit the definition the run was started with; `--json` required (omitting it exits `2` with usage on stderr) |
| `specify workflow add <source>` | Install from catalog, HTTPS URL, local YAML, directory containing `workflow.yml`, or `.zip`/`.tar.gz`/`.tgz` archive; options `--dev`, `--from <url>`, `--version <version>` |
| `specify workflow list` / `search [query]` / `info <id>` / `resolve <id>` | List installed; search active catalogs (`--tag`, `--author`); show metadata/inputs/steps (`info --versions` adds advertised historical versions and whether the winning catalog is installable or discovery-only); show base/overlay stack and step source attribution (not complete shell commands or env bindings) |
| `specify workflow update [id]` / `enable` / `disable` / `remove <id>` | Update one or all installed catalog workflows to the latest catalog version (prompts; keeps the installed copy on failure); disabled workflows stay listed marked `[disabled]` but refuse to run |
| `specify workflow function add/list/remove` | Manage function packages; `add` requires exactly one of `--dev <directory>` / `--from <archive-url>`; `list --json` reports registry metadata without importing package code |
| `specify workflow overlay add/list/set-priority/enable/disable/remove` | Manage project overlays; disabled overlays are ignored during resolution |
| `specify workflow catalog list/add/remove` | Manage project catalog sources |

Most commands require an initialized Spec Kit project; the exception is `specify workflow run <local-file.{yml,yaml}>`. Run JSON outcomes carry `run_id`, `workflow_id` (from the YAML's `workflow.id`), `status`, `current_step_id`, `current_step_index`, a `gate` object (`step_id`, `message`, `options`, `choice` — `null` while awaiting a decision) when paused or aborted at a gate, and an `error` field for `failed`/`aborted` runs (persisted in `state.json`, so `status --json` surfaces the same message); `completed` and `paused` runs omit `error`. Check exit status and whether stdout contains a payload before parsing — some pre-execution errors leave stdout empty and report on stderr.

### Run definition JSON (`definition --json`)

- `definition` is the run's persisted workflow verbatim, overlays already applied; every key passes through (`requires`, `outputs`, unknown keys), nothing is added or filled in (an omitted field means the engine default applies at run time), and expressions are not evaluated. An omitted `schema_version` defaults to `"1.0"` and the engine compares `str(schema_version)`, so unquoted `schema_version: 1.0` appears as the JSON number `1.0`. It reads only the run's persisted data, never the installed workflow.
- `workflow_scopes` (always present) holds the frozen definition of every reached workflow call in execution order as `{scope_path, workflow_id, definition}`; a call step inside `definition` stays as authored (the callee is never expanded in place), unreached calls have no entry, and a call inside a loop or fan-out has one entry per iteration/item. Steps generated at run time through `StepResult.next_steps` are not exported. `scope_path` lists the authored `id` of every enclosing step (`step-<index>` when absent), with containers (`if`, `switch`, loops, fan-out) as elements and each loop iteration/fan-out item adding its index as a string, including the first (`["loop", "0", "call"]`).
- To match an active gate (`status --json` reports `gate.step_id` and `gate.scope_path`) to its definition: read a missing `gate.scope_path` as `[]`, take the `workflow_scopes` entry with the longest `scope_path` that is a prefix of the gate's (otherwise the root `definition`), then find the step whose `id` equals the authored step ID. In later loop iterations and fan-out items `step_id` is qualified as `<container>:<id>:<n>` (for example `fan:g:0`); the authored ID is the second-to-last `:`-separated segment. Fan-out templates have their own ID namespace — if `gate.scope_path` runs through a fan-out step, look only inside that step's `step` template.
- Plain-JSON conversion is loss-aware: values JSON cannot represent appear as strings, `!!binary` becomes a `"<binary: N bytes>"` placeholder, `!!set` becomes a list sorted by JSON form, non-string keys and non-finite numbers are stringified, keys collapsing to the same JSON property name fail the command, YAML aliases are duplicated (recursive or over-budget alias graphs fail), a 32 MiB cap applies to the whole response, and stringified non-string keys over 256 characters are rejected. Failures write a single `{"error": "<message>"}` to stderr, leave stdout empty, and exit `1` (usage errors with `--json` exit `2`).

## Worked Example

**Scenario**: run the bundled `speckit` workflow on a non-interactive terminal and drive its two review gates with verdict inputs.

1. Start the run: `specify workflow run speckit --input spec="Build a kanban board"`. The `specify` command step executes; the engine then reaches `review-spec`, and with no interactive terminal and no verdict supplied, the gate pauses the run.
2. Inspect the pause with `specify workflow status <run_id> --json`: the payload shows `"status": "paused"`, `current_step_id: "review-spec"`, and a `gate` object carrying `step_id`, the `message` ("Review the generated spec before planning."), `options: ["approve", "reject"]`, and `"choice": null`.
3. Approve the specification without a terminal: `specify workflow resume <run_id> --input speckit_review_spec_verdict=approve`. Resume replays the completed `specify` occurrence into the expression context without running its implementation again, then continues at `plan`. Approving the specification does not approve the plan review.
4. When the run pauses at `review-plan`, approve it separately: `specify workflow resume <run_id> --input speckit_review_plan_verdict=approve`. The run executes `tasks` and `implement` and completes. Each `--input` on resume merges over the run's stored root inputs and is re-validated; updated values affect only unfinished work — completed steps and calls are not reinterpreted or repeated.
5. Failure path: if a step fails outright (no `continue_on_error`), the run becomes `failed` and the JSON outcome carries an `error` field with the terminal step's message (also persisted in `state.json`). After correcting the cause, resume with updated inputs — for example `specify workflow resume <run_id> --input cmd="exit 0"` — and only unfinished work re-runs.

Why it works: each gate reads its own declared verdict input, the run's persisted snapshot keeps the definition fixed across resumes, and replay-on-resume makes the pause/resume cycle safe for completed work — while any side effect interrupted before its completion checkpoint may still repeat.

## Key Takeaways

1. Model automations as versioned YAML packages with typed inputs and `id`-addressed steps; validate by running in a disposable project — `run` executes, it does not dry-run.
2. Place gates at meaningful decision points and bind each to its own `verdict_input` (default `""`) so one definition serves both interactive and non-interactive runs.
3. Design for at-least-once resume: completed occurrences replay, but uncheckpointed side effects repeat — make external writes idempotent.
4. Write expressions in the dedicated `{{ }}` language: parenthesize filtered operands before comparisons, use `default` (not `or`) for fallbacks, and remember `default` treats only `None` and `""` as missing.
5. Keep dynamic values out of shell source: `strict: true` + `env` bindings, `enum` allowlists for caller inputs, and never interpolate agent output into `run` or gate `message`.
6. Customize installed workflows with overlays (lower priority number wins; anchors are step `id`s), filling declared `slot` steps with `replace` edits that preserve output keys.
7. Vet before installing and publish responsibly: catalogs are discovery metadata, `requires` is advisory, function packages execute Python at load time, and releases need pinned tags/URLs plus SHA-256 digests — digest verification establishes which bytes were installed, not whether those bytes are safe.

## Connects To

- **Ch 16**: workflow steps — the built-in and custom step types (`command`, `prompt`, `shell`, `gate`, `if`/`switch`, loops, `fan-out`/`fan-in`, `workflow`) that workflow definitions compose, plus step registration, validation, and the `StepBase` contract.
- **Ch 10**: core CLI/configuration — `specify init` prerequisites, the `.specify/` project layout, and local development loops.
- **Ch 11**: catalogs/trust/community — the trust model for workflow catalogs, community entries, and what maintainers do and do not check.
- **Ch 12**: integrations — `command`/`prompt` steps dispatch through integration CLIs (`integration`, `model`, per-step options).
- **Ch 17**: bundles — overlays survive workflow and bundle upgrades because they live outside the installed package directory.
- **GitHub Actions**: Spec Kit workflows are a separate engine with their own YAML schema, state, and resume semantics — do not conflate the two.
- **Jinja2 / Python**: the expression language is deliberately dedicated — no arithmetic, no quoted-key lookup, no full Jinja2 or Python semantics; assumptions from either break at runtime.

<!-- Sources: workflows/overview.md, workflows/cli.md, workflows/developing.md, workflows/api.md, workflows/expressions.md, workflows/functions.md, workflows/overlays.md, workflows/catalogs.md, workflows/publishing.md -->
