# Detailed design: hook-native Aletheia

## Overview

Aletheia today is an MCP server that *replaces* the host agent's built-in
`edit` and `write_file` tools with its own baseline-aware `edit` tool.
This design removes the replacement: the host keeps its native editing
primitives, and review becomes an asynchronous side-channel built on the
Vibe Code CLI's hook and plugin system.

The result is a large net deletion. The MCP layer (the FastMCP server,
the five tools, the `edit` tool's edit engine, and the `aletheia setup`
config mutation) disappears. What remains and what is new:

- A `pre_tool` hook records the pre-edit content of every file the
  built-in `edit`/`write_file` tools are about to change.
- A `post_tool` hook cleans up baselines for failed edits and tells the
  user (once per turn) where to review the changes.
- A `post_agent` hook denies the agent's turn when the user rejected
  files in the review GUI, injecting the rejection details as the retry
  message.
- A `session_start` hook injects one line of model-facing context.
- A lazily launched, daemonized loopback web server (the existing React
  review GUI plus a small REST extension) serves all sessions on one
  machine, keyed by root session id.
- Everything ships as a Vibe project plugin, installed by copying one
  directory into the project's `.vibe/plugins/`.

## Detailed requirements

Consolidated from the accepted proposal (decisions D1–D12):

1. **Built-ins untouched.** Vibe's `edit` and `write_file` tools stay
   enabled. Nothing is written to `config.toml`, `disabled_tools`, or
   `AGENTS.md` (D8).
2. **No MCP server.** The agent has no Aletheia tool. The web UI + REST
   server remain, launched lazily and daemonized on first use (D1–D5).
3. **Daemonized lazy launch.** Vibe kills background processes a hook
   leaves behind, so the server detaches with `setsid` (Linux) or the
   `perl -MPOSIX` setsid one-liner (macOS) (D1).
4. **One global, health-checked port file.** `~/.aletheia_port`, written
   by the server, never trusted: every hook health-checks
   `GET /api/health`; a dead server means take `flock` on
   `~/.aletheia_port.lock`, re-check, relaunch, rewrite (D2, D7).
5. **Root-session-keyed baselines.** Baselines are keyed by the root
   session id (`parent_session_id` or `session_id`), passed as a query
   parameter, so parent, subagents and concurrent sessions share or
   isolate correctly (D6).
6. **Phantom cleanup, not prevention.** `post_tool` removes the
   just-recorded entry when the tool failed; approval-prompt denials
   leave no hook signal, so the GUI treats unchanged-since-baseline
   entries as ignorable rather than offering a pointless reject (D3).
7. **URL once per turn.** The review URL is shown to the user once per
   turn, not per edit; model-facing context is injected once by the
   `session_start` hook (D4).
8. **Rejection feedback by `post_agent` deny.** A GUI rejection reaches
   the agent within one turn as a retry turn whose reason lists the
   rejected files, the on-disk rollback, and the review URL, phrased as
   review feedback from an earlier turn (D11).
9. **Lean, fail-open hooks.** Hook entry points parse stdin, make one
   stdlib HTTP request, and exit; they never import uvicorn/FastMCP,
   which leave the runtime dependencies entirely (D9). A failing hook
   warns; it never blocks an edit.
10. **Trusted-root containment in the recorder.** Out-of-tree paths are
    refused before recording, enforced in the hook and re-checked by the
    server (D10).
11. **Project plugin via `uvx`.** Install = copy the plugin into the
    project's `.vibe/plugins/aletheia/` (trusted folders only, matching
    the trust model); hook commands are
    `uvx --from epinoia-aletheia aletheia <hook>`, no absolute paths
    (D8, D12).
12. **Release path.** A `publish` target in the repo-root `Makefile`
    builds and uploads the wheel to PyPI; the developer guide documents
    it (scope additions).
13. **Documentation regenerated.** After the code changes, the
    codebase-summary skill regenerates the aletheia knowledge base to
    match the post-change tree (acceptance criteria).

## Architecture overview

