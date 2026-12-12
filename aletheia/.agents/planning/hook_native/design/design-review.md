# Design review — hook-native Aletheia (ponytail rounds)

Reviewer: the executing agent, applying the ponytail-review checklist to
`design/detailed-design.md` against the current CLI hook/plugin
documentation. Load assumed: one developer's machine, a handful of
concurrent Vibe sessions and subagents, edits at human-agent speed.

## Round 1

What this change does: it removes Aletheia's MCP-tool replacement of the
host's edit tools and rebuilds review as four Vibe hooks plus one
daemonized loopback review server, shipped as a project plugin.

1. **The URL is shown even when nothing is under review**
   (notify hook design)
   - **What this is:** `post_tool` always calls `POST /api/notify`, and
     the server answers `notify: true` on the first edit of a turn.
   - **Problem:** a `pre_tool` record can legitimately not create a
     baseline (out-of-tree path, non-UTF-8 file, server briefly down).
     The user still gets a review URL pointing at an empty page.
   - **Fix:** the server answers `notify: true` only when the session
     has at least one baseline entry at that moment. One condition in
     `should_notify`, no protocol change.

2. **`GET /api/rejections` is destructive but unguarded**
   (web app design)
   - **What this is:** the rejections endpoint pops the pending list;
     `LoopbackGuard` only checks mutating methods (POST/DELETE).
   - **Problem:** any web page open on the machine can issue a
     cross-origin GET; it cannot read the response without CORS, but
     the pop still happens, silently deleting the agent's rejection
     feedback.
   - **Fix:** move the pop behind a `POST /api/rejections/take` (JSON
     content type, same guard) or accept the loss. The fix is one route
     rename; take it.

3. **The record hook trusts `tool_input.file_path` without checking
   the tool actually changed something**
   (design, Hooks section)
   - **What this is:** `pre_tool` records the file named in the tool
     input.
   - **Problem:** none found — this is exactly the Zed model (snapshot
     before the change), and phantom entries are cleaned by design
     (D3). Checked the failure and approval-denial paths; both are
     covered. No action.

Verdict: fix 1 and 2 first. Both were incorporated into the design
(`should_notify` requires a non-empty store; the rejection take is a
guarded POST) before implementation.

## Round 2

Re-read the design after the two fixes. The notify condition and the
guarded rejection take close the only two behavior holes; the rest of
the design is a net deletion wrapped around unchanged core modules, and
every failure mode fails open. The plugin manifest, hook commands, and
port-file lifecycle were checked against the current plugin and hook
documentation line by line.

Looks good. Ship.
