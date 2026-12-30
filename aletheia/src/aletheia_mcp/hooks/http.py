"""One-shot HTTP helpers for the hooks (stdlib only).

Each hook makes at most one request and must never hang the edit it
observes: short timeouts, JSON in, JSON out, and `None` on any failure
(the caller fails open). A caller that treats an error status as a
reached-server answer (an idempotent cleanup, say) lists it in
`ok_statuses` and gets its JSON body instead of `None`.
"""

from __future__ import annotations

import json
import urllib.error
import urllib.request
from collections.abc import Collection
from typing import Any

REQUEST_TIMEOUT_SECS = 10.0


def request_json(
    base_url: str,
    path: str,
    method: str = "POST",
    body: dict[str, Any] | None = None,
    *,
    ok_statuses: Collection[int] = (),
) -> dict[str, Any] | None:
    """A JSON request to the review server; `None` on any failure.

    urllib raises `HTTPError` for error statuses. A status listed in
    `ok_statuses` is not a failure: the server was reached and answered,
    so its JSON body is returned (`{}` when the body is not a JSON
    object). Transport errors and non-tolerated statuses return `None`.
    """
    data = json.dumps(body or {}).encode()
    headers = {"content-type": "application/json"}
    request = urllib.request.Request(base_url + path, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(request, timeout=REQUEST_TIMEOUT_SECS) as response:
            parsed = json.loads(response.read())
            return parsed if isinstance(parsed, dict) else None
    except urllib.error.HTTPError as error:
        if error.code not in ok_statuses:
            return None
        try:
            parsed = json.loads(error.read())
        except ValueError:
            return {}
        return parsed if isinstance(parsed, dict) else {}
    except OSError, urllib.error.URLError, ValueError:
        return None
