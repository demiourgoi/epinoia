# Rough idea: Hook-Native Aletheia — a Vibe plugin instead of replaced tools

Status: rough idea, not reviewed as a design yet.

## The idea

Aletheia today replaces the host agent's built-in `edit`/`write_file` tools
with its own baseline-aware `edit` MCP tool (`aletheia setup` disables the
built-ins in Vibe's `config.toml` and injects a policy into `AGENTS.md`).
That fights the host: the built-in edit tools are basic primitives many
other tools and skills assume, and the replacement is what makes the MCP
server mandatory.

Instead, keep Vibe's built-in tools untouched and make Aletheia
**hook-native**, packaged as a Vibe plugin:

- A `pre_tool` hook (matching `re:edit|write_file`) records the edited file
  in the baseline *before* the edit is applied, snapshotting pre-edit
  content. The built-in tool then performs the edit.
- A `post_tool` hook returns a `system_message` with the web UI URL, asking
  the user to review the changes.
- The `edit` MCP tool is deleted; the MCP server goes away entirely — the
  web UI and REST server are launched lazily on the first hook invocation.
- Everything is packaged as a Mistral Vibe plugin
  (`plugin.json` + `ai.mistral.vibe/hooks.toml`), since this is Vibe-specific
  anyway.

This is closer to the Zed IDE file-edit approval flow that motivated
Aletheia: the agent's editing primitives stay the host's own, review happens
asynchronously beside them.

## The port discovery problem

Hook invocations are separate processes with no shared memory, so the
current in-process port discovery (uvicorn binds port 0, the URL is returned
by tools) no longer works. Options considered:

1. A `./.aletheia_port` file, created at server startup and deleted on
   shutdown. Simple but ugly; the same baseline would serve the parent agent
   and all subagents.
2. A fixed port from an environment variable, with separate baselines per
   session id (the hook payload carries `session_id`), passed as a query
   param of both the REST server and web UI, so several Vibe agents can run
   concurrently.

## Answers and review findings (from the initial review)

Facts verified against the current code and the Vibe CLI documentation
(hooks and plugins pages):

- **One port:** confirmed. One Starlette app (`web/app.py`) serves the GUI
  at `/review` and the JSON API at `/api/*` on the same lazy uvicorn
  listener (`web/server.py`, port 0).
- **Session id in hooks:** confirmed. Every hook payload carries
  `session_id`, `parent_session_id`, `transcript_path`, `cwd`,
  `hook_event_name`; `pre_tool` adds `tool_name`, `tool_call_id`,
  `tool_input`; `post_tool` adds `tool_status`, `tool_output`,
  `tool_output_text`.
- **MCP server needed?** For the core loop (record → review in GUI →
  approve/reject) it is not. What is lost is the agent-facing
  `get_change_status` poll, i.e. the model's channel for learning that the
  user rejected a file. In Zed the human replies in chat; if that parity is
  acceptable, no MCP server is needed at all.

### Must fix (design-blocking)

1. **Vibe kills background processes a hook starts.** The hook contract says
   processes started with `&` are stopped when the hook exits. The lazily
   launched server must be a real daemon: `setsid` on Linux, the
   `perl -MPOSIX` setsid one-liner on macOS.
2. **A port file deleted on shutdown is the weakest link.** Shutdown code
   never runs on SIGKILL, crash, or sleep, and two hooks can race on the
   write. Treat the file as a cache: read it, `GET /api/health`, and if dead
   take an `flock`, re-check, relaunch, rewrite. Do not put it in the project
   directory (`./.aletheia_port` dirties the working tree this tool diffs);
   a plugin gets persistent `${PLUGIN_DATA}` — key the file by cwd hash there.
3. **Phantom baselines from denied or failed edits.** `pre_tool` fires before
   the permission prompt; `post_tool` fires only if the tool body ran, and
   not at all on approval-prompt denial. Fix the failure case in the
   `post_tool` hook (on `tool_status == "failure"`, remove the just-recorded
   entry via the REST API); accept the prompt-denial case and make the GUI
   treat unchanged-since-baseline entries as ignorable (live drift is already
   computed).
4. **`system_message` is user-facing only, and per-edit is spammy.** If the
   model should also know, use `hook_specific_output.additional_context`.
   Show the review URL once per turn, not per edit: debounce in the hook with
   a per-`session_id` marker cleared on `turn_completed`, or use the
   `notification` hook with `match = "turn_completed"`. A `session_start`
   hook can inject a one-time context line that edits are auto-tracked.

### Should fix

5. **Subagents get their own `session_id`.** Naive per-session keying gives
   every subagent a private baseline, so the parent's review page misses
   subagent edits. Key baselines by the root session id (walk
   `parent_session_id`). The session id in the URL is namespacing, not
   authentication — acceptable while the server stays loopback-bound behind
   `LoopbackGuard`.
6. **Prefer the health-checked port file over a fixed env port.** A fixed
   port adds a collision/leftover-binding failure mode without removing any,
   and still needs liveness recovery. Port file + health check + lockfile,
   plus root-session-keyed baselines; the two options compose.
7. **Keep the hook command lean.** Each edit pays `pre_tool` + `post_tool`
   process spawns; the hook entry should parse stdin and make one `urllib`
   POST without importing the FastMCP/uvicorn stack. Only the lazily
   launched server imports the heavy dependencies.
8. **Plugin packaging caveats.** Plugin support is officially experimental
   and may break on update. Hook commands run in the session's pinned copy
   with `PLUGIN_ROOT`/`PLUGIN_DATA` set and paths must stay inside the
   plugin, so the hook command should be a PATH executable (`aletheia
   hook-record`, installed by the wheel) or `uvx --from epinoia-aletheia`,
   never an absolute path. The payoff is large: the plugin replaces nearly
   all of `setup.py` — no `config.toml` MCP registration, no
   `disabled_tools`, no `AGENTS.md` injection, no `--legacy-hook`.

### Nice to have

9. Verify the `match` pattern against a live session's `/hooks` output:
   hooks see full tool names like `file_system.edit` (short names are also
   accepted by `match`).
10. Keep the trusted-root containment check (`review/editing.py:contains`)
    in the recorder hook, so out-of-tree paths are refused rather than
    silently untracked — parity, not security (Vibe enforces its own
    filesystem safety).

## Expected shape of the result

A large net deletion: the whole MCP layer (`server/`, the `edit` tool in
`review/editing.py`, most of `setup.py`, and their tests) replaced by
roughly a hundred lines of plugin manifest and hooks, plus the lean hook
entry points. The review web UI, REST server, and baseline core stay.

## Open decisions

- Accept losing the agent-side rejection channel (chat-based feedback, like
  Zed), or add a `pre_llm`/`post_llm` hook that injects pending rejections
  as context?
- Plugin name and distribution: console script on PATH vs `uvx` invocation;
  project plugin (`.vibe/plugins/`) vs user plugin (`~/.vibe/plugins/`).
