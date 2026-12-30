"""Unit tests: the one-shot JSON helper, against a real loopback server."""

from __future__ import annotations

import json
import threading
from collections.abc import Iterator
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import pytest

from aletheia_mcp.hooks import http


class _Handler(BaseHTTPRequestHandler):
    """Answers per path: /ok with 200 JSON, /missing with 404 JSON, /broken with 500."""

    def _reply(self, status: int, body: dict) -> None:
        payload = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("content-type", "application/json")
        self.send_header("content-length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def do_POST(self) -> None:
        if self.path == "/ok":
            self._reply(200, {"done": True})
        elif self.path == "/missing":
            self._reply(404, {"error": "not in the baseline"})
        else:
            self._reply(500, {"error": "boom"})

    def log_message(self, *_args: object) -> None:
        pass


@pytest.fixture
def base_url() -> Iterator[str]:
    server = ThreadingHTTPServer(("127.0.0.1", 0), _Handler)
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        yield f"http://127.0.0.1:{server.server_port}"
    finally:
        server.shutdown()
        server.server_close()


def test_success_returns_the_parsed_body(base_url: str) -> None:
    assert http.request_json(base_url, "/ok") == {"done": True}


def test_error_status_returns_none_by_default(base_url: str) -> None:
    assert http.request_json(base_url, "/missing") is None
    assert http.request_json(base_url, "/broken") is None


def test_tolerated_status_returns_the_error_body(base_url: str) -> None:
    result = http.request_json(base_url, "/missing", ok_statuses=(404,))
    assert result == {"error": "not in the baseline"}


def test_non_tolerated_status_still_returns_none(base_url: str) -> None:
    assert http.request_json(base_url, "/broken", ok_statuses=(404,)) is None
    assert http.request_json(base_url, "/missing", ok_statuses=(500,)) is None


def test_unreachable_server_returns_none() -> None:
    # Port 1 is closed on loopback; nothing listens there.
    assert http.request_json("http://127.0.0.1:1", "/ok") is None
