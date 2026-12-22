# Chapter 16: Workflow Steps

## Core Idea

Workflow steps are reusable units of executable behavior that a workflow selects with `type:` and configures; the workflow engine owns sequencing, execution state, checkpoints, and resume, while every step — built-in or an installed custom Python package — implements the same `StepBase` contract: `validate(config) -> list[str]` and a stateless, thread-safe `execute(config, context) -> StepResult`.

## Frameworks Introduced

- **Built-in step types**: fourteen types ship with Specify CLI and need no separate installation — `command` (selected when `type` is omitted), `prompt`, `shell`, `github`, `init`, `slot`, `gate`, `if`, `switch`, `while`, `do-while`, `fan-out`, `fan-in`, and `workflow` (calls another installed workflow within the same run).
  - When to use: composing behavior declaratively inside a workflow definition.
  - How: set `type:` and supply the type's configuration fields; the engine runs the step as part of the workflow — there is no separate step-run command. Step IDs are local expression aliases and must not contain `:` (reserved for generated occurrence IDs).

- **Custom step package contract**: a directory package with `step.yml` (identity) and `__init__.py` (a `StepBase` subclass) as regular, non-symlink files at the package root, plus optional nested modules and data files.
  - When to use: reusable executable behavior does not fit an existing type; use a `workflow` call when composing existing steps is sufficient.
  - How: make `step.type_key`, the `<step_id>` passed on the command line, and `StepBase.type_key` identical — the ID is never inferred from package content, and one package provides exactly one type key. Iterate locally with `specify workflow step add <id> --dev ./my-step` (a directory, not an archive or bare `step.yml`) and `--force` after editing; install archives with `--from <url>` (`.zip`/`.tar.gz`/`.tgz`, package at root or under exactly one top-level directory, unrelated top-level siblings rejected) or from an install-allowed catalog with bare `add <id>` (catalog installs resolve individual file URLs, then go through the same validation and commit path). A direct `--from` URL install shows a default-deny trust confirmation before any network request — declining cancels with no request and no error; HTTPS is required (HTTP permitted only for loopback hosts), redirects must remain secure, and downloads are size-bounded.
  - Validation limits: no symlinks anywhere in the tree and no non-regular files; `.git`, `__pycache__`, `.DS_Store` skipped without inspection; at most 512 retained entries, 32 directory levels, 50 MiB retained content; archive transports add 512 entries, 50 MiB downloaded/extracted, 10 MiB per member. Installation validates and copies but does not import; installed modules load at startup of `workflow add`, `update`, `run`, and `resume` — executing import-time Python with your privileges even before a particular step is selected.

- **Step Python API**: import `StepBase`, `StepContext`, `StepResult`, `StepStatus` from `specify_cli.workflows.base`; built-in and custom steps implement the same methods and types, and neither delivery route authorizes a step to mutate the engine's registry or checkpoint state.
  - When to use: implementing a custom type (or understanding what built-ins do).
  - How: override `validate()` — preserving the base `id` check with `super().validate(config)` — and `execute()`; return explicit `StepResult` status, `output`, and `next_steps`. Execution does not automatically call the validator, so guard invalid configuration in `execute()` too. Derive per-run values from `config` and `context`, never mutable `self` attributes: one instance can be called from several threads during concurrent fan-out.
  - Status semantics: return `COMPLETED` for success, `SKIPPED` to record a skip, `PAUSED` to stop for a later resume, `FAILED` with `error=` plus diagnostics in `output` (so the engine can apply `continue_on_error`). `PENDING` and `RUNNING` exist in the enum but the engine treats them as completed. `can_resume(state)` returns true in the base class and the current engine does not call it as a resume gate — never use it as an authorization or safety check.
  - Failure mode: an unhandled exception stops the run regardless of `continue_on_error`; catch expected failures inside the step and return `StepResult(status=StepStatus.FAILED, ...)`.

