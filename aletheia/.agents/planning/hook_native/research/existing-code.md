# Research: the existing Aletheia code and what survives

Source: the `aletheia/` tree at the PR head (`43e1cfe`), read in full.
Verified facts, per module.

## What exists today (MCP era)

Verdicts per module (D-numbers refer to the decisions in the rough
idea):

- `main.py` (CLI: default runs the MCP stdio server; `setup` mutates
  the Vibe config): rewritten as `serve`, hook and plugin commands;
  `setup` is deleted (D8).
- `settings.py` (`ALETHEIA_HOST`, default 127.0.0.1): kept as-is.
- `setup.py` (config.toml/AGENTS.md mutation, legacy reminder hook,
  `git_root`): deleted; `git_root` moves to the review core.
- `server/` (FastMCP stdio server and the five tools): deleted
  entirely (D5).
- `review/baselines.py`, `review/diffs.py`, `review/disk.py`: kept
  unchanged; the store, the live-diff helpers and the atomic disk
  effects are exactly what the hook flow needs.
- `review/editing.py`: `trusted_root` and `contains` move to a new
  `review/roots.py` and are enforced in the recorder hook (D10); the
  edit operations are deleted (the built-in tool performs edits).
- `review/service.py` (process-wide singleton over one store):
  reworked to be keyed by root session id (D6); `edit_file` goes away.
- `web/app.py` (Starlette routes, `LoopbackGuard`): kept; adds
  `session` scoping plus health, notify and rejection endpoints.
- `web/server.py` (in-process daemon thread, port 0): rewritten as a
  standalone `aletheia serve` process that writes `~/.aletheia_port`.
- `webui/` (React GUI, committed dist): reads the `session` query
  parameter, passes it on every API call, and treats unchanged
  entries as ignorable (D3); then rebuilt.
- `errors.py`: kept; `EditFailedError` is deleted as unused.

## Tests at head (122 passing, `uv run python -m pytest`)

`test_setup.py` (config merging), `test_review_tools.py` (MCP tools)
and `test_editing.py` (apply_edit) are deleted with their modules.
`test_baselines`, `test_disk`, `test_diffs`, `test_service`,
`test_web_api`, `test_main`, `test_settings` and the integration e2e
are adapted: service and web tests gain session scoping, rejection and
notify coverage; new suites cover the hooks, the launcher, and the
plugin manifest.

One discovery: `setup.py` uses the Python 3.14 form
`except CalledProcessError, TimeoutExpired, OSError:` — legal since
[PEP 758](https://peps.python.org/pep-0758/) (unparenthesized exception
tuples), a syntax error on older interpreters. Irrelevant after the
rewrite; noted so nobody "fixes" the current file on an older Python.

## Packaging facts

- Distribution `epinoia-aletheia`, console script `aletheia`, Python
  `>=3.14,<3.15`, hatchling wheel of `src/aletheia_mcp` with the committed
  `webui/dist` (so `uvx` ships the GUI). `fastmcp` (and `cyclopts` stays for
  the CLI) are the heavy deps; after D5/D9, `fastmcp` leaves `dependencies`
  entirely and the hook entry points import stdlib only.
- `tomlkit` existed only for `setup.py`'s merge-safe config edits — it
  leaves the dependencies too.
- The repo root `Makefile` has no PyPI target today; `DEVELOPER_GUIDE.md`
  documents aletheia testing but not publishing (scope additions add
  both).

## Reuse, not reinvention

- The phantom-cleanup rule D3 is the current `_write_with_baseline`
  cleanup invariant ("a never-changed file never appears under review"),
  moved from the write path to the `post_tool` hook.
- The trusted-root check D10 is the current `editing.contains` +
  `trusted_root`, kept verbatim in the recorder hook.
- The GUI's live-diff model already recomputes drift on every poll, so
  "unchanged-since-baseline is ignorable" is a UI-policy tweak, not a
  protocol change.
- The rollback-on-reject flow already restores disk and drops the entry;
  D11 only adds "record a pending rejection for the session" beside it.
