# Research: would a Vibe fork's OpenAI server mode get the x-affinity cache advantage — and the upstream-PR strategy

Question: if the fork serves an OpenAI-compatible chat completions API, do its
requests get the same `x-affinity` cache routing as the real Vibe CLI? If
yes, the fork's design could be proposed upstream as an official "OpenAI
server mode" (analogous to `vibe-acp`), which — if accepted — makes the
feature ToS-clean by construction.

## Findings — yes, mechanically, and the CLI already proves the pattern

The `x-affinity` header is not deep in the agent loop; it is a request-level
concern with three injection points in the source:

1. **Agent turns**: the runtime binds
   `affinity_id = completion_affinity.affinity_id()` (the session family's
   root session id) into the adapter config; `request_headers()`
   (`mistralai_vibe_local_harness/vibe/_runtime_config.py:616-623`)
   injects `headers["x-affinity"]`, overriding anything else.
2. **Single completions** (the path a fork's server mode would use): the
   smart-approve classifier — itself a non-agent, one-shot completion —
   sets the header explicitly through `extra_headers`
   (`vibe/app_server/smart_approve/_classifier.py:205-215`,
   `headers["x-affinity"] = affinity_id`), because the standalone
   `complete_once`/`LocalRuntimeAdapterConfig` in
   `vibe/core/llm/completion.py` does **not** bind `affinity_id` by itself
   (`extra_headers` pass through, and `request_headers()` only adds the
   header when an affinity source is provided).

So a fork's OpenAI server mode can carry `x-affinity` on every request by
copying the classifier's pattern — pass
`extra_headers={"x-affinity": <stable conversation id>}` into the
completion config. The header rides the genuine Vibe stack (session
credential, vibe models, real mistral adapter), i.e. the request is
indistinguishable from a Vibe harness request carrying affinity.

**The conversation-identity problem (the one real design issue):** the
OpenAI chat completions API is stateless — no conversation id exists, and
each request re-sends the full history. A stable affinity id must therefore
be **derived from the immutable conversation prefix**: e.g.
`sha256(json(messages[:2]))` — exactly the scheme the community proposed
for `prompt_cache_key` (mistral-vibe issue #1481). Successive turns of one
conversation share their leading messages, so they hash to the same
affinity id and land on the same cache. Truncation/compaction changes the
first messages only when the client rewrites history — acceptable, that is
genuinely a new conversation prefix.

**Unverifiable from here**: whether Mistral's serving side honors
`x-affinity` for these requests. Evidence it does so broadly: a
third-party monitoring plugin for OpenCode users applies "the x-affinity
header workaround used by Mistral Vibe" against the public API with API
keys, and users report improvement. Evidence it is imperfect even for
Vibe: bug #1512 ("stable x-affinity still loses prompt cache"). So the
advantage is probabilistic; the fork gets the *same mechanism*, not a
guarantee.

**Measurement plan before building anything**: identical multi-turn
conversations through (a) azathoth → `vibe-acp`, (b) the fork's server mode
with prefix-hash affinity, (c) plain direct API — comparing cached-token
ratios (usage `cached_input_tokens`; the session protocol carries it, per
issue #1266) and the Vibe budget draw. That settles both the advantage and
the billing bucket empirically.

## The upstream PR strategy — assessment

Proposing an official `vibe-openai-server` mode (entry point + spec next to
`vibe-acp.spec`/`vibe-app-server.spec`, telemetry `agent_entrypoint` already
has a `"programmatic"` literal available) is the *right* way to do this:

- **If accepted**, the mode is a Mistral product surface: ToS-clean by
  definition, and Mistral controls the metering (they can stamp the
  attribution `call_type`/`call_source` as they see fit — including
  routing it to the API allowance). Mistral keeps the affinity benefit:
  their backend gets well-routed, prefix-stable traffic instead of
  replica-bouncing third-party calls; a net win for their GPU story.
- **Alignment signals**: the Dec 1 announcement's accepted path is "Mistral
  harnesses via ACP" — an OpenAI server mode is one step further, so
  acceptance is not a given; the policy suggests they currently do *not*
  want non-harness completions on the Vibe allowance. But the demand is
  documented (opencode/magpie ecosystem switched to `vibe-acp` purely for
  billing; magpie issue #7727 explicitly asks for this shape), and the
  feature is small, contained, and follows their existing entry-point
  pattern.
- **Concrete PR shape**: a `vibe-openai-server` command exposing
  `POST /v1/chat/completions` (JSON + SSE) → `execute_utility_completion`
  with the session credential, the config's model catalogue, honest
  attribution (`agent_entrypoint: "programmatic"`, a dedicated
  `call_type`), and prefix-hash `x-affinity`. Non-interactive, no TUI —
  the same surface azathoth targets, but inside the official CLI.
- **Fallback**: if the PR is rejected or the mode meters to the API
  allowance, the private fork remains technically possible (same code
  paths) but carries the ToS/account risks documented in
  `vibe-fork-openai-server-tos.md`.

## Conclusion

Yes — a fork's OpenAI server mode can carry the same `x-affinity` cache
affinity as the real CLI (the single-completion path supports it via
`extra_headers`; the classifier already does exactly this), with a
prefix-derived conversation id solving the stateless-API problem. The
upstream-PR route is the correct strategy: it converts the gray-zone fork
into an official surface, lets Mistral choose the metering, and gives them
the affinity benefit they claim to care about. Until such a mode exists,
azathoth → `vibe-acp` (with a tools-disabled agent) remains the accepted
path that already carries the affinity header.
