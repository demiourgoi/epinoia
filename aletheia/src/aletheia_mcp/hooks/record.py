"""The `pre_tool` recorder hook (`aletheia hook-record`).

Fires before Vibe's built-in `edit`/`write_file` apply a change. The
hook snapshots the target file into the session's baseline *before*
the edit lands, so the review GUI can diff every later state against
the pre-edit content. It also enforces trusted-root containment
(D10): an out-of-tree edit is refused from review (a stderr note for
the user), never blocked — Vibe enforces its own filesystem safety.

Fail-open by contract (`strict = false`): a broken review side-channel
must never block an edit.
"""

from __future__ import annotations

import sys
from pathlib import Path
from urllib.parse import quote

from aletheia_mcp.hooks import http, launcher, payload
from aletheia_mcp.review import roots


def main() -> int:
    hook_payload = payload.read_payload()
    if hook_payload is None:
        return 0
    resolved = payload.resolved_edited_path(hook_payload)
    session = payload.root_session_id(hook_payload)
    cwd = payload.working_dir(hook_payload)
    if resolved is None or session is None:
        return 0

    working_dir = Path(cwd) if cwd else Path.cwd()
    trusted = roots.trusted_root(working_dir)
    if not roots.contains(trusted, resolved):
        print(
            f"aletheia: {resolved} is outside the trusted project root {trusted}; it is not tracked for review.",
            file=sys.stderr,
        )
        return 0

    base_url = launcher.server_url()
    if base_url is None:
        return 0
    result = http.request_json(
        base_url,
        f"/api/baseline/files?session={quote(session, safe='')}",
        method="POST",
        body={"paths": [str(resolved)], "root": str(trusted)},
    )
    if result is None:
        print("aletheia: could not record the review baseline; the edit proceeds unreviewed.", file=sys.stderr)
    return 0


if __name__ == "__main__":  # pragma: no cover
    raise SystemExit(main())
