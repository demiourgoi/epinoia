# Aletheia developer guide

Implementation and contribution notes. For the user-facing overview and
the plugin install, see [README.md](README.md).

## Architecture

```text
src/aletheia_mcp/
  main.py            cyclopts CLI: default = `serve`; the `hook-*`
                     subcommands are the Vibe hook entry points;
                     `plugin` installs the bundled plugin
  hooks/             lean hook entry points (stdlib only)
    payload.py       Vibe payload parsing: root session id, edited path
    http.py          one-shot urllib JSON call (None on any failure)
    launcher.py      port-file discovery, health check, flock-guarded
                     daemonized relaunch (fail-open)
    record.py        pre_tool: baseline the file a built-in edit
                     targets; refuse out-of-tree paths (stderr only)
    notify.py        post_tool: delete the phantom entry on failure,
                     show the review URL once per turn (system_message)
    review.py        post_agent: take pending rejections, deny the turn
    session.py       session_start: one static context line for the model
  review/
    service.py       ReviewService: session-keyed dispatch (baselines,
                     notify flag, pending rejections); get/set_service
    baselines.py     BaselineStore: thread-safe path -> pre-edit snapshot
    diffs.py         unified_diff / has_text_change helpers
    disk.py          disk read/write/delete with clear errors
    roots.py         git-root lookup, trusted-root containment
  web/
    server.py        standalone uvicorn: bind port 0, publish the port
                     file, serve until killed (`aletheia serve`)
    app.py           Starlette app (the /review page and its session-
                     scoped API; LoopbackGuard middleware)
  ports.py           the machine-wide port file (~/.aletheia_port)
  plugin/            the shipped Vibe plugin (plugin.json + hooks.toml)
  plugin_install.py   `aletheia plugin`: copy the plugin into the
                     project's .vibe/plugins/ (idempotent, refuses
                     foreign same-named directories)
  settings.py        pydantic-settings, `ALETHEIA_*` env vars
  webui/dist/        built React/Codemirror GUI, committed into the wheel
```

One server process serves **every** Vibe session on the machine:
`ReviewService` keys the baselines, the once-per-turn notify flag, and
the pending rejections by the **root session id** (the main agent's
session id — subagent hooks carry it as their `parent_session_id`), so
concurrent sessions and subagent trees are isolated without separate
processes. The server is **lazy**: nothing binds a port until the first
hook runs, and the launcher daemonizes it so Vibe's hook-process cleanup
cannot kill it.

### Key behaviours

- **Live diff.** The baseline holds a snapshot; the diff compares it
  with the current working directory at request time, so it never goes
  stale. Entries that never drifted render as ignorable in the GUI
  (the recorded edit failed or was denied at the approval prompt — no
  hook fires for the latter, so cleanup cannot cover it).
- **Port file as a cache, never truth.** The server writes
  `~/.aletheia_port` (atomic replace) after binding; every hook
  health-checks it, and a dead server is relaunched under an exclusive
  `flock` on `~/.aletheia_port.lock` (re-check after winning the lock,
  so two racing hooks are safe). The file is never deleted on shutdown.
- **In-memory state.** Baselines live with the server process. Entries
  exist only while a file is under review; approve and reject delete
  them, and re-recording anchors a new round. Sessions whose review
  ended are pruned when the map passes 64 entries (bounded memory).
- **Trusted root.** The recorder hook confines the edited path (after
  resolving symlinks) to the git repository root of the hook's `cwd`,
  and the server re-checks the same invariant — matching the Vibe CLI
  filesystem-safety criteria.
- **Fail-open hooks.** Every hook catches its own errors, writes a
  stderr note, and exits 0. `strict` stays `false` in the plugin's
  hooks.toml: a broken review side-channel must never block an edit.

## Hook and REST contract

The four hooks (declared in `src/aletheia_mcp/plugin/ai.mistral.vibe/
hooks.toml`, all `uvx --from epinoia-aletheia aletheia <hook>`):

- `hook-record` (`pre_tool`, `re:edit|write_file`) — resolves the edited
  path, checks the trusted root, `POST /api/baseline/files?session=<root>`
  with `{"paths": [...], "root": ...}`; never responds.