```mermaid
flowchart TB
    subgraph V["Vibe CLI session (trusted project)"]
        B["Built-in edit / write_file"]
        H1["pre_tool hook: record"]
        H2["post_tool hook: notify"]
        H3["post_agent hook: rejection"]
        H4["session_start hook: context"]
    end
    subgraph P["Plugin: .vibe/plugins/aletheia/"]
        M["plugin.json + hooks.toml"]
    end
    subgraph S["aletheia serve (daemon, loopback)"]
        A["Starlette app"]
        C["Session-scoped review core"]
        G["React review GUI (dist)"]
    end
    F["~/.aletheia_port (cache) + flock"]
    U["User browser"]
    M -->|"uvx --from epinoia-aletheia"| H1
    M --> H2
    M --> H3
    M --> H4
    B --> H1
    B --> H2
    H1 -->|"POST /api/baseline/files?session=root"| A
    H2 -->|"DELETE on failure, POST /api/notify"| A
    H3 -->|"POST /api/rejections/take?session=root"| A
    A --> C
    A --> G
    H1 -.->|"health check, relaunch"| F
    H2 -.-> F
    H3 -.-> F
    U -->|"/review?session=root"| G
    G -->|"approve / edit / reject"| A
```

The hooks are thin, stdlib-only processes. The server is the only
heavyweight process, one per machine, holding every session's baselines
in memory.

## Components and interfaces

### Plugin manifest (`aletheia` project plugin)

`plugin.json`:

```json
{
  "$schema": "https://agent-plugins.org/schemas/1.0.0/plugin.schema.json",
  "name": "aletheia",
  "version": "0.2.0",
  "description": "Asynchronous change review for Vibe.",
  "license": "MIT",
  "extensions": { "ai.mistral.vibe": { "schemaVersion": 1 } }
}
```

`ai.mistral.vibe/hooks.toml` declares four hooks; each command is a bare
`uvx` invocation (plugin paths must stay inside the plugin, and a bare
executable needs no absolute path):

```toml
[[hooks]]
name = "record-baseline"
type = "pre_tool"
match = "re:edit|write_file"
command = "uvx --from epinoia-aletheia aletheia hook-record"

[[hooks]]
name = "notify-review"
type = "post_tool"
match = "re:edit|write_file"
command = "uvx --from epinoia-aletheia aletheia hook-notify"

[[hooks]]
name = "review-feedback"
type = "post_agent"
command = "uvx --from epinoia-aletheia aletheia hook-review"

[[hooks]]
name = "session-context"
type = "session_start"
command = "uvx --from epinoia-aletheia aletheia hook-context"
```

All hooks leave `strict` at its default `false`: a broken review
side-channel must never block an edit.

The plugin directory ships inside the wheel (`aletheia_mcp/plugin/`),
and `aletheia plugin [directory]` copies it into
`<git-root-or-directory>/.vibe/plugins/aletheia/`, refusing to overwrite
a foreign plugin with the same name. That copy step replaces all of the
old `aletheia setup`.

### Hook entry points (`aletheia_mcp/hooks/`)

Stdlib-only modules (`json`, `sys`, `urllib.request`, `fcntl`, `os`).
They never import Starlette, uvicorn, or pydantic.

- `payload.py` — reads stdin JSON; `root_session_id(payload)` returns
  `parent_session_id or session_id`; `edited_path(tool_input)` extracts
  `file_path` (falling back to `path`/`filename`) as a string.
- `launcher.py` — server discovery and launch:
  `server_url()` reads `~/.aletheia_port`; when absent or the
  `GET /api/health` check fails, take `flock(LOCK_EX)` on
  `~/.aletheia_port.lock`, re-check health (another hook may have won
  the race), and otherwise spawn the daemon:
  `setsid <python> -m aletheia_mcp.serve &` on Linux,
  `perl -MPOSIX -e 'POSIX::setsid(); exec @ARGV' <python> -m
  aletheia_mcp.serve &` on macOS, then poll health up to a timeout and
  return the base URL. A `~/.aletheia_port` whose server is dead is
  overwritten by the winner. Windows is refused with a clear stderr
  message (fail-open).
- `record.py` (`hook-record`, `pre_tool`) — resolves the edited path
  against `cwd`, computes the trusted root (`git rev-parse
  --show-toplevel` of `cwd`, falling back to `cwd`), refuses paths
  outside it (stderr note, exit 0 — never block the edit), then
  `POST /api/baseline/files?session=<root>` with
  `{"paths": [path], "root": <trusted root>}`.
- `notify.py` (`hook-notify`, `post_tool`) — on `tool_status ==
  "failure"`, `DELETE /api/baseline/files?session=<root>` with the same
  path (phantom cleanup). On success, `POST /api/notify?session=<root>`;
  the server answers `{"notify": true|false, "url": ...}`, and the hook
  prints `system_message` with the URL only when `notify` is true.
