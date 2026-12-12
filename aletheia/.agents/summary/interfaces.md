# Interfaces — aletheia

<!-- tags: interfaces, api, protocol -->

Aletheia exposes four external interfaces: the Vibe plugin and its
hooks (the host), the HTTP JSON API + GUI page (browser and hooks), the
CLI, and the machine-wide port file. All review operations return
compact JSON objects.

## 1. The Vibe plugin (project plugin)

<!-- tags: plugin, hooks -->

Installed by `aletheia plugin` into
`<git-root>/.vibe/plugins/aletheia/`; load it by committing the
directory (Vibe loads project plugins only in trusted folders). The
manifest is Agent Plugins 1.0; the hooks live in
`ai.mistral.vibe/hooks.toml` and are prefixed `aletheia:` in `/hooks`.

Every hook receives `session_id`, `parent_session_id`,
`transcript_path`, `cwd`, `hook_event_name` on stdin and answers with
JSON on stdout, exit 0. All hooks are non-strict and fail open.

| Hook | Vibe event | Match | Response |
| --- | --- | --- | --- |
| `hook-record` | `pre_tool` | `re:edit\|write_file` | none (records; stderr note for out-of-tree) |
| `hook-notify` | `post_tool` | `re:edit\|write_file` | `system_message` with the review URL (once per turn) |
| `hook-review` | `post_agent` | — | `{"decision": "deny", "reason": ...}` when rejections pend |
| `hook-context` | `session_start` | — | `{"hook_specific_output": {"additional_context": ...}}` |

The **root session id** (`parent_session_id` or `session_id`) scopes
every stateful call: the parent agent and its subagents share one
review; concurrent sessions are isolated.

## 2. HTTP API + review page (loopback)

<!-- tags: http, api -->

One machine-wide server, found via the port file; every stateful
route requires `?session=<root session id>`. The GUI page is
`/review?session=<root>`.

| Method & path | Body | Effect / response |
| --- | --- | --- |
| `GET /api/health` | — | `{"status": "ok"}` (no session; liveness for the port file) |
| `GET /api/review?session=S` | — | `{"url", "files": [{path, kind, changed, baseline, current, diff}]}` |
| `POST /api/baseline/files?session=S` | `{"paths": [...], "root": str}` | record → `{"url", "recorded", "marked_for_creation"}` |
| `DELETE /api/baseline/files?session=S` | `{"paths": [...]}` | approve/cleanup → `{"removed", "files_in_baseline"}` |
| `POST /api/rollback?session=S` | `{"paths": [...]}` | reject: restore on disk + queue feedback → `{"rolled_back", "files_in_baseline"}` |
| `POST /api/content?session=S` | `{"path", "content"}` | GUI save-edit (baseline files only) → `{"path", "written": true}` |
| `POST /api/notify?session=S` | `{}` | `{"notify": bool, "url"}` — true once per turn, only with files under review |
| `POST /api/rejections/take?session=S` | `{}` | `{"rejections": [...], "url"}` — pops, ends the turn |

`GET /` redirects to `/review`; `GET /assets/*` serves the GUI bundle.
The rejection take is a POST on purpose: it mutates the agent's
feedback channel and must sit behind the guard.

Guard (`LoopbackGuard`): every `/api/` request must carry a loopback
`Host` (DNS-rebinding defense), and every POST/DELETE must additionally
carry `Content-Type: application/json` and, when Origin/Referer is
present, a loopback host — otherwise 403. Errors return `{"error": str}` with
status 400 (`InvalidDecisionError`, `OutsideTrustedRootError`), 404
(`NotInBaselineError`), 500 (disk/server).

## 3. CLI

<!-- tags: cli -->

- `aletheia` / `aletheia serve` — run the review server in the
  foreground (used by the launcher; the normal path is the lazy
  daemon).
- `aletheia hook-record | hook-notify | hook-review | hook-context` —
  the four hook entry points.
- `aletheia plugin [directory]` — copy the bundled plugin into the
  project's `.vibe/plugins/aletheia/` (git root of `directory`;
  idempotent; refuses foreign same-named directories).
- `aletheia --version` / `--help` via cyclopts.

## 4. The port file

<!-- tags: port-file, launcher -->

`~/.aletheia_port` (`ALETHEIA_PORT_FILE` overrides) holds the server's
port, written atomically by the server after binding. Readers must
health-check `GET /api/health` before use; a dead entry is repaired by
the launcher under `flock` on `~/.aletheia_port.lock`. The file is
never trusted and never deleted on shutdown.

## 5. Configuration

<!-- tags: config, env -->

| Env var | Default | Meaning |
| --- | --- | --- |
| `ALETHEIA_HOST` | `127.0.0.1` | Bind host of the review server |
| `ALETHEIA_PORT_FILE` | `~/.aletheia_port` | Where the port is published |

No port setting exists: the server binds port 0 and publishes the
OS-assigned port through the port file.
