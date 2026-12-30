# Implementation plan: hook-native Aletheia

- [x] Step 1: Core rework — session-keyed review service, roots, web API
- [x] Step 2: Standalone daemon server and the lean launcher
- [x] Step 3: The four hook entry points and the CLI
- [x] Step 4: The plugin (manifest, hooks.toml, `aletheia plugin`)
- [x] Step 5: Web UI session support and unchanged-entry policy
- [x] Step 6: Publish target, developer guide, README, knowledge base

## Working agreements

Proceed step by step:

- After each step, ask me for confirmation before completing it
- When completing a step, add an "Implementation notes" subsection to its section in the plan, summarizing what we did, focusing on deviations from the plan, why we made them, and implications for subsequent steps

This project runs unattended: the "ask me for confirmation" rule is
satisfied by the executing agent self-confirming each step against its
acceptance criteria (`make -C aletheia check` and `make -C aletheia
test` green, plus the step's own demo) and recording the
"Implementation notes" subsection here. Each step ends in its own
commit, reviewed with the ponytail checklist (max 3 rounds, stop at a
ship verdict).

Deletions happen early: the MCP layer, `setup.py`, and the edit engine
go in Step 1, so no later step builds on removed code.

## Step 1: Core rework — session-keyed review service, roots, web API

Objective: the review core and REST API speak root-session ids. Move
`git_root`/`contains` into `review/roots.py`; delete `server/`,
`setup.py`, `review/editing.py`'s edit operations, `EditFailedError`,
and their tests; rework `ReviewService` into a dispatcher keyed by
root session (store, trusted root, notify flag, pending rejections);
thread `?session=` through every web route and add `/api/health`,
`POST /api/notify`, `POST /api/rejections/take`.
Guidance: keep `baselines.py`, `diffs.py`, `disk.py` untouched;
`LoopbackGuard` keeps covering every POST/DELETE route; the service
enforces containment against the recorded root on every record.
Tests: service session keying and isolation, notify-once logic,
rejection pop, containment; web API session scoping, health, notify
(`notify` false on an empty store), rejection take; existing core tests
adapted to the session parameter.
Demo: `make -C aletheia check && make -C aletheia test` green with the
MCP layer gone; `uv.lock` updated (fastmcp/tomlkit out).

### Implementation notes (1)

Deviations: the standalone `aletheia serve` (port 0 + machine-wide port
file via the new stdlib-only `ports.py`) moved into this step, one
step early — the old in-process thread server was the service's URL
source, so removing the URL plumbing left nothing runnable, and a
half-rewritten server would have made the commit non-demoable. Step 2
is now launcher-only (health check, flock relaunch, daemonize).

The service derives no URLs at all anymore: the web app builds them
from the request (browser), and the hooks will build them from the
port file (terminal), so the URL always names the host and port that
actually served the request. `uvicorn.Server.startup` needed the
`sockets` keyword forwarded.

122 → 73 tests: the MCP/setup/edit suites went with their modules; the
e2e now spawns the real `aletheia serve` process and drives the whole
loop (port file, health, record, live drift, notify, edit + approve,
reject, rejection take) over HTTP.

## Step 2: Standalone daemon server and the lean launcher

Objective: `aletheia serve` runs the Starlette app in the foreground,
binds port 0, discovers the port, and atomically writes
`~/.aletheia_port`; the stdlib-only launcher (`hooks/launcher.py`)
health-checks the port file and, under `flock` on
`~/.aletheia_port.lock`, re-checks and relaunches the daemon detached
(`setsid` on Linux, the `perl -MPOSIX` one-liner on macOS, Windows
refused with a message).
Guidance: `web/server.py` is rewritten in place; the launcher must
import nothing beyond the stdlib (D9) and must never block the caller
on failure (fail-open); make the launch command injectable for tests.
Tests: port-file write; launcher behavior for missing file, dead
server, race (two launchers, one stub server), stale-file overwrite;
serve command smoke (bind, health, port file).
Demo: `uv run aletheia serve &` then a health check through the port
file; kill it, rerun a launcher call, and see the file rewritten.

### Implementation notes (2)

The standalone server itself moved into step 1 (see its notes), so
this step shipped the launcher and the shared real-server test fixture
(`tests/integration/server_utils.py`, exposed as a conftest fixture).
One design refinement: Python's `Popen(start_new_session=True)` calls
`setsid(2)` directly, so no shell or `perl` one-liner is needed — the
docs' shell tricks are for shell commands, not for a Python spawner.
The launcher reads its wait bound at call time (a function-default
binding would have frozen it in tests). Lesson recorded: the hook
tests must set `ALETHEIA_PORT_FILE` in the *test process* too — the
subprocess env alone sent the in-process hooks to the real
`~/.aletheia_port` (which made a 20-second wait and could have
touched a developer's machine state).

Ponytail review (step 2): clean. The lock file is never deleted
(deleting it would hand two processes two different "exclusive"
locks), stale port files are only ever replaced by a healthy winner,
and every failure path returns `None` for the caller to fail open.
`Verdict: Ship.` — round 1/1.

## Step 3: The four hook entry points and the CLI

Objective: `hooks/payload.py` (stdin JSON, root session, edited path),
`hooks/record.py` (trusted-root refusal, record POST), `hooks/notify.py`
(failure cleanup DELETE, notify POST, debounced `system_message`),
`hooks/review.py` (rejection take, deny with the self-contained reason),
`hooks/session.py` (static context line); CLI subcommands `serve`,
`hook-record`, `hook-notify`, `hook-review`, `hook-context`, `plugin`;
delete `setup` and the legacy hook.
Guidance: every hook catches its own exceptions, writes stderr, exits
0 (fail-open); the deny reason must name the rejected files, the
on-disk rollback, the review URL, and the earlier-turn phrasing; the
context line is static text, no HTTP call.
Tests: payload resolution; each hook against a loopback fake server
(success, failure, server-down); CLI command wiring; deny reason
content.
Demo: pipe sample Vibe payloads into each `hook-*` command against a
running server and observe the JSON responses.

### Implementation notes (3)

Deviations: `hooks/http.py` was split out of the individual hooks —
every hook needed the same one-shot urllib JSON call, and a shared
helper keeps the fail-open `None`-on-failure contract in one place.
Path resolution moved into `payload.resolved_edited_path`: the
recorder and the cleanup hook must send the same spelling of the file
(the store is keyed by resolved path), and the server resolves
relative paths against *its* cwd, not the hook's. `aletheia setup`
and `--legacy-hook` were deleted with their module in step 1.

Ponytail review (step 3): two findings, both fixed inline. (1) The
cleanup DELETE originally sent the raw `tool_input` path while the
recorder sent the resolved absolute path — a relative edit would have
left the phantom baseline behind; fixed by the shared resolver above.
(2) The deny reason needed the review URL and the "earlier turn"
phrasing in the same string as the file list, because it may be the
only injection the retry turn gets. `Verdict: Ship.` after the fixes —
round 1/1.

## Step 4: The plugin (manifest, hooks.toml, `aletheia plugin`)

Objective: `aletheia_mcp/plugin/{plugin.json,ai.mistral.vibe/hooks.toml}`
shipped in the wheel, with the four hooks as bare `uvx --from
epinoia-aletheia aletheia <hook>` commands; `aletheia plugin
[directory]` copies it into the project's
`.vibe/plugins/aletheia/`, idempotently, refusing a foreign same-named
plugin.
Guidance: the manifest's `$schema` must be exactly the Agent Plugins
1.0 URL and the name `aletheia` is a valid unreserved name; all hook
commands are bare executables (plugin paths must stay inside the
plugin); no hook sets `strict`.
Tests: plugin files land in the wheel; copy is idempotent and refuses
foreign targets; manifest and hooks.toml parse (json/tomllib) with the
required fields.
Demo: run `aletheia plugin` in a scratch git project and inspect
`.vibe/plugins/aletheia/`.

### Implementation notes (4)

No deviations from the plan. The installer module is named
`plugin_install.py` (a `plugin.py` module next to a `plugin/` data
directory would have made `aletheia_mcp.plugin` ambiguous). Re-install
is a wholesale directory replace (a stale file from an older install
cannot survive an upgrade), and a same-named directory without our
manifest is refused instead of clobbered. Verified that the wheel
actually ships `plugin/plugin.json` and `plugin/ai.mistral.vibe/
hooks.toml` (hatchling includes package data; the committed webui
`dist` trick was not needed here).

Ponytail review (step 4): clean — the manifest matches the Agent
Plugins 1.0 constraints ($schema exact, valid name, extension block
present), every hook command is a bare `uvx` invocation with no
`strict` override, and the installer refuses foreign targets.
`Verdict: Ship.` — round 1/1.

## Step 5: Web UI session support and unchanged-entry policy

Objective: the GUI reads `session` from `/review?session=...` and
passes it to every API call; entries with `changed == false` render as
ignorable (no reject offered); rebuild and commit the bundle.
Guidance: keep the diff/merge view untouched; the session param
defaults to absent for direct visits (the API then sees no session —
the GUI must pass whatever it was given, including empty); disable the
reject (and edit) affordances for unchanged entries with a short hint.
Tests: none beyond the build (GUI behavior is smoke-tested manually
and documented in the README).
Demo: `make -C aletheia webui` builds; the committed `dist` updates.

### Implementation notes (5)

One refinement over the plan: the session-less visit is not just an
API error waiting to happen — the GUI now explains that the review
link (which always carries `session=`) is where the parameter comes
from. "Reject all" became "Reject changed" and targets only the
drifted files, so a phantom entry can never be swept into a rollback
of identical content. Unchanged entries also get an inline
explanation (the recorded edit never landed) instead of a silent
disabled button. Bundle rebuilt and committed; `npm ci` clean.

Ponytail review (step 5): clean — the diff/merge view is untouched,
session threading is mechanical, and every action keeps the loopback
JSON content type the `LoopbackGuard` requires. `Verdict: Ship.` —
round 1/1.

## Step 6: Publish target, developer guide, README, knowledge base

Objective: root `Makefile` gains a `publish` target (build + upload the
aletheia wheel via `uv`), `DEVELOPER_GUIDE.md` documents it
(credentials, version bump, trusted publishing), the aletheia README
and docs describe the hook-native flow, and the codebase-summary skill
regenerates `aletheia/.agents/summary` (and the root AGENTS.md aletheia
rows) to match the post-change tree.
Guidance: the publish target must not run as part of `make test`; the
README's install section becomes the plugin copy; version bump to
0.2.0 happens here.
Tests: `make test` (repo gates) plus `make -C aletheia check test`;
lint-markdown on every changed Markdown file.
Demo: `make -n publish` shows the right commands; the knowledge base
describes hooks, not MCP tools.

### Implementation notes (6)

The `publish` target runs the aletheia gates first and never publishes
an untested wheel; the guide documents the version bump (pyproject +
plugin.json move together), the committed-GUI prerequisite, and both
auth paths (API token or PyPI trusted publishing). Version bumped to
0.2.0. The knowledge base was regenerated with the codebase-summary
skill: all nine `.agents/summary` documents plus the aletheia and
repository-root `AGENTS.md` now describe the hook-native architecture
(the old documents still described the MCP-era design). REUSE.toml
tracks the new files and drops the deleted modules; `uvx reuse lint`
passes. Root `make test`: the Python gates and five of six hermetic
suites pass; `tests/skills/ponytail-review-pdd/test-run-review.sh`
fails identically at the PR base (50 failures with the whole change
stashed) — a pre-existing environment issue (it needs opencode), not a
regression.

Ponytail review (step 6): one finding — the two files that must move
together on a release (pyproject version and the plugin manifest
version) were undocumented; fixed by naming them in the publish steps.
`Verdict: Ship.` — round 1/1.

Ponytail review (step 1): one finding — the session map only grows
(a long-lived daemon serving every machine session leaks a little per
ended session). Fixed: sessions with an empty store and no pending
rejections are pruned when the map passes 64 entries; a live session
(baselines present) never is. `Verdict: Ship.` after the fix; recorded
as the step's review round 1/1.
