# Research: the spec-kit workflow engine

Sources: the spec-kit documentation
(<https://github.github.io/spec-kit/>, workflows overview, developing,
expressions, workflow steps) and the engine source at
`github/spec-kit@main` (`src/specify_cli/workflows/`, verified directly).

## Workflow model

A workflow is a YAML file: `schema_version`, a `workflow` block (id, name,
version, description), optional `requires` (advisory only: `speckit_version`
and `integrations`; `requires.permissions` is rejected because no runtime
gate exists), `inputs` (typed, with defaults, prompts, enums), and `steps`.
Every run gets an id and persists state under
`.specify/workflows/runs/<run_id>/`; completed steps are replayed into the
expression context without re-execution. Resume is at-least-once: a side
effect interrupted before its completion checkpoint may repeat.

## Step types used by this skill

- `prompt`: sends an inline prompt to an integration CLI; per-step
  `integration:`, `model:`, `capture:`, `capture_max_bytes:`, `timeout:`
  (always applies to prompt steps; default 300 seconds, so coding steps need
  an explicit large value). `capture: true` retains stdout/stderr in the
  step result instead of streaming, adding `stdout`, `stderr`,
  `stdout_truncated`, `stderr_truncated`, `timed_out`, and `interrupted`.
- `shell`: runs `run` through the platform shell; `strict: true` rejects
  `{{` markers in `run` (validation and pre-execution), `env:` binds dynamic
  values without shell interpolation, `output_format: json` parses stdout
  into typed `output.data`. Shell steps receive `SPECKIT_WORKFLOW_DIR`.
- `if`: `condition` / `then` / `else` step lists; conditions must be a single
  complete `{{ }}` block (text around it is string-coerced truthiness and is
  rejected by validation).
- `do-while`: runs the body at least once, re-evaluates `condition` after
  each iteration; `max_iterations` is an optional literal integer safety cap
  (default 10; expressions are rejected: `isinstance(int)` check in the
  validator). Nested control flow is executed by the same generic step
  machinery (`execute_step` recurses through `run_children`), so a loop body
  can contain another `do-while`.
- `gate`: pauses for a human verdict; `verdict_input` names an input that
  can decide it headless (`specify workflow resume <id> --input
  <input>=approve`); `on_reject: abort` halts the run.

## Expression language

`{{ ... }}` blocks resolve `inputs.*`, `steps.<id>.output.*`, `context.*`
(`run_id`, `workflow_dir`), with filters `default`, `join`, `contains`,
`map`, `from_json`, `to_json`, `upper`, `lower`, `split`, `length`. Filters
cannot be operands of operators without parentheses: write
`{{ (x | length) > 0 }}`. Comparisons apply numeric-string coercion when
both operands are numbers or numeric strings, so a JSON round number
compares against a string input. Interpolation is plain string substitution
with no shell escaping: untrusted values must stay out of `run` fields, and
`strict: true` plus `env:` bindings is the safe pattern. Captured agent
output is untrusted plain text persisted unredacted in run state: capture
only verdict-class steps, and guard `stdout_truncated`/`timed_out` before
branching on the text.

## Integrations

Both `vibe` and `opencode` are official, multi-install-safe integration
keys. Workflow dispatch: `vibe -p <prompt>` (the adapter ignores the
workflow `model` setting; select the model via Vibe's `active_model` or
`VIBE_ACTIVE_MODEL`) and `opencode run` (forwards a configured model with
`-m`; slash-prefixed prompts become `--command`). The opencode glob tool
misses hidden `.specify/**` paths unless the root `.ignore` re-includes
them: install with
`--integration-options="--configure-ignore-file"`.

## Commands that act on the current project

`specify integration install` and `specify workflow add <path> --dev`
resolve the project from the current directory (no `--project` flag exists;
`cli._require_specify_project()`), so image-build steps must `cd` into the
template project first. A local workflow package is a directory containing
`workflow.yml`; `workflow add --dev` validates it and installs it under the
project's `.specify/workflows/`.

## Validation performed during this project

`WorkflowDefinition.from_string` + `validate_workflow` (run against
`github/spec-kit@main`) accepts this skill's `workflow/workflow.yml` with
zero errors, including the nested `do-while` structure, the gate verdict
binding, and the literal `max_iterations` values.
