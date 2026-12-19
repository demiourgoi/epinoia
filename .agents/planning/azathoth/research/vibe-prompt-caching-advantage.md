# Research: does the Vibe CLI get better prompt caching (or other API advantages) than third-party clients?

Investigation requested to test the Reddit rumors of a technical reason for
the Vibe-allowance policy, against the suspicion that the ToS is "just
marketing".

## Findings — there is a real technical kernel: the `x-affinity` header

**In the Vibe source** (mistralai/mistral-vibe):

- Every model request carries a custom **`x-affinity` HTTP header** set to
  the conversation family's root session id
  (`harness/runtimes/python/.../vibe/_runtime_config.py:616-623`:
  `request_headers()` injects `headers["x-affinity"] = affinity_id`,
  overriding any configured value; also
  `vibe/app_server/smart_approve/_classifier.py:211-213`).
- The code names this the "session family's **cache affinity**" and the
  derivation's "late-bound **cache-routing identity**"
  (`vibe/app_server/_completion_attribution.py`), and warns that losing it
  makes sessions "lose both request metadata and the session family's cache
  affinity" (`_unified_harness_backend_adapter.py`). In other words: Vibe
  pins a conversation's requests to the same backend cache.
- Notably, Vibe's Mistral adapter does **not** send the public
  `prompt_cache_key` parameter (community-verified: mistralai/mistral-vibe
  issues #1481 and discussion #680) — `x-affinity` is its mechanism.

**Public API surface** (docs.mistral.ai, prompt-caching page):

- Prompt caching is prefix-based; cached tokens bill at **10%** of input
  price; the documented way for clients to raise hits is
  **`prompt_cache_key`**. Third-party clients on `api.mistral.ai` get
  *implicit* caching only, which the community measured as unreliable
  (55% on mistral-large-latest, 0% on mistral-medium-3.5 in one report).

**Community measurements** (r/MistralAI, mistral-vibe GitHub issues):

- A long-agent-session comparison measured cache bouncing on
  `api.mistral.ai`: "cache drops from 99% to 0% within 2-5 seconds of a
  clean hit — backend replica bouncing and KV eviction, not TTL"; the same
  test noted the monitoring plugin "supports the x-affinity header
  workaround used by Mistral Vibe to improve session affinity". On
  OpenCode Go's backend the same sessions held 98-99.3% cache.
- With the public `prompt_cache_key`, a third-party client measured
  90-95% hit rates — so most of the gap is closable by any client.
- Vibe itself is *not* immune: bug reports #1512/#1561 ("stable x-affinity
  still loses prompt cache", "serving-side cache misses burned my $150 Vibe
  Code allowance") and third-party analysis (forge issue #978, ~47% cache
  hit measured inside Vibe) show the serving side misses caches for Vibe
  users too, and vibe's own `/status` once ignored the cached-token
  discount (#1266).

## Conclusion — kernel of truth, mostly policy

1. **Technical kernel**: `x-affinity` is real, undocumented on the public
   API, and plausibly gives Vibe multi-turn sessions better backend
   replica/KV-cache affinity than an implicit-caching third-party client —
   this is what the Reddit rumors picked up.
2. **But it is not an exclusive Vibe superpower**: the public
   `prompt_cache_key` reaches 90-95% hit rates when used, and Vibe's own
   users suffer cache-miss streaks (open bugs). A third-party harness that
   sends `prompt_cache_key` and keeps an append-only prompt can be as
   cache-efficient as Vibe — the community's measurements say exactly that.
3. **The allowance split is therefore mostly business policy, not
   engineering necessity**: the announcement's "GPU capacity" rationale is
   weak given that well-cached third-party clients can consume less GPU per
   unit of work than Vibe itself does on a bad cache day. What the policy
   actually protects is the subscription's tie to Mistral's own products.

## Consequence for azathoth

None required — routing through `vibe-acp` means requests carry Vibe's own
`x-affinity`, inheriting whatever affinity advantage exists. For direct-API
users (the €25 path), sending `prompt_cache_key` with a stable
conversation id is the documented way to approach Vibe-like cache
behavior.