- **Capture contract for `command`/`prompt` steps**: by default these steps stream the integration CLI's output to the terminal, so `steps.<id>.output.stdout`/`.stderr` are empty strings; `capture: true` retains that text in the step result for later expressions.
  - When to use: a later step must read agent output — for example to branch on a verdict.
  - How: set `capture: true` (literal boolean), optionally `capture_max_bytes` (per stream; positive integer or `-1`; default `1048576`) and `timeout` (seconds; `command` default `600` and only with `capture: true` — a streaming `command` has no timeout; `prompt` default `300`, always applies). Before parsing captured text, guard on `exit_code == 0` and the `stdout_truncated`/`timed_out`/`interrupted` flags — filters like `from_json` parse whatever text is there.
  - Trust note: captured output is persisted in plain text in the run's `state.json`, is not redacted, is not printed to the terminal or written to `log.jsonl`, and is untrusted agent output — never interpolate it into a shell `run` field or gate `message`.

- **Gate verdict inputs**: `verdict_input` binds a gate's verdict to a named, declared workflow input so a run can be decided without a prompt.
  - When to use: non-interactive runs, or a gate inside a called workflow (map a root input through each workflow boundary and resume the root run).
  - How: declare the input (string, default `""`), set `verdict_input:` on the gate, and supply `--input <name>=approve` on `run`/`resume`. Not supported inside a `fan-out` template — including through one or more workflow calls, because `inside_fan_out` is preserved across boundaries; place the gate before the fan-out or after a `fan-in`. With `on_reject: retry`, a bound reject verdict is consumed and the stored input reset to `""`, so the input must accept `""` — if it declares an `enum`, include the empty string or `specify workflow add` reports a validation error and the run can no longer be resumed.

- **Workflow composition (`type: workflow`)**: execute an installed, enabled workflow as a private scope of the same run — no separate child run is created.
  - When to use: composing existing workflows/steps instead of writing a custom type.
  - How: pass only declared inputs through `input:` (unknown names, missing required values, and invalid types/enums fail the call); the child sees its own inputs, step results, and defaults — never the caller's `inputs`, step results, `item`/`fan_in`, or workflow defaults. Values cross back only through declared `outputs` (`value:` expressions); the caller reads `{{ steps.<call-id>.output.<name> }}`. Output includes `workflow` and `status` (failures add `error` when reported; an abort adds `aborted: true`); `integration`, `model`, `options`, and `input` are reserved names; returned values must be JSON-safe. Maximum included depth is 16 with the root at depth 0; repeated workflow IDs on the active call path are cycles, while diamonds are allowed.
  - Error boundary: `continue_on_error: true` on the call handles a returned child failure and call-boundary contract failures (unavailable target, invalid mapped input, cycle, depth limit, invalid declared output) — but not step exceptions, expression errors, interruptions, or checkpoint failures, which propagate as at the root. Pauses and explicit aborts always stop execution. Only root-declared inputs can be supplied to `workflow resume --input`; structured status identifies a nested gate with `gate.scope_path`.

- **Step catalogs and publishing**: step catalogs are independent of workflow catalogs and advertise executable Python packages as individual file URLs (`step_yml_url` or `url`, `init_url`, optional `extra_files`) with per-file `sha256` digests — catalog installation downloads individual files, not the `--from` archive.
  - When to use: discovering, exact-version installing (`specify workflow step add <id> --version <v>`), and submitting custom step types.
  - How: configuration levels mirror workflow catalogs — environment `SPECKIT_STEP_CATALOG_URL`, project `.specify/step-catalogs.yml`, user `~/.specify/step-catalogs.yml`, built-in defaults; the first usable level supplies the whole stack, HTTPS is required, lower numeric priority wins. `--version` selects an exact advertised release (equivalent PEP 440 spellings such as `v1.0` and `1.0` select the same release), never falls back to a lower-priority catalog, cannot be combined with `--dev`/`--from`, and discovery-only sources remain non-installable; only one version of a step ID can be installed at a time (`--force` replaces after review).
  - Submission: the canonical intake is the Workflow Step Type Submission issue form. Opening it applies only `triage-must-have`; a maintainer applies `workflow-step-submission` to start automated metadata validation, which proposes catalog changes in a draft PR — the automation never installs, imports, executes, or reviews submitted Python. Accepted entries land in `workflows/step-catalog.community.json`; the built-in community catalog is discovery-only, so install the reviewed versioned archive with `--from` or from a catalog you explicitly allow. Submissions require tag-pinned `raw.githubusercontent.com` file URLs in the submitted repository, a per-file SHA-256 mapping whose keys are exactly the downloaded files, an exact SPDX license identifier matching the repository license at the release tag, and PEP 440 versions matching the manifest and release tag.

