# Rough idea: Hook-Native Aletheia — a Vibe plugin instead of replaced tools

Status: rough idea, revised to accept the initial review; not yet a detailed
design.

## Why change anything

Aletheia today replaces the host agent's built-in `edit`/`write_file` tools
with its own baseline-aware `edit` MCP tool (`aletheia setup` disables the
built-ins in Vibe's `config.toml` and injects a policy into `AGENTS.md`).
That fights the host: the built-in edit tools are basic primitives that
many other tools, skills, and agent conventions assume, and the replacement
is the only reason the MCP server has to exist at all.

The goal stays the Zed IDE file-edit approval flow that motivated Aletheia:
the agent's editing primitives stay the host's own, and review happens
asynchronously beside them. Being hook-based instead of tool-replacement is
what makes that possible.

## The proposal

Keep Vibe's built-in tools untouched and make Aletheia **hook-native**,
packaged as a Mistral Vibe plugin:

- A `pre_tool` hook (matching `re:edit|write_file`) records the edited file
  in the baseline *before* the edit is applied, snapshotting pre-edit
  content. The built-in tool then performs the edit.
- A `post_tool` hook asks the user to review the changes at the web UI URL,
  once per turn rather than once per edit (decision D4).
- The `edit` MCP tool is deleted; the MCP server goes away entirely — the
  web UI and REST server are launched lazily, daemonized, on the first hook
  invocation (decisions D1–D3).
- Everything is packaged as a Vibe plugin
  (`plugin.json` + `ai.mistral.vibe/hooks.toml`), since this is Vibe-specific
  anyway (decision D8).

## Decisions, and why

Each decision below folds in a finding from the initial review. The
rationale is part of the proposal: without it, the constraints look
arbitrary and get re-litigated later.

**D1 — The lazily launched server must be a real daemon.**
The Vibe hook contract kills any process a hook leaves in the background
(`&`) when the hook exits. A plain background server would die with the
first hook, and every later hook would relaunch it while the user's browser
points at a dead URL. So the launcher detaches with `setsid` on Linux and
the `perl -MPOSIX` setsid one-liner on macOS.

**D2 — A single global port file, treated as a cache, not truth.**
Hook invocations are separate processes with no shared memory, so the
current in-process port discovery (uvicorn binds port 0, tools return the
URL) no longer works. One port file per machine means at most one review
server per user, shared across all projects and Vibe sessions — which is
exactly right, because baselines are session-scoped (D6), not
project-scoped, and the server is a stateless-with-respect-to-projects
dispatcher.

Location: `~/.aletheia_port`. The file is written by *our* server process,
not by Vibe's plugin loader, so the plugin rule "every path must stay
inside the plugin directory" does not constrain it, and `~` is equally
reachable whether the hook command runs from the plugin, a console script,
or `uvx`. It also keeps the port discoverable without a Vibe plugin context
at all. Two properties the file must have:

- *Not in the project directory.* `./.aletheia_port` would dirty the very
  working tree this tool's job is to diff.
- *Health-checked on every read, never trusted.* "Deleted on shutdown" is
  the weakest possible design: shutdown code never runs on SIGKILL, crash,
  or laptop sleep. Instead each hook reads the file, `GET /api/health`, and
  if the server is dead: take an `flock` on a lockfile next to the port
  file, re-check, relaunch, rewrite. This also makes two hooks racing to
  start the server safe.

**D3 — Phantom baselines are cleaned up, not prevented.**
`pre_tool` fires before the permission prompt; `post_tool` fires only if the
tool body ran, and not at all on approval-prompt denial. So a baseline entry
can exist for a file that was never modified. The `post_tool` hook removes
the just-recorded entry via the REST API when `tool_status == "failure"`.
The approval-prompt-denial case has no hook at all, so we accept it: the
GUI already computes live drift and must treat unchanged-since-baseline
entries as ignorable rather than offering a pointless reject.

**D4 — The review URL is shown once per turn, not per edit.**
A `system_message` from `post_tool` fires after every edit; an agent doing
thirty edits would show the URL thirty times. The hook debounces: a marker
per `session_id`, cleared on `turn_completed`. Also note `system_message`
is user-facing only; anything the *model* must know (for example "your edits
are tracked, failures are auto-cleaned") goes through
`hook_specific_output.additional_context` — and a `session_start` hook
injects that context line once, so we do not depend on the model reading
docs.

**D5 — No MCP server.**
For the core loop (record → review in GUI → approve/reject) it is not
needed. Deleting it is what turns this from a proposal into a large net
deletion: the whole MCP layer (`server/`, the `edit` tool in
`review/editing.py`, most of `setup.py`, and their tests) goes away. What is
lost is the agent-side `get_change_status` poll — the model's channel for
learning the user rejected a file. We accept chat-based feedback as the
baseline, as in Zed: the user reviews in the GUI and tells the agent in
the conversation. The automatic channel back to the model is the
`post_agent` hook of decision D11 — which keeps this decision true: no
MCP server is reinstroduced for feedback.

**D6 — Baselines are keyed by the root session id, not by session id.**
The hook payload carries `session_id` *and* `parent_session_id`, and every
subagent hook invocation gets its own `session_id`. Naive per-session
keying would give each subagent a private baseline, and the parent's review
page would miss subagent edits. Keying by the root session id (walk
`parent_session_id`; the main agent's root is its own id) gives the parent
agent and all its subagents one shared baseline, which is the behavior the
original `./.aletheia_port` option wanted. The root session id is passed as
a query param of both the REST server and the web UI, so several Vibe
agents can run concurrently against the one server. The id is namespacing,
not authentication — acceptable while the server stays loopback-bound behind
`LoopbackGuard`.

**D7 — Fixed env port: rejected.**
A fixed port adds a collision and leftover-binding failure mode and still
needs liveness recovery, so it removes nothing that the health-checked port
file does not already handle. The port file with health check plus lockfile
covers staleness and concurrency; session keying covers isolation. The two
original options compose, and we take the file, not the env var.

**D8 — Package as a Vibe plugin.**
Vibe plugin support is officially experimental and may break on update —
accepted, because the payoff is structural: the plugin replaces nearly all
of `setup.py` (no `config.toml` MCP registration, no `disabled_tools`, no
`AGENTS.md` injection, no `--legacy-hook`), and installation becomes
"drop the plugin in `.vibe/plugins/`", with nothing mutated in the user's
config. Constraint: plugin paths must stay inside the plugin, so the hook
command is a PATH executable (`aletheia hook-record`, installed by the
wheel) or `uvx --from epinoia-aletheia` — never an absolute path.

**D9 — The hook entry points stay lean.**
Each edit now pays `pre_tool` + `post_tool` process spawns. The hook
entry module parses stdin, makes one `urllib` POST, and exits — it must not
import the FastMCP/uvicorn stack. Only the lazily launched server imports
the heavy dependencies. (With the MCP server gone, FastMCP itself leaves
the runtime dependencies entirely.)

**D10 — Trusted-root containment stays in the recorder hook.**
Out-of-tree paths are refused rather than silently untracked. Vibe enforces
its own filesystem safety, so this is parity, not security — but without it
a `cd`-relative edit outside the repo would silently bypass review.

**D11 — Rejection feedback is delivered by a `post_agent` hook with
`decision: "deny"`.** (Resolves O1.)
`post_agent` fires once at the end of every assistant turn with no pending
tool calls, for the main agent and subagents alike. At turn end, the hook
resolves the root session id exactly as the recorder does (D6) and asks the
server for pending rejections; when there are any, it denies the turn and
injects the rejection details — the rejected files, the fact that they were
rolled back on disk, and the review URL — as the retry message. This gives
the agent a fully automatic rejection channel with no MCP server, no
polling, and a turn-granularity HTTP GET that respects the lean-hook rule
(D9).

Caveats folded into the design:

- The retry cap is 3 per turn, shared across `post_agent`/`post_llm` hooks.
  Convergent — each new rejection costs one retry of its own turn — so no
  special handling, but the reason text must be self-contained since it may
  be the only injection.
- Timing skew: a rejection made while the agent is idle is delivered at the
  *next* turn end, so the reason must say the rejection came from an earlier
turn, phrased as review feedback rather than in the user's voice (it is
  injected as a user message).
- If the hook fails, Vibe accepts the answer with a warning — fail-open is
  the right failure mode here.

The `pre_llm`/`post_llm` alternative from the review is dropped: it fires
per model call instead of per turn, and `post_agent`'s deny semantics are
exactly "retry with this feedback".

**D12 — Project plugin, invoked through `uvx`.** (Resolves O2.)
A project plugin under `.vibe/plugins/` (Vibe loads project plugins only in
trusted folders, matching Aletheia's trust model) keeps the review
workflow per-repository — you opt a project into Aletheia by committing the
plugin, and teammates get it from the checkout. The hook command is
`uvx --from epinoia-aletheia aletheia <hook>` rather than a console script
on PATH: it needs no install step beyond `uv`, pins nothing to the user's
environment, and follows the D8 constraint that the plugin never depends on
absolute paths. The PyPI distribution name stays `epinoia-aletheia`.

## Verified facts the decisions rest on

- **One port:** confirmed — one Starlette app (`web/app.py`) serves the GUI
  at `/review` and the JSON API at `/api/*` on the same lazy uvicorn
  listener (`web/server.py`, port 0). D2's single file describes the whole
  server.
- **Hook payload:** confirmed — every hook receives `session_id`,
  `parent_session_id`, `transcript_path`, `cwd`, `hook_event_name`;
  `pre_tool` adds `tool_name`, `tool_call_id`, `tool_input`; `post_tool`
  adds `tool_status`, `tool_output`, `tool_output_text`. `match` accepts
  short names, but hooks see full names like `file_system.edit`; the
  pattern is verified against a live `/hooks` listing before shipping.

## Scope additions

- A `make` target (repo root `Makefile`) that publishes the Aletheia wheel
to PyPI, so `uvx --from epinoia-aletheia` (D12) resolves to a fresh
release without manual packaging steps.
- Instructions for running that publish target in `DEVELOPER_GUIDE.md`
(including what credentials/trusted publishing it assumes and the version
bump), so the release path is documented where contributors already look.

## Acceptance criteria

- Aletheia works end to end through Vibe's built-in `edit`/`write_file`
with no MCP server installed, no `disabled_tools`, and no `AGENTS.md`
injection.
- One review server per machine, discovered via the health-checked
`~/.aletheia_port`; concurrent Vibe agents (parent + subagents, and two
separate sessions) keep separate baselines via the root session id.
- A rejection in the GUI reaches the agent as a retry turn within one turn
of being made (D11).
- The plugin loads in a trusted project and `/hooks` lists its three
hooks (`pre_tool` recorder, `post_tool` notifier, `post_agent` rejection
feedback).
- The `publish` Makefile target builds and uploads the wheel, and the
developer guide documents it.
- After all code changes, the **codebase-summary skill from epinoia** is
run to regenerate `aletheia/.agents/summary`, so the knowledge base matches
the post-change tree rather than the MCP-era one.

## Expected shape of the result

A large net deletion: the MCP layer, the replacement `edit` tool, most of
`setup.py`, and their tests, replaced by a plugin manifest, a hooks file,
two lean hook entry points, and a daemonizing launcher. The review web UI,
REST server, and baseline core stay.

## Open decisions

None. O1 is resolved by D11 and O2 by D12.
