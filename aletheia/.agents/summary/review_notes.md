# Review notes — aletheia knowledge base

<!-- tags: review, gaps, consistency -->

This file records the consistency and completeness review of this
knowledge base after the hook-native rework (PDD project
`.agents/planning/hook_native/`).

## Consistency check

- All documents describe the hook-native architecture: no MCP server,
  no `aletheia setup`, no `EditFailedError`, no `review/editing.py`,
  no `server/` package. `grep` for those names finds only historical
  mentions in `.agents/planning/` (intentional).
- Module tables in `architecture.md` and `components.md` match the
  actual `src/aletheia_mcp/` tree; the interface tables match
  `web/app.py` routes and the plugin's `hooks.toml`.
- The commands tables reflect the current CLI (`serve`, `hook-*`,
  `plugin`) and the Makefile.

## Completeness check / known gaps

- The Vibe runtime behavior (hook firing order, retry cap accounting,
  the `uvx` invocation latency) is documented from the official CLI
  docs, not from a live `/hooks` session — the rough idea's acceptance
  criterion to verify the hook names against a live listing still
  stands for the first human smoke test.
- The GUI is smoke-tested by the integration suites' API surface and
  the built bundle, not by a browser test; the unchanged-entry policy
  is verified by reading the code, not by pixel testing.
- The publish flow (`make publish`) is documented but has not been
  executed yet (no credentials in this environment); the version bump
  step exists only on paper.

## Recommendations

- After the first real install in a trusted project, record the
  observed `/hooks` output here.
- If Vibe's plugin format changes (it is experimental), re-verify the
  manifest constraints against the Agent Plugins schema before the
  next release.
