"""The `post_agent` rejection-feedback hook (`aletheia hook-review`).

Fires at the end of every assistant turn with no pending tool calls.
The hook takes the session's pending GUI rejections (one POST, which
also ends the turn: it resets the once-per-turn notify flag) and, when
there are any, denies the turn so Vibe injects the reason as a new user
message asking the agent to retry.

The reason is self-contained — it may be the only thing the agent sees:
the rejected files, the fact that they were rolled back on disk, the
review URL, and the phrasing that the rejection came from an earlier
turn's review (it is injected as a user message, so it must not sound
like the user typed it mid-conversation).

Timing skew is inherent (D11): a rejection made while the agent is idle
is delivered at the next turn end. The retry cap is 3 per turn, shared
with `post_llm` hooks; each rejection costs one retry of its own turn,
which is convergent. A failed hook means Vibe accepts the answer with a
warning — fail-open is the right failure mode here.
"""

from __future__ import annotations

import json
from urllib.parse import quote

from aletheia_mcp.hooks import http, launcher, payload


def main() -> int:
    hook_payload = payload.read_payload()
    if hook_payload is None:
        return 0
    session = payload.root_session_id(hook_payload)
    if session is None:
        return 0

    base_url = launcher.server_url()
    if base_url is None:
        return 0
    result = http.request_json(base_url, f"/api/rejections/take?session={quote(session, safe='')}", method="POST")
    if result is None:
        return 0
    rejections = result.get("rejections")
    if not isinstance(rejections, list) or not rejections:
        return 0

    files = "\n".join(f"- {path}" for path in rejections)
    reason = (
        "Review feedback from the Aletheia change review (an earlier turn):\n"
        "The user rejected these files in the review GUI, and they were "
        f"rolled back to their pre-change content on disk:\n{files}\n"
        f"Read the current file content before editing again, and re-do the "
        "rejected work in line with the review decision. "
        f"Review URL: {result.get('url')}"
    )
    print(json.dumps({"decision": "deny", "reason": reason}))
    return 0


if __name__ == "__main__":  # pragma: no cover
    raise SystemExit(main())
