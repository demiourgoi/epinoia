# Research: the Vibe hook and plugin contract

Sources: [Hooks](https://docs.mistral.ai/vibe/code/cli/hooks) and
[Plugins](https://docs.mistral.ai/vibe/code/cli/plugins) in the Vibe Code
CLI documentation (read 2026-12-03, current CLI docs).

## Hook events used by this design

- `session_start`: fires once per session start/resume/clear/fork, not
  for subagents. Payload beyond session context: `source`, `agent_name`,
  `model`. We return `hook_specific_output.additional_context` with the
  one-line model context.
- `pre_tool`: fires per tool call, before the approval prompt. Payload
  adds `tool_name`, `tool_call_id`, `tool_input` (the model's raw
  arguments). We record the baseline and never respond (deny is unused).
- `post_tool`: fires per tool call iff the tool body ran. Payload adds
  `tool_name`, `tool_call_id`, `tool_input` (post-rewrite),
  `tool_status` ("success"/"failure"), `tool_output`, `tool_output_text`,
  `tool_error`. We return `system_message` with the review URL,
  debounced to once per turn.
- `post_agent`: fires after every assistant turn with no pending tool
  calls, main agent and subagents alike. Payload adds `agent_name`,
  `turn_id`, `response_text`. We return `decision: "deny"` + `reason`
  when the server has pending rejections; the reason is injected as a
  user message asking the agent to retry, capped at 3 retries per turn
  (shared with `post_llm`); a failed hook means Vibe accepts the answer
  with a warning.

Every hook receives `session_id`, `parent_session_id`,
`transcript_path`, `cwd`, `hook_event_name` as one JSON object on stdin.
Responses are JSON on stdout, exit 0; non-JSON stdout or a non-zero
exit is a hook failure (a warning by default; `strict = false` is the
default and is what a fail-open review side-channel wants).

## Facts the design depends on

- **Tool matching.** `tool_name` is the full name (`file_system.edit`),
  but `match` is a case-insensitive fnmatch/`re:` pattern checked against
  both full and short names, so `match = "re:edit|write_file"` covers both
  built-ins. The docs' own post-edit example uses exactly this pattern.
- **Tool input shape.** Both built-ins take `file_path` plus content
  fields (`old_string`/`new_string` for `edit`, `content`/`path`-style for
  `write_file`); the recorder hook accepts `file_path` and falls back to
  `path`/`filename`, mirroring the legacy reminder hook's tolerant parsing.
- **Background processes are killed.** "On macOS and Linux, Vibe stops
  whatever a hook starts in the background with `&` when the hook exits.
  To leave a process running, start it in a new session: `setsid cmd &` on
  Linux, or `perl -MPOSIX -e 'POSIX::setsid(); exec @ARGV' cmd &` on macOS."
  This is decision D1's daemonization requirement, verbatim.
- **`post_tool` and failure.** It does not fire at all on `pre_tool` denial
  or approval-prompt denial (hence D3's phantom-baseline acceptance), and a
  shell command that exits non-zero still counts as `success` for tools in
  general — but the edit tools report a failed edit as `tool_status =
  "failure"`, which is the case D3's cleanup keys on.
- **Debounce channel.** `system_message` is user-facing only; the model
  sees `hook_specific_output.additional_context` (post_tool: appended to
  the tool output; session_start: added to the next user message). D4's
  split of "URL for the user, context line for the model" follows exactly.
- **`post_agent` deny semantics.** `reason` is injected as a new user
  message asking the agent to retry; 3 retries per turn across
  `post_agent`/`post_llm`; exceeding `--max-turns` fails the turn naming
  the hook; a failed hook means Vibe accepts the answer with a warning
  (fail-open — D11 accepts this).
- **Subagents inherit the parent's hook configuration**, and each subagent
  turn gets its own `session_id` with `parent_session_id` set. The payload
  carries only one level of parent, so the root resolution is
  `parent_session_id or session_id` (D6).

## Plugin format (Agent Plugins 1.0)

- Layout: `<plugin>/plugin.json` (manifest, required) plus
  `ai.mistral.vibe/hooks.toml` for Vibe hooks. Without the
  `extensions."ai.mistral.vibe"` block with `schemaVersion = 1`, Vibe
  ignores `ai.mistral.vibe/` entirely.
- Manifest constraints: `$schema` must be exactly
  `https://agent-plugins.org/schemas/1.0.0/plugin.schema.json`; `name` is
  1–64 chars of `[a-z0-9.-]`, no `--`/`..`; reserved namespaces (e.g.
  `file_system`) are rejected.
- **Every path must stay inside the plugin directory**; files or symlinks
  resolving outside are rejected. So the hook `command` must be a bare
  PATH executable: `uvx --from epinoia-aletheia aletheia hook-record`
  satisfies this and needs no install step beyond `uv` (D8, D12).
- Locations: project plugins at `./.vibe/plugins/<plugin>/` load only in
  trusted folders; user plugins at `~/.vibe/plugins/` always load. D12
  picks the project plugin (opt a repo in by committing it).
- Plugin hooks run in the session's pinned copy with `PLUGIN_ROOT` and
  `PLUGIN_DATA` set, names prefixed with the plugin name
  (`aletheia:record-baseline`), listed in `/hooks` and `/plugins`. A
  plugin can declare up to 128 hooks in a file of up to 64 KB.
- Hook `command` runs through the shell with the payload on stdin, so a
  single `uvx` invocation per hook event is the whole integration.

## Consequences for the implementation

1. The port file may not live in the plugin directory (it must survive
   plugin updates and be reachable without a plugin context): `~/
   .aletheia_port`, written by the server, health-checked by every hook
   (D2).
2. `strict` stays `false` everywhere: a broken review side-channel must
   never block an edit.
3. The plugin's hooks.toml needs no `timeout` override: each hook is one
   localhost HTTP round trip (plus a rare relaunch), well under the 60 s
   default.
