# Research: forking the Vibe CLI to expose an OpenAI chat completions API — feasibility and terms-of-service analysis

Requested after the observation that azathoth's route makes Vibe *act like
an agent* (tool attempts, agent turn structure) when the goal is a plain
chat completions API billed against the Vibe allowance.

## 1. Why the current route behaves like an agent — and the config-level fix

Through `vibe-acp`, prompts run through the full Vibe agent harness: turn
loop, system prompt with tool descriptions, permission gating. Even with
azathoth denying every tool request client-side, the model still *sees* the
tool catalog and may attempt tool calls (denied → retry loops → wasted
tokens and odd replies).

The officially supported fix is server-side, in Vibe's own configuration:
`.vibe/agents/*.toml` supports `enabled_tools`/`disabled_tools` (documented
in the bundled Vibe skill, `vibe/plugins/builtins/vibe/skills/vibe/SKILL.md`
§tools; the azathoth README already sketches this). Defining an agent with
`enabled_tools = []` removes the tools from the model's context entirely —
no tool attempts, no permission round-trips: a pure conversational agent.
The harness still makes small background calls (session titles, occasional
compaction), but no tool loop. This keeps usage inside Mistral's accepted
path while removing the behavior the user objected to.

## 2. Fork feasibility — what the code offers

Investigated in https://github.com/mistralai/mistral-vibe (Apache-2.0,
cloned 2026-12). Everything needed for a non-agent OpenAI server exists as
reusable, headless Python:

- **Single-completion primitive**: `vibe/core/llm/utility_completion.py`
  (`run_utility_completion`) and the harness's
  `execute_utility_completion`
  (`harness/runtimes/python/.../vibe/_utility_completion.py`) run one
  completion with no agent loop — model selection, retry budgets,
  attribution metadata and streaming (delta observers in
  `adapters/mistral.py`) included.
- **Credential machinery**: `vibe/core/platform_auth` resolves the signed-in
  OIDC session token from the OS keyring (or the API key), outside any TUI;
  `ProviderCredentialService` shows the pattern.
- **Attribution**: `build_request_metadata` produces the request `metadata`
  (`call_source: "vibe_code"`, `call_type`, entrypoint...) that rides the
  provider request.
- **Packaging**: the CLI already ships multiple Python entry points
  (`vibe-acp.spec`, `vibe-app-server.spec` in `pyinstaller/`); a fork would
  add a `vibe-openai-server` entry point running a localhost HTTP server
  mapping OpenAI `/v1/chat/completions` → `execute_utility_completion` with
  the session credential and the config's model catalogue.

So a fork is **technically straightforward** — a thin HTTP layer plus an
entry point; the hard parts (protocol, auth, streaming, retries) are all
reused. Estimated effort: days. Maintenance: permanent rebase of a
fast-moving Rust+Python codebase, or vendoring of just the Python runtime
package (`mistralai_vibe_local_harness` + `vibe/core`), which drifts with
the wire protocol.

## 3. Terms-of-service analysis

Sources: Mistral Commercial ToS §2.2/§11.3 (legal.mistral.ai/terms/
commercial-terms-of-service), Usage Policy (legal.mistral.ai/terms/
usage-policy), docs.mistral.ai/admin/billing-usage/subscriptions, and
Mistral's official announcement "[Vibe Update] Vibe Allowance Changes"
(r/MistralAI, 2026-11-23, effective 2026-12-01).

**License**: Apache-2.0 — forking and modifying the CLI is permitted as a
matter of copyright; distributing a fork requires license/NOTICE
preservation. No license problem.

**Service terms** — the decisive context is the Dec 1, 2026 policy:

- "Usage made through non-Mistral products, such as third-party coding
  tools and harnesses, counts toward the API monthly usage." (docs) —
  that is the user's €25 bucket; the €255 Vibe allowance is for the
  **Mistral harness**.
- "The use of Mistral harnesses via ACP with third-party tools is
  accepted." (announcement) — azathoth's route is the explicitly accepted
  one.

A fork exposing raw chat completions would make Mistral meter non-harness
usage against the Vibe allowance. The requests would carry genuine
Mistral-harness metadata (they run Mistral's own code with the session
credential), so nothing is *falsified* — but the arrangement's purpose is
to route usage Mistral has explicitly assigned to the API allowance into the
Vibe allowance. Clause exposure:

- **§2.2(a)** (compliance with "any of our policies"): the Dec 1 allowance
  policy is such a policy; a fork's usage pattern (raw completions, no
  agent turns, no tool use) is exactly what the policy routes to the API
  bucket, and Mistral demonstrably polices this boundary.
- **§2.2(f)** ("interfering with, circumventing, or bypassing" mechanisms):
  written for security/moderation, but allowance metering is plausibly a
  "mechanism" a hostile reading could extend to; the Usage Policy's
  "circumvent security protections" is narrower (safety filters).
- **§11.3**: suspension/termination for breach of Terms or policies — the
  practical risk: account suspension, not just re-bucketing.
- Not engaged for a personal localhost fork: §2.2(h) (no key/account
  transfer to third parties) and §2.2(i) (no integrating Vibe into products
  offered to third parties) — provided the fork stays personal and is not
  shared or hosted for others.

Detection is trivial for Mistral (call patterns, entrypoint, absence of
agent structure), and the community reaction to the Dec 1 change shows this
cat-and-mouse is expected ("are we really going to start playing the game of
mimicking how Vibe calls the API?"). A fork would lose that game eventually
— Mistral can change the metering signal at any time and the fork must
track it.

## 4. Conclusion

- **Recommended**: stay on the accepted path — azathoth → `vibe-acp` — and
  remove the agent behavior with Vibe's own `enabled_tools = []` agent
  configuration (no fork, no ToS exposure, explicitly accepted usage,
  directly fixes the "tries to use its tools" complaint).
- **Not recommended**: the fork. Feasible in days, but it exists to bill
  non-harness usage against the Vibe allowance, which Mistral's Dec 1,
  2026 policy explicitly assigns to the API allowance; the exposure is
  §2.2(a)/(f) with account-suspension risk under §11.3, and the metering
  arms race is unwinnable long-term.
- If raw chat completions (no harness at all) are ever acceptable, the
  honest route is the public API with `MISTRAL_API_KEY` — billed to the API
  allowance by Mistral's own rule.
