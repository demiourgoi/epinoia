"""One-shot HTTP helpers for the hooks (stdlib only).

Each hook makes at most one request and must never hang the edit it
observes: short timeouts, JSON in, JSON out, and `None` on any failure
(the caller fails open).
"""

from __future__ import annotations

import json
import urllib.error
import urllib.request
from typing import Any

REQUEST_TIMEOUT_SECS = 10.0


def request_json(
    base_url: str,
    path: str,
    method: str = "POST",
    body: dict[str, Any] | None = None,
) -> dict[str, Any] | None:
    """A JSON request to the review server; `None` on any failure."""
    data = json.dumps(body or {}).encode()
    headers = {"content-type": "application/json"}
    request = urllib.request.Request(base_url + path, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(request, timeout=REQUEST_TIMEOUT_SECS) as response:
            parsed = json.loads(response.read())
            return parsed if isinstance(parsed, dict) else None
    except OSError, urllib.error.URLError, ValueError:
        return None
