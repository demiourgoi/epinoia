# Idea honing — hook-native Aletheia

This project runs unattended (the `unattended-coding` mandate): the
executing agent both asks and answers the clarification questions, using
the rough idea and the review findings already accepted in
[the PR](https://github.com/demiourgoi/epinoia/pull/10) as the user's
voice. The questions below are the ones a reviewer would ask; each answer
cites the decision (D1–D12) in `rough-idea.md` that settles it.

## Q1: Does the host keep its built-in edit tools?

**Answer: yes.** Vibe's built-in `edit` and `write_file` stay enabled;
nothing is written to `config.toml`, `disabled_tools`, or `AGENTS.md`.
Review becomes a side-channel: a `pre_tool` hook snapshots the file before
the built-in tool edits it, and the review server diffs the live disk
against the snapshot (D8).

## Q2: Does any MCP server remain?

**Answer: no.** The whole MCP layer is deleted: the `edit` tool, the
server, and the agent-side poll tool (D5). The web UI + REST server stay,
launched lazily and daemonized (D1–D3). Rejection feedback reaches the
agent through a `post_agent` deny hook (D11), not through a tool.

## Q3: How is the review server found, given hooks are separate processes?

**Answer: one machine-wide port file, `~/.aletheia_port`.** Every hook
reads it, health-checks `GET /api/health`, and — when the server is dead —
takes an `flock` on `~/.aletheia_port.lock`, re-checks, relaunches the
daemonized server, and rewrites the file (D2). The file is a cache, never
truth: no delete-on-shutdown logic.

## Q4: How do concurrent sessions and subagents not clobber each other?

**Answer: baselines are keyed by the root session id.** Each hook walks
`parent_session_id` (root = `parent_session_id` or `session_id`), and the
root id is a query parameter on every REST call and on the review URL, so
one machine-wide server serves many isolated review sessions (D6).

## Q5: What about baselines recorded for edits that never happened?

**Answer: cleanup, not prevention.** `pre_tool` fires before the approval
prompt, so a baseline can exist for a file the tool never touched. The
`post_tool` hook deletes the just-recorded entry when `tool_status ==
"failure"` (D3). Approval-prompt denials fire no hook at all; the GUI must
treat unchanged-since-baseline entries as ignorable (no pointless reject).

## Q6: Does the agent get spammed with the review URL?

**Answer: no — once per turn.** The `post_tool` hook debounces the
`system_message` through a server-side per-session flag cleared at turn
end; model-facing context ("edits are tracked, failures are auto-cleaned")
is injected once by a `session_start` hook via
`hook_specific_output.additional_context` (D4).

## Q7: How does a GUI rejection reach the agent without an MCP tool?

**Answer: `post_agent` with `decision: "deny"`.** The hook asks the server
for pending rejections for its root session; when there are any, it denies
the turn and the reason lists the rejected files, the on-disk rollback, and
the review URL, phrased as review feedback from an earlier turn (D11). The
retry cap (3 per turn, shared with `post_llm`) needs no special handling.

## Q8: How is the thing installed?

**Answer: a Vibe project plugin.** `plugin.json` plus
`ai.mistral.vibe/hooks.toml` under the project's `.vibe/plugins/aletheia/`
(Vibe loads project plugins only in trusted folders, matching Aletheia's
trust model). Hook commands are `uvx --from epinoia-aletheia aletheia
<hook>`, so no absolute paths and no install step beyond `uv` (D8, D12).
The distribution name stays `epinoia-aletheia`.

## Q9: What happens to `aletheia setup`?

**Answer: it is deleted** together with the config.toml/AGENTS.md
mutation code and the legacy reminder hook; the replacement is a command
that copies the plugin into the project's `.vibe/plugins/` (D8).

## Q10: Any packaging/release scope beyond the code?

**Answer: yes.** A `publish` target in the repo-root `Makefile` builds and
uploads the wheel to PyPI, and `DEVELOPER_GUIDE.md` documents it
(credentials assumed, version bump). This is what makes the `uvx` hook
commands resolve to a real release (scope additions in `rough-idea.md`).

## Q11: What are the constraints on the hook processes themselves?

**Answer: lean and fail-open.** Hook entry points parse stdin, make one
stdlib `urllib` request, and exit; they never import FastMCP/uvicorn, which
leave the runtime dependencies entirely (D9). Only the lazily launched
server imports the heavy stack. A crashing hook is a warning in Vibe, not a
blocked edit (fail-open); `pre_tool` never denies an edit, and trusted-root
containment of out-of-tree paths is enforced in the recorder hook (D10).

## Q12: Is the requirements clarification complete?

**Answer: yes.** All open questions O1 and O2 are resolved (D11, D12);
the acceptance criteria in `rough-idea.md` are the contract for "done".