- `hook-notify` (`post_tool`, `re:edit|write_file`) — on
  `tool_status == "failure"`, `DELETE /api/baseline/files` (phantom
  cleanup); otherwise `POST /api/notify` and print a `system_message`
  with the review URL only when the server says `notify: true`.
- `hook-review` (`post_agent`) — `POST /api/rejections/take` (pops the
  pending rejections and ends the turn); prints
  `{"decision": "deny", "reason": ...}` when any are pending. The reason
  is self-contained: rejected files, on-disk rollback, review URL, and
  the earlier-turn phrasing (it is injected as a user message).
- `hook-context` (`session_start`) — prints one static
  `additional_context` line; no HTTP call.

REST (all loopback; `LoopbackGuard` requires JSON content type and
a loopback Host, JSON content type, and loopback origins — see
`web/app.py`):

```text
GET  /api/health                       # liveness for the port file
GET  /api/review?session=S             # full live review payload
POST /api/baseline/files?session=S     # record (body: paths, root)
DELETE /api/baseline/files?session=S   # approve / cleanup (body: paths)
POST /api/rollback?session=S           # reject: restore + queue feedback
POST /api/content?session=S            # GUI save-edit (body: path, content)
POST /api/notify?session=S             # {notify: bool, url} once per turn
POST /api/rejections/take?session=S    # {rejections: [...]} pops + turn end
```

The rejection channel is a POST on purpose: a GET could be issued
cross-origin by any page on the machine, silently consuming the agent's
feedback.

## Build and check

Requires [uv](https://docs.astral.sh/uv/) (Python 3.14) and, for the GUI,
Node/npm.

```console
make install   # uv sync (Python 3.14)
make webui     # build the review GUI (npm + Vite) into the package
make check     # uv lock --locked + mypy + ruff check/format
make test      # pytest (unit + real-server end-to-end)
make run       # run the aletheia CLI from the checkout (`uv run aletheia`)
```

Running without the checkout: `uvx --from epinoia-aletheia aletheia`
(the distribution is `epinoia-aletheia` because `aletheia` is taken on
PyPI, the console script is still `aletheia`).

### The web UI

`webui/` is Vite + React + TypeScript, using CodeMirror 6's merge view
for the side-by-side diff. The page reads the `session` query parameter
(the review URL always carries it) and passes it to every API call.
`make webui` runs `npm ci && npm run build` and copies the license/asset
sidecars into `src/aletheia_mcp/webui/dist`. That built output is
**committed** to `src/aletheia_mcp/webui/dist` so the published wheel
ships the GUI without requiring Node at install time — rebuild and
commit it whenever the UI changes.

## Tests

```console
make test
```

- `tests/unit/` — baselines, diffs, disk, service (session keying,
  notify-once, rejection pop, pruning), web API (session scoping,
  guard), launcher and port file, payload parsing, the plugin manifest
  and installer, and the CLI.
- `tests/integration/` — spawns the real `aletheia serve` process
  (port file, health) and drives the full loop over HTTP: record, live
  drift, notify debounce, edit + approve, reject, rejection take; plus
  the four hooks end-to-end (stdin payload in, JSON out), including the
  subagent root-session sharing and the fail-open paths.

Everything uses loopback sockets only; no network, no model calls.

## Packaging

`pyproject.toml` builds with hatchling (`src/aletheia_mcp` is the wheel
package; `src/aletheia_mcp/webui/dist` is included as an sdist
artifact). The console script `aletheia` maps to
`aletheia_mcp.main:app`. The bundled plugin directory
(`src/aletheia_mcp/plugin/`) ships in the wheel as package data and is
copied into projects by `aletheia plugin`. Ruff targets `py314`, line
length 120; mypy runs over `src` with untrusted defs disallowed.

## License and provenance

Original code is MIT (see [LICENSE](LICENSE)).

The review GUI is built with [React](https://react.dev/) and
[CodeMirror 6](https://codemirror.net/) (merge view), both MIT-licensed;
the build tool is [Vite](https://vite.dev/). Third-party components are
tracked in [THIRD-PARTY-NOTICES.md](../THIRD-PARTY-NOTICES.md) at the
repository root, and every file carries a REUSE annotation in
`REUSE.toml`.
