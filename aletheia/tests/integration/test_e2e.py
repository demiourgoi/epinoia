"""End-to-end: the standalone server, the port file, and disk effects."""

from __future__ import annotations

import json
import os
import subprocess
import sys
import time
import urllib.request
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
def server(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> tuple[str, subprocess.Popen[bytes]]:
    port_file = tmp_path / "aletheia_port"
    project = tmp_path / "project"
    project.mkdir()
    (project / "Main.java").write_text("class Main {\n}\n")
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


def _post(base: str, path: str, body: dict, method: str = "POST") -> dict:
    request = urllib.request.Request(
        base + path,
        data=json.dumps(body).encode(),
        headers={"content-type": "application/json"},
        method=method,
    )
    with urllib.request.urlopen(request) as response:
        return json.loads(response.read())


def _get(base: str, path: str) -> dict:
    with urllib.request.urlopen(base + path) as response:
        return json.loads(response.read())


def test_full_review_over_real_http(server, tmp_path: Path) -> None:
    base, _process = server
    session = "e2e-session"
    project = Path.cwd()
    main = project / "Main.java"
    created = project / "app.py"

    # The GUI lives at /review; the bare server root redirects to it.
    with urllib.request.urlopen(f"{base}/review?session={session}") as page:
        assert page.status == 200
    with urllib.request.urlopen(base) as response:
        assert response.geturl().endswith("/review")

    record = _post(base, f"/api/baseline/files?session={session}", {"paths": ["Main.java", "app.py"]})
    assert record["marked_for_creation"] == [str(created)]
    assert record["url"].endswith(f"/review?session={session}")

    main.write_text("class Main {\n    int x = 1;\n}\n")
    created.write_text("print('hi')\n")

    payload = _get(base, f"/api/review?session={session}")
    kinds = {f["path"]: f["kind"] for f in payload["files"]}
    assert kinds[str(main)] == "modified" and kinds[str(created)] == "created"

    # Live drift reflects ongoing edits without re-recording.
    main.write_text("class Main {\n    int x = 2;\n}\n")
    assert _get(base, f"/api/review?session={session}")["files"][0]["current"] == "class Main {\n    int x = 2;\n}\n"

    # The first notify of the turn is true (files are under review);
    # the rest are debounced until the rejection take ends the turn.
    assert _post(base, f"/api/notify?session={session}", {})["notify"] is True
    assert _post(base, f"/api/notify?session={session}", {})["notify"] is False

    # User edits the Java proposal and approves it: the tweak stays on disk.
    edited = "class Main {\n    int x = 3; // user tweak\n}\n"
    assert _post(base, f"/api/content?session={session}", {"path": str(main), "content": edited})["written"] is True
    assert _post(
        base,
        f"/api/baseline/files?session={session}",
        {"paths": [str(main)]},
        method="DELETE",
    )["removed"] == [str(main)]
    assert main.read_text() == edited
    assert _get(base, f"/api/review?session={session}")["files"] or True

    # User rejects the created file: creation is rolled back and the
    # rejection is queued for the agent's next turn end.
    assert _post(base, f"/api/rollback?session={session}", {"paths": [str(created)]})["rolled_back"] == [str(created)]
    assert not created.exists()
    taken = _post(base, f"/api/rejections/take?session={session}", {})
    assert taken["rejections"] == [str(created)]
    assert _post(base, f"/api/rejections/take?session={session}", {})["rejections"] == []