- `review.py` (`hook-review`, `post_agent`) —
  `POST /api/rejections/take?session=<root>`; the response pops pending
  rejections and resets the notify flag (turn boundary). When
  non-empty, print `{"decision": "deny", "reason": ...}`; the reason
  lists the rejected files, states they were rolled back on disk, gives
  the review URL, and says the rejection came from an earlier turn's
  review.
- `session.py` (`hook-context`, `session_start`) — prints
  `{"hook_specific_output": {"additional_context": ...}}` with one
  static line: edits are tracked for review, failed edits are cleaned
  up automatically, and the user reviews changes at the URL shown once
  per turn. No HTTP call.

### Review core (`aletheia_mcp/review/`)

- `roots.py` — `git_root(directory)` (moved from the deleted setup
  module) and `contains(root, path)` (moved from the deleted edit
  engine).
- `baselines.py`, `diffs.py`, `disk.py` — unchanged.
- `service.py` — `ReviewService` becomes a machine-wide dispatcher:
  - `sessions: dict[str, Session]` keyed by root session id, where
    `Session` holds a `BaselineStore`, the trusted root recorded with
    the first baseline, a `notified` flag, and `pending_rejections:
    list[str]`. A session is created on first record and never expires
    (the server process is the session store; restart = review reset,
    same as today).
  - `record(session_id, paths, root)` — containment check server-side
    (defense in depth), then snapshot.
  - `remove(session_id, paths)`, `rollback(session_id, paths)` —
    approve/reject per session; `rollback` appends the paths to
    `pending_rejections`.
  - `should_notify(session_id)` — returns the URL and flips
    `notified` (once per turn), but only when the session's store
    is non-empty: a record that never created a baseline (out-of-tree
    path, unsupported file) must not produce a URL to an empty page.
  - `end_turn(session_id)` — clears `notified` (called by the
    rejections endpoint).
  - `pending_rejections(session_id)` — pops the list.
  - `review_payload(session_id)`, `change_status(session_id)`,
    `write_file_content(...)` — as today, scoped.

### Web server (`aletheia_mcp/web/`)

- `app.py` — existing routes, all taking `?session=<root>`; the GUI
  page stays at `/review?session=<root>`. New routes:
  - `GET /api/health` → `{"status": "ok"}` (no session).
  - `POST /api/notify?session=` → `{"notify": bool, "url": str}`.
  - `POST /api/rejections/take?session=` →
    `{"rejections": [...], "url": str}`, pops the pending list and
    ends the turn (clears the notify flag). A POST (JSON content type)
    rather than a GET, so the pop sits behind `LoopbackGuard` and no
    cross-origin page can silently consume the agent's feedback.
  `LoopbackGuard` keeps protecting every mutating route.
- `server.py` — `run_forever(settings)`: build the app, bind uvicorn to
  `settings.host` port 0, discover the bound port from the listening
  socket, write `~/.aletheia_port` (atomic replace), and serve until
  killed. The old in-process thread, its `ensure_running`, and the
  URL-returning tool plumbing are deleted.

### CLI (`aletheia_mcp/main.py`)

cyclopts app, console script `aletheia`:

- `aletheia serve` (default command) — run the review server in the
  foreground (used by the launcher and for manual runs).
- `aletheia hook-record | hook-notify | hook-review | hook-context` —
  the four hook entry points (stdin in, JSON out, exit 0).
- `aletheia plugin [directory]` — copy the bundled plugin into the
  project's `.vibe/plugins/aletheia/`.

`aletheia setup` and `--legacy-hook` are deleted.

## Data models

In-memory only, as today; nothing survives a server restart.

- `Baseline(content: str | None)` — unchanged; `None` is the creation
  marker.
- `BaselineStore` — unchanged, per session.
- `Session` (new): `{store: BaselineStore, trusted_root: Path,
  notified: bool, pending_rejections: list[str]}`.
- Hook payloads (stdin): `session_id`, `parent_session_id`, `cwd`,
  `hook_event_name`, plus the per-event fields documented by Vibe.
