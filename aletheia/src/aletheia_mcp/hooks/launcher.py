"""Find or relaunch the machine-wide review server (stdlib only).

The port file is a cache, never truth: every hook health-checks the
recorded port, and a dead server is relaunched under an exclusive lock
next to the port file, so two hooks racing to start the server are safe
— the loser re-checks and finds the winner's server.

The launch detaches in a new session (`start_new_session=True`, i.e.
`setsid(2)`): the Vibe hook contract kills whatever a hook leaves in
the background when the hook exits, and only a process in its own
session survives it. The child's stdio is redirected to `/dev/null` so
it never holds the hook's pipes. Windows has no sessions concept here;
the launcher refuses with a message instead of pretending (fail-open).
"""

from __future__ import annotations

import json
import subprocess
import sys
import time
import urllib.error
import urllib.request
from collections.abc import Sequence
from typing import IO

from aletheia_mcp import ports

HEALTH_TIMEOUT_SECS = 2.0
LAUNCH_TIMEOUT_SECS = 20.0
POLL_INTERVAL_SECS = 0.05

LaunchCommand = Sequence[str]


def is_healthy(base_url: str) -> bool:
    """True when the server at `base_url` answers `GET /api/health`."""
    try:
        with urllib.request.urlopen(f"{base_url}/api/health", timeout=HEALTH_TIMEOUT_SECS) as response:
            body = json.loads(response.read())
            return bool(response.status == 200 and body.get("status") == "ok")
    except OSError, urllib.error.URLError, ValueError:
        return False


def server_url(launch_command: LaunchCommand | None = None) -> str | None:
    """The base URL of a healthy review server, launching one if needed.

    Returns `None` when no server can be reached: callers fail open (a
    review side-channel must never block an edit), writing a diagnostic
    to stderr themselves.
    """
    port = ports.read_port()
    if port is not None and is_healthy(f"http://127.0.0.1:{port}"):
        return f"http://127.0.0.1:{port}"
    try:
        return _relaunch(launch_command)
    except OSError as error:
        print(f"aletheia: could not ensure the review server: {error}", file=sys.stderr)
        return None


def _relaunch(launch_command: LaunchCommand | None) -> str | None:
    if sys.platform == "win32":
        print(
            "aletheia: the review server launcher is not supported on Windows.",
            file=sys.stderr,
        )
        return None
    lock = _exclusive_lock(ports.lock_file())
    if lock is None:
        # Another hook is launching the server; wait for its result.
        return _await_health()
    with lock:
        port = ports.read_port()
        if port is not None and is_healthy(f"http://127.0.0.1:{port}"):
            return f"http://127.0.0.1:{port}"  # the lock holder's server, already up
        _spawn_daemon(launch_command)
        return _await_health()


def _spawn_daemon(launch_command: LaunchCommand | None) -> None:
    command: list[str] = (
        list(launch_command)
        if launch_command
        else [
            sys.executable,
            "-m",
            "aletheia_mcp.main",
            "serve",
        ]
    )
    subprocess.Popen(  # noqa: S603 - launching our own console entry point
        command,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
        close_fds=True,
    )


def _await_health(timeout: float | None = None) -> str | None:
    # The module attribute is read at call time, so tests (and callers)
    # can bound the wait without patching the function default.
    deadline = time.monotonic() + (LAUNCH_TIMEOUT_SECS if timeout is None else timeout)
    while time.monotonic() < deadline:
        port = ports.read_port()
        if port is not None:
            base = f"http://127.0.0.1:{port}"
            if is_healthy(base):
                return base
        time.sleep(POLL_INTERVAL_SECS)
    print(
        "aletheia: the review server did not become healthy in time; edits proceed unreviewed.",
        file=sys.stderr,
    )
    return None


def _exclusive_lock(path: object) -> IO[str] | None:
    """An exclusively locked file object, or `None` when someone else holds it.

    The lock file is never deleted: deleting it would let two processes
    hold two different "exclusive" locks on the same name.
    """
    import fcntl

    handle = open(str(path), "w")  # noqa: SIM115 - held for the caller's scope
    try:
        fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        handle.close()
        return None
    return handle