## Key Concepts

- **type_key**: the step's type identity, identical across the YAML `type:`, `step.yml`'s `step.type_key`, the CLI/catalog ID, and the `StepBase` subclass attribute. Additional classes in `__init__.py` do not register additional types (an author attestation, not a maintainer code check).
- **StepContext**: per-execution context with `inputs`, `steps` (previous result records keyed by authored step ID, outputs under each record's `output`), `item`, `inside_fan_out`, `fan_in`, `default_integration`, `default_model`, `default_options`, `default_reasoning_effort`/`default_context_size` (as written — possibly unevaluated expressions), `project_root`, `run_id`, `is_resume`, and `workflow_dir`. Mappings default to empty dictionaries, flags to false, optional paths/identifiers to `None`; paths are strings, not `Path` objects, and `workflow_dir` need not equal `project_root`. Treat inputs and previous result records as context, not as a way to rewrite run state; return outputs through `StepResult`.
- **StepResult**: `status` (default `completed`), `output` (mapping, default empty; must be serializable — the engine persists it and exposes it to `{{ steps.<id>.output.* }}`), `next_steps` (a list of nested step-definition mappings for control-flow expansion, not step instances), and `error` (message for failure, otherwise null).
- **Occurrence replay and resume**: completed occurrences are replayed on resume without calling their implementations again; selected branches and nested expansions remain fixed; unfinished occurrences continue under the workflow resume rules. A side effect performed before its completion checkpoint can repeat — execution is at-least-once, not exactly-once; snapshots freeze definitions, not step package code or external resources.
- **Installed type discovery**: each installed step records only the kind of its source — `catalog` (optionally with the catalog name), `local`, or `url`; local paths and source URLs are never persisted. Use `specify workflow step list` / `info <id>` for provenance; do not mutate the host's internal Python registry.
- **Strict shell mode and env bindings**: `strict: true` rejects `{{` markers anywhere in `run` (checked at validation and immediately before execution); `strict` must be a boolean. The optional `env` mapping (both modes) takes literal names matching `[A-Za-z_][A-Za-z0-9_]*` and string values that may contain expressions — each evaluated once, must resolve to a string without NUL characters; single-expression bindings preserve the result type (a number is rejected, not converted), mixed templates interpolate (embedded null becomes empty text). Bindings override the inherited environment for that subprocess only; `SPECKIT_WORKFLOW_DIR` is auto-set and reserved (case-insensitively). Strict mode is not a sandbox: bindings such as `PATH`, `PYTHONPATH`, `BASH_ENV`, or `NODE_OPTIONS` can still control execution.
- **Shell output handling**: `timeout` must be a positive number (default `300` seconds) and kills the command on expiry; output is captured for later expressions. Decoding uses the locale's preferred encoding unless `output_encoding` names a Python codec (validated before the command runs; invalid bytes fail the step). `output_format: json` parses stdout into typed `output.data` — invalid JSON, including bare `NaN`/`Infinity`/`-Infinity`, fails the step while preserving `stdout`, `stderr`, and `exit_code`.
- **Per-step integration configuration**: `integration_args` (ordered list of strings) and `integration_options` (mapping with string keys) pass structured runtime configuration to integrations that support it, resolved with the expression mechanism and validated by the selected integration. A command step's `options` mapping (merged over `workflow.options`) is recorded as `steps.<id>.output.options` but is not passed to the integration CLI — use `integration_args`, `integration_options`, `model`, or `reasoning_effort`/`context_size` to change the invocation. When a failed or paused command is resumed, the complete dispatch configuration is re-resolved from the current inputs. For Docker Agent, a per-step agent reference in `integration_args` takes precedence over `SPECKIT_INTEGRATION_DOCKER_AGENT_EXTRA_ARGS`, which is then ignored entirely for that step.
- **Fan-out / fan-in**: `fan-out` dispatches its `step` template for each item in `items:` (`max_concurrency: 1` default is sequential; higher values run items concurrently with independent contexts and ordered results at `steps.<fan-out-id>.output.results`). `fan-in` aggregates via `wait_for:` referencing declared step IDs — for a fan-out, use the fan-out step's own `id`; generated item aliases such as `fan:template:0` are reporting-only and not valid `wait_for` targets.
- **GitHub step**: `type: github` uses the installed `gh` CLI and its active authentication against `api.github.com` for an explicit `owner/repo` (no Git remote or checkout required); `operation: add-label` with `target: issue|pull_request`, a positive-integer `number`, and one existing `label` (up to 50 characters). It checks the target's existing labels, skips the write when the label is already present, and verifies GitHub's response — safe to retry; it does not request or elevate permissions, post comments, or infer maintainer intent.
- **Decision 0.9.0 (community step package)**: version-pinned release notes for the Decision step maintained by Markus Wondrak (the MIT-licensed manifest credits `spec-kit-decision-step contributors`, which is not a substitute for maintainer attribution). It declares Spec Kit `>=0.11.0` compatibility — advisory, not enforced by the installer — while installing its versioned release archive with `--from` requires Spec Kit `>=1.1.0`. It uses the host's PyYAML and `specify_cli`; the Jev backend requires `TYPESAFE_API_KEY` (or a configured `api_key_env`) plus outbound HTTPS, and in-process Laya requires the optional `laya[onnx]` package — the CLI does not install these dependencies. Per-file catalog digests are not an archive checksum, and loading the installed step runs its import-time Python with your privileges.

## Mental Models

- Think of a step as a pure function of `(config, context)`: the engine owns checkpoints and lifecycle transitions; store per-run data in `config`/`context`, never on `self`.
- Use a custom type when new executable behavior is needed; use a `workflow` call when composing existing steps suffices — the boundary is behavior versus composition.
- Treat captured agent output as untrusted data: check `*_truncated`/`timed_out`/`interrupted` before parsing, and keep it out of shell source and gate messages.
- Think of resume as at-least-once delivery: completed occurrences replay, but an uncheckpointed side effect repeats — make external operations idempotent.
- Use `--dev` on an inspected, unpacked archive to install the exact bytes you verified: the direct `--from` installer does not accept or verify an archive digest, the step catalog's `sha256` mapping covers individual files rather than archive bytes, and a later `--from` downloads again.

## Anti-patterns

- **Returning `PENDING`/`RUNNING` from `execute()` expecting the engine to wait**: the engine treats either as completed; return `PAUSED` to stop for a later resume.
- **Relying on `validate()` being called automatically**: execution does not call the validator; re-check configuration in `execute()` and return `FAILED` with diagnostics rather than turning invalid configuration into a successful default.
- **Using `can_resume()` as an authorization or safety gate**: the current engine does not call it as a resume gate.
- **Mutable state on `self`**: a step instance can be called from several threads during concurrent fan-out; keep execution stateless and thread-safe.
- **Placing a `verdict_input` gate inside a fan-out template**: unsupported — fan-out items share workflow inputs while run state can represent only one paused gate; place the gate before the fan-out or after a `fan-in`.
- **Trusting catalog acceptance or submission automation as a code audit**: maintainers validate metadata and package shape; the automation never installs, imports, executes, or reviews submitted Python, and loading an installed step runs import-time code with your privileges.
- **Assuming the installer resolves dependencies or enforces compatibility**: the CLI does not install a custom step's runtime dependencies, and `requires.speckit_version` is advisory, not enforced.
- **Expecting bundle-local steps to install offline**: a bundle's `provides.steps` resolves only through the active step catalogs; bundle-local `steps/<id>/` payloads and relative `provides.steps[].source` overrides are not resolved in this release.
- **Using `--force` blindly**: it stages and validates the replacement before touching the existing installation (validation/staging failures leave the previous package untouched), but if publishing fails after the old directory is removed the installation can be left incomplete — rerun with the original source and `--force`; no automatic rollback is attempted.

## Code Examples

```python
from specify_cli.workflows.base import StepBase, StepContext, StepResult, StepStatus


class GreetingStep(StepBase):
    type_key = "greeting"

    def validate(self, config: dict) -> list[str]:
        errors = super().validate(config)
        if not isinstance(config.get("name"), str) or not config["name"].strip():
            errors.append("'name' must be a non-empty string.")
        return errors

    def execute(self, config: dict, context: StepContext) -> StepResult:
        errors = self.validate(config)
        if errors:
            return StepResult(
                status=StepStatus.FAILED,
                error="; ".join(errors),
            )
        return StepResult(output={"message": f"Hello, {config['name']}!"})
```

- **What it demonstrates**: the custom-step contract — matching `type_key`, `validate()` preserving the base `id` check via `super()`, `execute()` re-validating because the engine does not call the validator, and explicit `StepResult` status/output returns.

## Reference Tables

### Built-in step types

| Type | Purpose |
| --- | --- |
| `command` | Invoke a Spec Kit command (e.g. `speckit.plan`); default when `type` is omitted |
| `prompt` | Send an arbitrary prompt to the AI coding agent |
| `shell` | Execute a shell command and capture output |
| `github` | Add an explicit issue or pull-request label |
| `init` | Bootstrap a project (like `specify init`; runs non-interactively, defaulting to `--ignore-agent-tools`) |
| `slot` | Named workflow slot; skipped when unfilled |
| `gate` | Pause for human approval before continuing |
| `if` | Conditional branching (`then`/`else`) |
| `switch` | Multi-branch dispatch on an expression (`cases`/`default`) |
| `while` | Loop while a condition is true (`max_iterations` bounds it) |
| `do-while` | Execute at least once, then loop on condition |
| `fan-out` | Dispatch a step template for each item in a list |
| `fan-in` | Aggregate results from a fan-out step |
| `workflow` | Call an installed workflow with private inputs and declared outputs |

### StepBase API

| API | Contract |
| --- | --- |
| `StepBase.type_key` | Matches YAML `type`; installed custom steps must also match their package identity |
| `validate(config) -> list[str]` | Validation errors; empty means valid; the base checks for an `id` |
| `execute(config, context) -> StepResult` | Stateless, thread-safe execution |
| `can_resume(state) -> bool` | Base method returning true; not called by the engine as a resume gate |
| `StepResult.status` | `pending`, `running`, `completed`, `failed`, `skipped`, or `paused`; default `completed` |
| `StepResult.output` / `.next_steps` / `.error` | Output mapping (default empty) / nested expansion (default empty) / failure message (otherwise null) |

### Capture and timeout fields (`command`, `prompt`)

| Field | Contract |
| --- | --- |
| `capture` | Literal boolean; `true` captures stdout/stderr instead of streaming; default `false` |
| `capture_max_bytes` | Per-stream limit: positive integer or `-1` (no limit); default `1048576` (1 MiB); requires `capture: true` |
| `timeout` | Seconds before the CLI and its process group (POSIX) / job object (Windows) are killed; `command`: only with `capture: true`, default `600`; `prompt`: always applies, default `300` |

Captured output gains `stdout`, `stderr`, `stdout_truncated`, `stderr_truncated`, `timed_out` (with `exit_code` `-1`), and `interrupted` (with `exit_code` `130`). Bytes past the limit are read and discarded so the CLI is never blocked; output is decoded as UTF-8 (invalid bytes become U+FFFD; a character split by the limit, timeout, or interruption is dropped) with line endings normalized to `\n`. A non-zero exit, timeout, or interruption fails the step but keeps what was captured; the step error is a short summary (for example `Command exited with code 2`), never the captured text. The captured text is the integration CLI's normal text output — not a structured format — and is valid JSON only if the agent printed nothing but JSON.

### Gate verdict input semantics

| Value | Behavior |
| --- | --- |
| Non-empty string matching an option (case-insensitive) | Gate auto-decides; `output.choice` is set to the configured option spelling |
| Non-empty string, no match | Gate fails immediately |
| Non-string | Gate fails immediately |
| Missing or empty | Gate prompts on a TTY; pauses otherwise |

A non-empty `default` is consumed as a verdict on the first run. With `on_reject: retry`, a bound reject verdict is consumed before the gate pauses and the named stored input is reset to `""` (approve, abort, and skip outcomes leave it unchanged) — so a verdict input used with `retry` must accept `""`; if it declares an `enum`, include the empty string.

### `reasoning_effort` / `context_size` dispatch settings

| Integration | `reasoning_effort` | `context_size` |
| --- | --- | --- |
| GitHub Copilot | Yes | Yes |
| Codex CLI | Yes | Yes |
| Claude Code | Yes | No |

Other built-in integrations support neither setting; an unsupported setting fails the step before the CLI runs, naming the setting, its source (step or workflow default), and the integrations that support it — workflow defaults are not exempt. Values are strings of 1–64 letters, digits, `.`, `_`, or `-` starting with a letter or digit (quote numbers and YAML-boolean words such as `on`/`off`/`yes`/`no`; read numbers from `type: string` inputs). Resolution is step value → workflow default → unset; a step value that is missing, `null`, or `""` inherits the default, while an expression resolving to `""`/null unsets the setting for that step without falling back. Resolved values are recorded in `steps.<id>.output.reasoning_effort`/`context_size` (`null` when unset) and re-resolved on resume. Spec Kit versions without this feature ignore these fields, and `requires.speckit_version` does not prevent that — it is advisory.

### Step catalog configuration levels

| Level | Step types |
| --- | --- |
| Environment override | `SPECKIT_STEP_CATALOG_URL` |
| Project | `.specify/step-catalogs.yml` |
| User | `~/.specify/step-catalogs.yml` |
| Default | Official and community step catalogs |

First usable level supplies the whole stack; empty configurations fall through; malformed YAML and invalid URLs/priorities report errors. `url` requires HTTPS (plain HTTP rejected before network access); lower numeric priorities win, first source wins ties; `install_allowed` defaults to `false` in hand-authored configuration. `specify workflow step catalog add <url>` creates install-allowed project entries with priority after existing entries; `catalog remove <index>` cannot remove sources supplied by `SPECKIT_STEP_CATALOG_URL`. Lookups merge all active catalogs in reverse priority order (vet every active source); a failed fetch contributes no entries; if every catalog fails, lookup reports an error. Step catalogs additionally reject duplicate JSON fields and duplicate step IDs in list form. Fetched JSON and freshness metadata are cached for one hour in `.specify/workflows/steps/.cache/`, keyed by URL hash; private downloads use shared opt-in authentication from `~/.specify/auth.json`.

### Step release selection

- `specify workflow step info <id> --versions` lists current and historical releases in the winning catalog; `specify workflow step add <id> --version <v>` selects an exact catalog release, while unqualified `add` installs the advertised current release.
- The requested version never falls back to a lower-priority catalog, discovery-only sources remain non-installable, and `--version` cannot be combined with `--dev` or `--from`. Equivalent PEP 440 spellings such as `v1.0` and `1.0` select the same advertised release; repeated or malformed versions are rejected.
- Keep the current release's `version`, `step_yml_url` (or `url`), `init_url`, and optional files at the top level; an optional `releases` mapping adds historical versions. Each historical release must supply its own step URL and a SHA-256 digest for every downloaded file; `init_url` can be omitted when derived from a `step_yml_url` ending in `step.yml`. To select the current version explicitly, its top-level entry must likewise supply the per-file `sha256` mapping. Release-specific files and requirements are not inherited from the current release, and the downloaded `step.yml` must declare the selected step ID and version. An unqualified legacy catalog install does not require digests or a step version.

### Submission contract highlights

- Versions must be PEP 440-compatible and match the manifest; the release tag must identify that version (optionally with a `v` or scoped prefix, no slashes), with tag characters matching `^[A-Za-z0-9._~+!-]+$`. Epoch versions such as `1!2.0` and local versions such as `2.0+cpu` are supported.
- All catalog file URLs must use `raw.githubusercontent.com` in the submitted repository, pinned to the exact release tag and package directory — no branch URLs, `releases/latest` URLs, or other floating targets. The archive URL path must match `^[A-Za-z0-9._~+!/-]+$`; package-relative file keys and paths within the tag must match `^[A-Za-z0-9._~/-]+$`. Spaces, percent escapes (including `%20`), query strings, fragments, and empty/dot/traversal segments are rejected.
- GitHub-generated `archive/refs/tags/<tag>` archives support `.zip` and `.tar.gz` only; a `.tgz` must be a named `releases/download/<tag>/<asset>.tgz` release asset.
- The per-file SHA-256 mapping's keys must be exactly the files the installer downloads; it detects changed bytes even if a referenced tag is later moved. The direct `--from` archive installer does not accept or verify an archive digest — the submitted Download URL and testing evidence are not an immutable content guarantee.
- Extra-file paths use forward slashes, are relative and non-empty, contain no empty, `.` or `..` segments, and do not case-insensitively alias `step.yml`, `__init__.py`, another file, or a package directory; submission downloads have a 10 MiB per-file limit, and automation rejects case-insensitive aliases of `.git`, `__pycache__`, and `.DS_Store`.
- License must be one exact SPDX license identifier from the official license list, matching the repository license detected at the submitted release tag; an unknown identifier or mismatch fails validation, and inconclusive detection is Blocked for maintainer clarification rather than guessed. Documentation may be any tag-pinned Markdown file (`.md`, case-insensitive) in the repository and must explain installation, configuration, dependencies, outputs, failure behavior, side effects, and example workflow usage.
- Validation outcomes: confirmed submission defects produce `validation-failed` with actionable corrections; environment failures (permissions, unavailable tools, timeouts, transient HTTP failures) are Blocked rather than submission defects; only the guarded conclusion job can apply `validation-passed`, after successful publication of the draft catalog PR. New versions preserve existing catalog release history; same-version metadata repairs must be identified explicitly and cannot replace file URLs or digests — publish a new version when package content changes.

### State and configuration locations

| Component | Location | Format |
| --- | --- | --- |
| Custom steps | `.specify/workflows/steps/{id}/` | Package |
| Step registry | `.specify/workflows/steps/step-registry.json` | JSON |
| Step catalog cache | `.specify/workflows/steps/.cache/*.json` | JSON |
| Project step catalogs | `.specify/step-catalogs.yml` | YAML |
| User step catalogs | `~/.specify/step-catalogs.yml` | YAML |

## Worked Example

**Scenario**: capture an agent verdict safely and branch on it, walked end to end.

1. Capture the verdict with failure tolerance:
   ```yaml
   - id: verdict
     type: prompt
     prompt: "Reply with exactly READY or BLOCKED"
     capture: true
     timeout: 120
     continue_on_error: true
   ```
   Nothing prints while the step runs; the CLI's text is retained in the step result instead of streamed.

2. Use the captured text only when it is complete:
   ```yaml
   - id: branch
     type: if
     condition: "{{ steps.verdict.output.exit_code == 0 and not steps.verdict.output.stdout_truncated }}"
     then:
       - id: plan
         command: speckit.plan
   ```

3. Handle the timeout path explicitly:
   ```yaml
   - id: on-timeout
     type: if
     condition: "{{ steps.verdict.output.timed_out }}"
     then:
       - id: review
         type: gate
         message: "The verdict step timed out. Approve to continue without it."
   ```

Walkthrough: on success, `exit_code == 0` and `stdout_truncated` is `false`, so the `branch` condition holds and `plan` runs. If the CLI is killed at the 120-second timeout, `timed_out` is `true` and `exit_code` is `-1`; the step returns a failure, but `continue_on_error: true` records the result and continues (without the flag, the failed step would stop the run and later steps could not inspect it), the `on-timeout` branch fires, and the gate pauses for a human verdict. Because `and` short-circuits and returns booleans, the guard in step 2 evaluates the truncation flag only when the exit code is zero. Throughout, the captured text stays in plain text in `state.json` — untrusted and unredacted — so it is branched on with `if`/`switch` against fixed conditions rather than interpolated into a `shell` `run` field.

Why it works: capture separates "run the agent" from "consume its output", the completeness flags make partial output explicit, and `continue_on_error` turns an expected failure into data a downstream step can branch on.

## Key Takeaways

1. Select behavior with `type:` (omitting it selects `command`); the engine owns sequencing, checkpoints, and resume — steps never manage lifecycle transitions or edit private execution state.
2. Implement custom types as one package per `type_key`, with identity matching across `step.yml`, the CLI/catalog ID, and `StepBase.type_key`; validate configuration in both `validate()` and `execute()`.
3. Return explicit `StepStatus` values — `PAUSED` to stop, `FAILED` with `error=` and diagnostics in `output` so `continue_on_error` can apply; never return `PENDING`/`RUNNING` expecting a wait, and never use `can_resume()` as a safety gate.
4. Keep steps stateless and thread-safe, and design side effects for at-least-once resume.
5. Capture agent output deliberately: `capture: true` with sized `capture_max_bytes` and `timeout`, guard on truncation/timeout/interruption flags before parsing, and treat the text as untrusted, plain-text-persisted data.
6. Bind gates to declared `verdict_input`s for non-interactive runs; with `on_reject: retry` the input is reset to `""`, so any `enum` must include the empty string.
7. Vet step packages before installation — loading executes import-time Python with your privileges; catalogs and submission automation check metadata, not code; install verified bytes via `--dev` when a digest matters, and publish with tag-pinned file URLs, per-file SHA-256 digests, and an exact SPDX license.

## Connects To

- **Ch 15**: workflows — the YAML definitions and engine semantics (execution model, expressions, overlays, resume) that step types plug into.
- **Ch 13**: extensions — custom step packages and workflow functions are Spec Kit's executable extension mechanisms.
- **Ch 11**: catalogs/trust/community — step catalogs, the discovery-only community catalog, and the submission trust model.
- **Ch 12**: integrations — `command`/`prompt` steps dispatch through integration CLIs; `reasoning_effort`/`context_size` support is per-integration.
- **Ch 17**: bundles — bundle-provided steps resolve only through active step catalogs in this release.
- **PEP 440**: catalog release versioning — equivalent spellings (`v1.0` ≡ `1.0`) select the same advertised release; epoch (`1!2.0`) and local (`2.0+cpu`) versions are supported for submissions.
- **SPDX**: submission licenses must be one exact identifier from the official license list, matching the repository license detected at the submitted release tag.
- **Python concurrency**: the stateless/thread-safe contract exists because fan-out can call one step instance (and evaluate expression filters) from several threads concurrently.

<!-- Sources: workflow-steps/overview.md, workflow-steps/cli.md, workflow-steps/developing.md, workflow-steps/api.md, workflow-steps/decision.md, workflow-steps/types.md, workflow-steps/catalogs.md, workflow-steps/publishing.md -->