- REST shapes:
  - `POST /api/baseline/files?session=S` body
    `{"paths": [...], "root": "..."}` →
    `{"recorded": [...], "marked_for_creation": [...], "url"}`.
  - `DELETE /api/baseline/files?session=S` body `{"paths": [...]}` →
    `{"removed": [...], "files_in_baseline": n}`.
  - `POST /api/rollback?session=S` → `{"rolled_back": [...], ...}` and a
    pending rejection recorded.
  - `GET /api/review?session=S` → the live review payload (unchanged
    shape, plus per-file `changed` the GUI already has).
  - `POST /api/rejections/take?session=S` →
    `{"rejections": [...], "url": ...}` (pops; also ends the turn).
  - `POST /api/notify?session=S` → `{"notify": bool, "url": str}`;
    `notify` is true only when the session has files under review.

## Error handling

- **Hooks fail open.** Every hook catches its own exceptions, writes a
  short diagnostic to stderr, and exits 0 with empty stdout. Vibe shows
  at most a warning; an edit is never blocked by the review channel.
- **Server launch races.** The flock plus re-check makes two hooks
  racing to start the server safe: the loser re-checks health and finds
  the winner's server. A launch that does not come up in time leaves the
  port file untouched and the hook exits quietly (fail-open).
- **Stale port file.** Never trusted: health check on every read; a
  dead entry is replaced by the relaunch winner.
- **Out-of-tree paths** raise the existing `OutsideTrustedRootError`
  server-side; the hook pre-empts that with its own check and a stderr
  note.
- **Unsupported files** (directories, non-UTF-8): the existing
  `UnsupportedFileError` paths; the record hook catches it and notes it
  on stderr (the built-in tool will still edit the file; it is simply
  not reviewable).
- **Rejected-but-re-edited race:** a rejection pops from the pending
  list on delivery, so a file edited again after a rejection starts a
  clean round, exactly like a manual re-record.

## Testing strategy

- Unit tests per new/changed module:
  - payload/root-session resolution; edited-path extraction.
  - launcher: port-file read, health-check miss, flock relaunch path
    (with a stub server command), stale file overwrite.
  - service: session keying, isolation between sessions,
    notify-once-per-turn, pending rejections pop, server-side
    containment.
  - web API: session scoping on every route, health, notify,
    rejections; LoopbackGuard still enforced.
  - CLI: plugin copy idempotence and foreign-plugin refusal; hook
    commands against a fake server (integration-style, loopback).
- Existing suites for baselines/diffs/disk/service/web survive with
  the session parameter threaded through.
- The MCP tool suites and setup suites are deleted with their modules.
- GUI: rebuilt bundle committed; `make webui` unchanged; manual smoke of
  the reject flow in the browser documented in the README.
- Full gates: `make -C aletheia check` (ruff, mypy, lock) and
  `make -C aletheia test`.

## Appendices

### Technology choices

- **Hooks + plugin over tool replacement:** the host's editing
  primitives are assumed by skills and conventions; replacing them was
  the only reason the MCP server existed. Pros: net deletion, no config
  mutation, native UX. Cons: Vibe plugin support is experimental —
  accepted (D8) because the payoff is structural.
- **`post_agent` deny over `pre_llm`/`post_llm`:** per-turn, not
  per-model-call, and its deny semantics are exactly "retry with this
  feedback" (D11). `pre_llm`/`post_llm` were rejected.
- **Port file over fixed env port:** a fixed port adds collision and
  leftover-binding failure modes and still needs liveness recovery
  (D7). The file is a cache checked by health, guarded by flock.
- **Server-side rejection queue over chat-only feedback:** chat-only is
  the Zed baseline, but an automatic channel exists for free once the
  server is session-aware; it costs one GET per turn (D11).

### Alternative approaches considered

- Keep the MCP server for the record step: rejected; it is the bulk of
  the deletion and the hooks already carry the payload (D5).
- Per-project port file (`.aletheia_port`): rejected; it dirties the
  working tree the tool exists to diff (D2).
- Delete-on-shutdown port file: rejected; shutdown code never runs on
  SIGKILL, crash, or sleep (D2).

### Key constraints and limitations

- One review server per machine: baselines are in-memory and lost on
  server death (unchanged).
- The root session id is namespacing, not authentication; accepted
  while the server stays loopback-bound behind `LoopbackGuard` (D6).
- Rejections made while the agent is idle are delivered at the next
  turn end; the deny reason says so (D11).
- Plugin support is experimental and may break on a Vibe update (D8).
