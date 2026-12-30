# Components — aletheia

<!-- tags: components, modules -->

## `src/aletheia_mcp/main.py` — CLI entry point

- cyclopts `App` named `aletheia`; console script
  `aletheia = aletheia_mcp.main:app`.
- `serve` runs the review web server in the foreground
  (`web/server.run_forever`); it is both a named command (the launcher
  spawns `python -m aletheia_mcp.main serve`) and the default for bare
  `aletheia` (`app.default_command`).
- The server-stack imports (`settings`, `web.server` → uvicorn,
  Starlette, pydantic) live inside `serve()`, not at module level, so
  every `aletheia hook-*` invocation loads none of them (D9; enforced
  by `test_hook_commands_import_no_server_stack`).
- `hook-record`, `hook-notify`, `hook-review`, `hook-context` delegate
  to the hook modules (stdin payload in, JSON on stdout, exit 0).
- `plugin [directory]` copies the bundled plugin into the project's
  `.vibe/plugins/aletheia/` via `plugin_install.install_plugin`; a
  foreign same-named directory is refused with a one-line stderr
  message and exit 1.

## `src/aletheia_mcp/hooks/` — lean hook entry points

Standard library only; imported lazily by the CLI commands.

- `payload.py` — `read_payload` (stdin JSON), `root_session_id`
  (`parent_session_id` or `session_id`), `session_id`, `working_dir`,
  `tool_input`, `edited_path` (`file_path`/`path`/`filename`),
  `resolved_edited_path` (absolute, symlink-resolved, relative to the
  hook's `cwd` — the recorder and the cleanup hook must send the same
  spelling).
- `http.py` — `request_json(base_url, path, method, body, *,
  ok_statuses=())`: one urllib call, 10 s timeout, `dict` or `None`
  on any failure; a status listed in `ok_statuses` returns its JSON
  error body instead (a reached-server answer, not a failure).
- `launcher.py` — `is_healthy(base_url)` (`GET /api/health`);
  `server_url()` reads the port file, health-checks, and on failure
  takes `flock` on `~/.aletheia_port.lock`, re-checks, spawns
  `python -m aletheia_mcp.main serve` detached
  (`start_new_session=True`, stdio to `/dev/null`), and polls health
  (5 s bound — review is a side-channel and must not stall an edit).
  Windows is refused; every failure returns `None`
  (fail-open).
- `record.py` — `pre_tool`: refuse out-of-tree paths with a stderr
  note (never a deny), else `POST /api/baseline/files` with
  `{"paths": [resolved], "root": trusted}`.
- `notify.py` — `post_tool`: on failure `DELETE /api/baseline/files`
  (phantom cleanup, 404-tolerant: an entry that was never recorded is
  the desired end state, not a failure); else `POST /api/notify` and
  print `{"system_message": "Aletheia: review ... <url>"}` only when
  the server says `notify: true`.
- `review.py` — `post_agent`: `POST /api/rejections/take`; when
  non-empty, print `{"decision": "deny", "reason": ...}` — the reason
  lists the rejected files, the on-disk rollback, the review URL, and
  the "earlier turn" phrasing (it is injected as a user message and
  may be the only injection).
- `session.py` — `session_start`: prints one static
  `hook_specific_output.additional_context` line; no HTTP call.

## `src/aletheia_mcp/ports.py` — the machine-wide port file

`port_file()` (`ALETHEIA_PORT_FILE` or `~/.aletheia_port`),
`lock_file()` (never deleted), `read_port` (int or `None`, garbage
rejected), `write_port` (atomic replace), `base_url`, `review_url`.
Stdlib only — imported by both the hooks and the server.

## `src/aletheia_mcp/review/service.py` — `ReviewService`

The seam between hooks/HTTP and the review core; never imports
transport code and never starts the server (callers derive URLs).
One process-wide instance via `get_service()` / `set_service()`.
Holds `dict[str, SessionReview]` keyed by root session id; a
`SessionReview` is a `BaselineStore`, a lock, the `notified` flag,
and `pending_rejections`. Methods: `record_baseline(session, paths,
root)` (containment re-checked), `get_change_status`, `remove_from_baseline`,
`rollback_to_baseline` (prechecks before disk; records pending
rejections only for files actually rolled back), `write_file_content`
(GUI save-edit), `review_payload`, `should_notify` (true once per turn
and only when the store is non-empty), `take_rejections` (pops; resets
the notify flag — the turn boundary), `baseline` (introspection).
Ended sessions are pruned past `MAX_IDLE_SESSIONS = 64`.

