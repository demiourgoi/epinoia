# Research: how the Vibe CLI talks to the Mistral API, and whether to fork it into an OpenAI server

Source: https://github.com/mistralai/mistral-vibe (cloned at commit of
2026-12; Apache-2.0 licensed).

## Findings — the "special way" Vibe requests are identified

There is no secret endpoint or private protocol. Vibe calls the **public,
standard Mistral API** — `https://api.mistral.ai/v1` chat/completions through
the official `mistralai` SDK (`harness/runtimes/python/.../vibe/adapters/mistral.py`
builds `Mistral(api_key=..., server_url=...)`; defaults in
`vibe/core/config/_defaults.py` and `vibe/core/config/vibe_schema.py`).
Three things mark the traffic as Vibe's:

1. **Request-body `metadata` (the attribution channel).** Every completion
   carries a `TelemetryRequestMetadata` object
   (`vibe/core/telemetry/build_metadata.py`,
   `vibe/app_server/_completion_attribution.py`): `call_source: "vibe_code"`,
   `call_type` (`main_call` / `secondary_call` / `smart_approve` /
   `title_generation` / ...), `agent_entrypoint` (cli/acp/...),
   `agent_version`, `client_name`/`client_version`, `os`/`arch`/`os_version`,
   `session_id`/`parent_session_id`, `message_id`, `user_plan`,
   `auth_mechanism`, `credential_source`, `host_kind: "local"`. The code
   calls this "the attribution ridden by the provider request itself" — it
   is how Mistral's backend distinguishes and meters Vibe traffic in its
   data marts.
2. **Vibe-specific model aliases.** The default model catalogue includes
   e.g. `mistral-vibe-cli-latest` (Medium 3.5) alongside standard
   `mistral-large-4-0` — model names only served to Vibe sessions.
3. **The account credential.** Either a `MISTRAL_API_KEY` (ordinary La
   Plateforme key) **or** a browser-OIDC sign-in session token from
   console.mistral.ai/chat.mistral.ai stored in the OS keyring
   (`vibe/app_server/_platform_credentials.py` — `Authorization: Bearer
   <token>`, plus tenant headers when applicable). Vibe plan limits (free
   tier etc.) attach to the signed-in account, not to a special key.
   A `User-Agent: Mistral-Vibe/<version>` header rides HTTP requests for
   telemetry.

So "billed with the vibe API key" really means: the request runs under the
user's Mistral account credential, with vibe attribution metadata and
vibe model aliases — all client-supplied, none of it a cryptographic
handshake.

## Should we fork Vibe to expose an OpenAI server proxying the same API?

**Assessment: not worth it; no fork needed to get the outcome.**

- **Technically feasible**: the CLI is Apache-2.0 and self-contained
  (Rust harness + Python runtime vendored in-tree). A fork could mount an
  HTTP server that calls the internal completion path with the session
  credential and vibe metadata. Cost: building/maintaining a fork of a
  fast-moving CLI (Rust `maturin` backend, frequent releases), permanent
  rebase lag, and re-implementing what azathoth already does.
- **Unnecessary for billing attribution**: using the official `vibe-acp`
  (as azathoth does) keeps the entire Vibe stack — sign-in credential,
  vibe model aliases, and the CLI's own attribution metadata — because
  requests still originate from Vibe's agent runtime. Proxying OpenAI
  clients through azathoth→`vibe-acp` already yields exactly "requests the
  Mistral backend sees and bills as Vibe usage".
- **If only direct model access is wanted** (no agent harness): the public
  Mistral API at `api.mistral.ai/v1` is already OpenAI-compatible; pointing
  clients at it with `MISTRAL_API_KEY` needs no fork. The unique value of
  Vibe is the agent harness (tools, skills, compaction) — precisely what
  azathoth surfaces through ACP.
- **Risk to flag**: hand-crafting vibe attribution metadata on non-vibe
  traffic (a "thin fork" that only stamps `call_source: vibe_code`) would be
  client-side spoofing of Mistral's metering — fragile, against the spirit
  of the terms of service, and unnecessary given the ACP route.

## Consequence for azathoth

No change: the current design (OpenAI ↔ azathoth ↔ ACP ↔ `vibe-acp`) is
both the supported and the billing-equivalent path. A future
`AZATHOTH_ACP_COMMAND` pointing at a CLI-fork build remains possible
without any azathoth changes.
