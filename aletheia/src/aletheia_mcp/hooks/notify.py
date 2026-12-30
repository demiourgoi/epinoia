"""The `post_tool` notifier hook (`aletheia hook-notify`).

Fires after the built-in `edit`/`write_file` tool body ran. Two jobs:

- **Phantom cleanup (D3):** `pre_tool` fires before the approval prompt,
  so a baseline can exist for a file the tool never changed. When the
  tool failed (`tool_status == "failure"`), the just-recorded entry is
  deleted. An approval-prompt denial fires no hook at all; the GUI
  treats unchanged-since-baseline entries as ignorable instead.
- **The review URL, once per turn (D4):** on success, the server says
  whether this is the turn's first notify-worthy edit, and only then
  does the hook emit a `system_message` for the user. Model-facing
  context is injected once by the `session_start` hook instead.

Fail-open by contract: any failure is a stderr note, never a block.
"""

from __future__ import annotations

import json
import sys
from urllib.parse import quote

from aletheia_mcp.hooks import http, launcher, payload


def main() -> int:
    hook_payload = payload.read_payload()
    if hook_payload is None:
        return 0
    resolved = payload.resolved_edited_path(hook_payload)
    session = payload.root_session_id(hook_payload)
    if resolved is None or session is None:
        return 0

    base_url = launcher.server_url()
    if base_url is None:
        return 0
    encoded = quote(session, safe="")

    if hook_payload.get("tool_status") == "failure":
        # Phantom cleanup is idempotent: a 404 means the entry was never
        # recorded (out-of-tree refusal, or the server was down at
        # pre_tool time) — the desired end state, not a failure.
        result = http.request_json(
            base_url,
            f"/api/baseline/files?session={encoded}",
            method="DELETE",
            body={"paths": [str(resolved)]},
            ok_statuses=(404,),
        )
        if result is None:
            print("aletheia: could not clean up the baseline after a failed edit.", file=sys.stderr)
        return 0

    result = http.request_json(base_url, f"/api/notify?session={encoded}", method="POST")
    if result is None:
        return 0
    if result.get("notify") is True:
        url = result.get("url")
        message = f"Aletheia: review the agent's changes at {url}"
        print(json.dumps({"system_message": message}))
    return 0


if __name__ == "__main__":  # pragma: no cover
    raise SystemExit(main())