## `src/aletheia_mcp/review/` — core modules

- `baselines.py` — `Baseline` frozen dataclass (`content: str | None`;
  `None` = creation marker), `read_text_or_none` (UTF-8 only;
  directories/non-UTF-8 raise `UnsupportedFileError`),
  `BaselineStore` (thread-safe `dict[Path, Baseline]`; record/get/
  remove/paths/len/clear).
- `diffs.py` — `unified_diff` with `<created>`/`<deleted>` edge
  markers, `has_text_change` (boolean drift for status payloads).
- `disk.py` — the only module that writes or deletes files; atomic
  `write_text` (temp file + `os.replace`), `delete`; parent
  directories are never created.
- `roots.py` — `git_root` (via `git rev-parse --show-toplevel`),
  `trusted_root` (git root or the working directory), `contains`
  (post-resolution containment check).

## `src/aletheia_mcp/web/` — the review server

- `server.py` — `run_forever(settings)`: uvicorn on `settings.host`,
  port 0; a `Server` subclass publishes the bound port via
  `ports.write_port` right after startup; serves until killed;
  `ServerStartError` on bind failure. The port file is never deleted.
- `app.py` — routes: `GET /` (redirect to `/review`), `GET /review`
  (the committed bundle or an HTML fallback), the session-scoped API
  (see `interfaces.md`), static `/assets`. `LoopbackGuard` middleware
  on every POST/DELETE under `/api/`. Errors map by domain type
  (`NotInBaselineError`→404, `InvalidDecisionError`→400,
  `OutsideTrustedRootError`→400, disk→500) as `{"error": str}`.

## `src/aletheia_mcp/plugin/` and `plugin_install.py` — the plugin

- `plugin/plugin.json` — Agent Plugins 1.0 manifest (`$schema` exact,
  name `aletheia`, `ai.mistral.vibe` extension with `schemaVersion: 1`).
- `plugin/ai.mistral.vibe/hooks.toml` — the four hooks, each
  `command = "uvx --from epinoia-aletheia aletheia <hook>"` (bare PATH
  executable; plugin paths must stay inside the plugin), all non-strict.
- `plugin_install.py` — `install_plugin(directory)` copies the bundle
  to the git root's `.vibe/plugins/aletheia/` (wholesale replace on
  upgrade); refuses a foreign same-named directory.

## `webui/` — the review GUI (sources)

Vite + React 18 + TypeScript; CodeMirror 6 merge view for the
side-by-side diff.

- `src/App.tsx` — page shell: reads the `session` query parameter and
  passes it to every API call; file list with kind/unchanged badges;
  per-file Approve/Reject/Save edit; "Approve all" and "Reject
  changed" (only drifted files — phantom entries can never be swept
  into a rollback); unchanged entries get an inline explanation and no
  reject; polling refresh preserves unsaved drafts.
- `src/DiffPane.tsx` — the CodeMirror merge-view pane; `onEdit`
  reports drafts.
- `src/api.ts` — typed client; every call is scoped with
  `?session=<root>`.
- Built output is committed into `src/aletheia_mcp/webui/dist`
  (license sidecars from `webui/dist-sidecar/`).

## `tests/`

- `tests/conftest.py` — `service` fixture: fresh `ReviewService` per
  test rooted at `tmp_path` via `set_service`; `SESSION` constant.
- `tests/unit/` — baselines, diffs, disk, service (session keying,
  notify-once, rejection pop, pruning), web API (session scoping,
  guard, notify, rejection take), launcher + port file (fake health
  server, flock exclusivity, fail-open), payload parsing, plugin
  manifest/installer/CLI, main.
- `tests/integration/server_utils.py` — spawns the real
  `aletheia serve` subprocess (isolated `ALETHEIA_PORT_FILE`),
  shared as a conftest fixture.
- `tests/integration/test_e2e.py` — the full HTTP loop: record, live
  drift, notify, edit+approve, reject, rejection take.
- `tests/integration/test_hooks.py` — the four hooks end-to-end:
  record→reject→deny feedback, subagent root-session sharing,
  out-of-tree refusal, fail-open without a server, notify debounce,
  phantom cleanup, context injection.

## `.agents/planning/` — PDD artifacts

`hook_native/` (this change: rough idea, honing, research, design,
implementation plan with per-step review records) and `aletheia/`
(the original MCP-era project, kept as history). Governed by the
repo-root PDD skill; see `CONTRIBUTING.md`.
