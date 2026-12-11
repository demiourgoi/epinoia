"""A real standalone `aletheia serve` process for integration tests."""

from __future__ import annotations

import json
import os
import subprocess
import sys
import time
import urllib.request
from collections.abc import Generator
from pathlib import Path

import pytest


def _wait_healthy(base: str, timeout: float = 15.0) -> None:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        try:
            with urllib.request.urlopen(f"{base}/api/health", timeout=1) as response:
                if json.loads(response.read())["status"] == "ok":
                    return
        except OSError:
            time.sleep(0.1)
    msg = f"server at {base} did not become healthy"
    raise AssertionError(msg)


@pytest.fixture
def server(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Generator[tuple[str, subprocess.Popen[bytes]]]:
    """A detached `aletheia serve` on a free port, plus its port file.

    The project directory (`Path.cwd()` after the fixture) is empty at
    start; each test writes its own files.
    """
    port_file = tmp_path / "aletheia_port"
    project = tmp_path / "project"
    project.mkdir()
    monkeypatch.setenv("ALETHEIA_PORT_FILE", str(port_file))
    env = dict(os.environ, ALETHEIA_PORT_FILE=str(port_file))
    process = subprocess.Popen(
        [sys.executable, "-c", "from aletheia_mcp.main import app; app([])"],
        cwd=project,
        env=env,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )
    try:
        deadline = time.monotonic() + 15.0
        while time.monotonic() < deadline:
            if port_file.exists() and port_file.read_text().strip().isdigit():
                break
            if process.poll() is not None:
                msg = "server exited early"
                raise AssertionError(msg)
            time.sleep(0.1)
        else:
            msg = "port file was not written"
            raise AssertionError(msg)
        base = f"http://127.0.0.1:{port_file.read_text().strip()}"
        _wait_healthy(base)
        monkeypatch.chdir(project)
        yield base, process
    finally:
        process.terminate()
        process.wait(timeout=10)
