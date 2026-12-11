"""The machine-wide port file: how hooks find the review server.

One port file per machine (`~/.aletheia_port` by default, overridable
with `ALETHEIA_PORT_FILE`) means at most one review server per user,
shared across all projects and Vibe sessions — correct, because
baselines are session-scoped, not project-scoped, and the server is a
stateless-with-respect-to-projects dispatcher.

The file is a cache, never truth: readers must health-check the server
and relaunch it when dead (see `hooks/launcher.py`). It is written by
the server process itself with an atomic replace, and it is never
deleted on shutdown — shutdown code does not run on SIGKILL, crash, or
laptop sleep, so a stale file is a normal state, not an error.

This module is standard-library only: the lean hook entry points import
it (D9).
"""

from __future__ import annotations

import os
from pathlib import Path

DEFAULT_PORT_FILE = ".aletheia_port"
ENV_PORT_FILE = "ALETHEIA_PORT_FILE"


def port_file() -> Path:
    """The port file path (`ALETHEIA_PORT_FILE` overrides the default)."""
    configured = os.environ.get(ENV_PORT_FILE)
    if configured:
        return Path(configured).expanduser()
    return Path.home() / DEFAULT_PORT_FILE


def lock_file() -> Path:
    """The lock file guarding server relaunches (next to the port file)."""
    return port_file().with_name(port_file().name + ".lock")


def read_port() -> int | None:
    """The recorded port, or `None` when absent or malformed.

    A returned port is a hint only: health-check before use."""
    try:
        text = port_file().read_text(encoding="utf-8").strip()
    except OSError:
        return None
    try:
        port = int(text)
    except ValueError:
        return None
    return port if 0 < port < 65536 else None


def write_port(port: int) -> None:
    """Record the port with an atomic replace, so a concurrent reader
    never sees a torn file."""
    target = port_file()
    tmp = target.with_name(target.name + f".{os.getpid()}.tmp")
    tmp.write_text(f"{port}\n", encoding="utf-8")
    os.replace(tmp, target)


def base_url(host: str = "127.0.0.1") -> str:
    """The server base URL for the recorded port (no trailing slash)."""
    return f"http://{host}:{read_port()}"


def review_url(session: str, host: str = "127.0.0.1") -> str | None:
    """The review URL for a root session, or `None` without a port."""
    if read_port() is None:
        return None
    from urllib.parse import quote

    return f"{base_url(host)}/review?session={quote(session)}"
