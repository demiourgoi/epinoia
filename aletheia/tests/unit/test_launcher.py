"""Unit tests: the port file helpers and the launcher's lifecycle."""

from __future__ import annotations

import fcntl
import json
import threading
from collections.abc import Iterator
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

import pytest

from aletheia_mcp import ports
from aletheia_mcp.hooks import launcher


class _HealthHandler(BaseHTTPRequestHandler):
    def do_GET(self) -> None:
        body = json.dumps({"status": "ok"}).encode()
        self.send_response(200)
        self.send_header("content-type", "application/json")
        self.send_header("content-length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *_args: object) -> None:
        pass


@pytest.fixture
def port_file(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Path:
    target = tmp_path / "aletheia_port"
    monkeypatch.setenv("ALETHEIA_PORT_FILE", str(target))
    return target


@pytest.fixture
def http_server() -> Iterator[ThreadingHTTPServer]:
    server = ThreadingHTTPServer(("127.0.0.1", 0), _HealthHandler)
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        yield server
    finally:
        server.shutdown()
        server.server_close()


def test_port_file_roundtrip(port_file: Path) -> None:
    assert ports.read_port() is None
    ports.write_port(8417)
    assert ports.read_port() == 8417
    assert ports.lock_file().name == "aletheia_port.lock"
    assert ports.base_url() == "http://127.0.0.1:8417"
    assert ports.review_url("s 1") == "http://127.0.0.1:8417/review?session=s%201"


def test_read_port_rejects_garbage(port_file: Path) -> None:
    port_file.write_text("not-a-port\n")
    assert ports.read_port() is None
    port_file.write_text("99999\n")
    assert ports.read_port() is None


def test_server_url_uses_healthy_recorded_server(port_file: Path, http_server) -> None:
    ports.write_port(http_server.server_port)
    assert launcher.server_url() == f"http://127.0.0.1:{http_server.server_port}"


def test_server_url_relaunches_dead_server(port_file: Path, http_server, monkeypatch: pytest.MonkeyPatch) -> None:
    port_file.write_text("1\n")  # nothing healthy there

    def fake_spawn(command: object) -> None:
        ports.write_port(http_server.server_port)  # the "relaunched" server

    monkeypatch.setattr(launcher, "_spawn_daemon", fake_spawn)
    assert launcher.server_url() == f"http://127.0.0.1:{http_server.server_port}"


def test_server_url_fails_open_when_launch_fails(port_file: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    port_file.write_text("1\n")
    monkeypatch.setattr(launcher, "_spawn_daemon", lambda command: None)
    monkeypatch.setattr(launcher, "LAUNCH_TIMEOUT_SECS", 0.2)
    assert launcher.server_url() is None


def test_lock_is_exclusive(port_file: Path) -> None:
    with open(ports.lock_file(), "w") as held:
        fcntl.flock(held, fcntl.LOCK_EX)
        assert launcher._exclusive_lock(ports.lock_file()) is None
