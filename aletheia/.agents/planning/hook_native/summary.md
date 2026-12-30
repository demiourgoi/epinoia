# Hook-native Aletheia — PDD project summary

**What shipped:** the hook-native rework of aletheia — a large net
deletion (−2439/+739 in step 1 alone) that removes the MCP server, the
replacement `edit` tool, and the config-mutation installer, and
rebuilds review around the Vibe CLI's hook and plugin system:

- A **Vibe project plugin** (`plugin/plugin.json` +
  `ai.mistral.vibe/hooks.toml`, shipped in the wheel, installed by
  `aletheia plugin` into `.vibe/plugins/aletheia/`). Four hooks, each
  a bare `uvx --from epinoia-aletheia aletheia <hook>`: pre_tool
  recorder (baselines the built-in edits, trusted-root confined),
  post_tool notifier (phantom cleanup on failure, review URL once per
  turn), post_agent rejection feedback (deny with a self-contained
  reason), session_start context line.
- A **machine-wide review daemon** (`aletheia serve`): loopback
  uvicorn, port 0, published via the health-checked `~/.aletheia_port`
  (`ALETHEIA_PORT_FILE` overrides); a stdlib-only launcher repairs it
  under `flock` and detaches with `setsid` so Vibe's hook-process
  cleanup cannot kill it.
- A **session-keyed review core**: baselines, the once-per-turn notify
  flag, and pending rejections keyed by the root session id (parent +
  subagents share one review; concurrent sessions isolated; ended
  sessions pruned past 64 entries).
- **Rejection feedback without MCP**: the GUI rollback queues the
  paths; the post_agent hook takes them and denies the turn, so a
  rejection reaches the agent within one turn as review feedback.
- **GUI**: reads the `session` query parameter on every call; unchanged
  entries are ignorable (no pointless reject); "Reject changed" only
  targets drifted files. Bundle rebuilt and committed.
- **Release path**: `make publish` at the repo root (gates first),
  documented in `DEVELOPER_GUIDE.md`; version 0.2.0.
- The **knowledge base** regenerated (nine `.agents/summary` documents
  plus both AGENTS.md files) to describe the hook-native tree.

**Verification:** 101 tests (unit + real-server integration including
the four hooks end-to-end), `make -C aletheia check` (mypy, ruff, lock),
`uvx reuse lint`, and lint-markdown on every written document. Root
`make test`: the Python gates and five of six hermetic suites pass;
`test-run-review.sh` fails identically at the PR base (pre-existing,
needs opencode). Not verified here: a live Vibe session (no Vibe CLI in
the sandbox — the plugin hook names are checked against the current
official docs, and the first `/hooks` smoke test remains for a human)
and the actual PyPI upload (no credentials).

**PDD record:** rough idea (PR #10's commits, decisions D1–D12) → idea
honing (agent-answered per the unattended mandate) → research (Vibe
hook/plugin contract; existing code verdicts) → detailed design (2
ponytail rounds: notify-on-nonempty and guarded rejection-take fixed in
round 1, ship in round 2) → implementation plan (6 steps, each
committed and self-confirmed against the gates, with per-step ponytail
reviews: step 1 needed the session-pruning fix, steps 2–6 shipped on
round 1) → this summary. All reviews stayed within the 3-round cap.

**Deliberate limits (documented in the design):** Vibe plugin support
is experimental (accepted, D8); the root session id is namespacing,
not authentication (accepted behind `LoopbackGuard`, D6); rejections
made while the agent is idle arrive at the next turn end (D11);
in-memory state is lost on server death (unchanged).
