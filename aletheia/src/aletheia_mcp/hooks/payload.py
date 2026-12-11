"""Vibe hook payload parsing (stdlib only).

Every hook receives one JSON object on stdin: `session_id`,
`parent_session_id`, `transcript_path`, `cwd`, `hook_event_name`, plus
per-event fields. Two derivations matter here:

- the **root session id** (`parent_session_id` or `session_id`):
  subagents get their own `session_id` with the parent's id attached,
  and the hook payload carries only one level of parent, so the main
  agent's id is the root for the whole conversation tree. Keying
  baselines by it gives the parent and all its subagents one shared
  review (D6).
- the **edited path**: the built-in `edit`/`write_file` tools name the
  file `file_path`; tolerant fallbacks cover other spellings without
  ever crashing the hook.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import Any


def read_payload() -> dict[str, Any] | None:
    """Parse the hook payload from stdin; `None` when absent or malformed."""
    try:
        data = sys.stdin.read()
        payload = json.loads(data) if data.strip() else None
    except OSError, ValueError:
        return None
    return payload if isinstance(payload, dict) else None


def root_session_id(payload: dict[str, Any]) -> str | None:
    """The conversation tree's root session id (namespacing, not auth)."""
    parent = payload.get("parent_session_id")
    if isinstance(parent, str) and parent.strip():
        return parent
    session = payload.get("session_id")
    if isinstance(session, str) and session.strip():
        return session
    return None


def session_id(payload: dict[str, Any]) -> str | None:
    """The hook invocation's own session id."""
    session = payload.get("session_id")
    return session if isinstance(session, str) and session.strip() else None


def working_dir(payload: dict[str, Any]) -> str | None:
    """The session's working directory (`cwd`)."""
    cwd = payload.get("cwd")
    return cwd if isinstance(cwd, str) and cwd.strip() else None


def tool_input(payload: dict[str, Any]) -> dict[str, Any]:
    """The tool call's arguments (`tool_input`, post-rewrite for post_tool)."""
    value = payload.get("tool_input")
    return value if isinstance(value, dict) else {}


def edited_path(payload: dict[str, Any]) -> str | None:
    """The file the built-in edit tool is about to change, if named."""
    for key in ("file_path", "path", "filename"):
        value = tool_input(payload).get(key)
        if isinstance(value, str) and value.strip():
            return value
    return None


def resolved_edited_path(payload: dict[str, Any]) -> Path | None:
    """The edited path, absolute and symlink-resolved.

    The recorder and the cleanup hook must send the same spelling of
    the file (the store is keyed by resolved path), and the server
    resolves relative paths against *its* working directory, not the
    hook's — so resolution belongs here.
    """
    path = edited_path(payload)
    if path is None:
        return None
    cwd = working_dir(payload)
    base = Path(cwd) if cwd else Path.cwd()
    candidate = Path(path).expanduser()
    return candidate.resolve() if candidate.is_absolute() else (base / candidate).resolve()
