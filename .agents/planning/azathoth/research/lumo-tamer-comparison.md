# Research: lumo-tamer — an OpenAI-compatible proxy for Proton Lumo

Source: https://github.com/ZeroTricks/lumo-tamer
(investigation requested 2026-12; comparison against the azathoth approach).

## Findings

lumo-tamer is a TypeScript/Node local proxy exposing an OpenAI-compatible
API for Proton's Lumo assistant. Lumo has **no official API**, so the proxy
must reproduce the official web client:

1. **Vendored web-client code.** ~40 files are synced **unchanged** from
   ProtonMail/WebClients (GPLv3) into workspace packages (`packages/lumo`,
   `packages/proton`), adapted with shims (Node fetch adapter, SQLite-backed
   IndexedDB polyfill, CryptoProxy) and 4 patches; `npm run sync-upstream`
   re-syncs. `src/lumo-client/` (`v2-body.ts`, `v2-stream.ts`) speaks
   Lumo's private, end-to-end-encrypted chat protocol exactly like the web
   app.
2. **Auth replicates a Proton login** (`src/auth`, Go helper for
   `login`/`login-captcha`): sign-in via printed URL/QR, tokens encrypted in
   the OS keychain.
3. **Translation layer** (`src/api/`): `/v1/chat/completions` and
   `/v1/responses` routes, `message-converter.ts` OpenAI↔Lumo, SSE
   streaming, API-key middleware, health/metrics routes; experimental tool
   support where the **proxy executes tools locally**.
4. **Conversation persistence/sync** reusing Proton's WebClient store, so
   conversations appear in Lumo's web/mobile apps.
5. Extras: image input (vision), interactive CLI, Docker, Prometheus
   metrics/Grafana.

## Comparison with azathoth / Vibe

Lumo forces the vendored-client approach because it has no programmatic
interface. The Vibe CLI deliberately ships one — `vibe-acp`, an ACP v1
agent server over stdio, sharing the CLI's keyring auth and `.vibe/`
configuration. So everything lumo-tamer must reverse-engineer (protocol,
crypto, auth), Vibe provides officially; azathoth uses that boundary and
the vendoring is unnecessary and undesirable here (fragility, license
mixing, no ToS cover). Notably, lumo-tamer's own README says it will be
ported to Lumo's upcoming official API — the vendored-client approach is a
workaround, not a virtue.

## What azathoth can borrow (feature ideas)

- API-key middleware on the HTTP surface (cheap defense-in-depth even
  localhost-only).
- `/v1/models` route listing the agent's advertised model options.
- Image input (ACP `ImageContentBlock`s; currently rejected).
- Docker packaging and `/metrics`.

## Consequence for azathoth

No architectural change. The borrowable features above are candidates for
future steps; tool bridging stays out of scope by requirement (tools are
disabled by design, in contrast to lumo-tamer's local tool execution).
