import json
from pathlib import Path

import pytest
from starlette.testclient import TestClient

from aletheia_mcp.review.service import get_service
from aletheia_mcp.web.app import DIST_DIR, create_app
from tests.conftest import SESSION


@pytest.fixture
def client(service) -> TestClient:
    # The LoopbackGuard only serves loopback hosts, so the test client
    # must speak from one.
    return TestClient(create_app(), base_url="http://127.0.0.1")


def _record(client: TestClient, paths: list[str], session: str = SESSION, root: str | None = None) -> object:
    body: dict[str, object] = {"paths": paths}
    if root is not None:
        body["root"] = root
    return client.post(f"/api/baseline/files?session={session}", json=body)


def test_health(client: TestClient) -> None:
    resp = client.get("/api/health")
    assert resp.status_code == 200
    assert resp.json() == {"status": "ok"}


def test_review_payload(client: TestClient, tmp_path: Path) -> None:
    a = tmp_path / "a.py"
    a.write_text("original\n")
    _record(client, ["a.py", "new.py"])
    a.write_text("edited\n")
    (tmp_path / "new.py").write_text("hello\n")
    resp = client.get(f"/api/review?session={SESSION}")
    assert resp.status_code == 200
    payload = resp.json()
    assert len(payload["files"]) == 2
    assert payload["url"].endswith(f"/review?session={SESSION}")
    rounds = {file["path"]: file for file in payload["files"]}
    assert rounds[str(a)]["kind"] == "modified"
    assert rounds[str(a)]["changed"] is True
    assert rounds[str(tmp_path / "new.py")]["kind"] == "created"
    assert "-original" in rounds[str(a)]["diff"]


def test_add_to_baseline(client: TestClient, tmp_path: Path) -> None:
    (tmp_path / "b.py").write_text("b\n")
    resp = _record(client, ["b.py"])
    assert resp.status_code == 200
    body = resp.json()
    assert body["recorded"] == [str(tmp_path / "b.py")]
    assert body["url"].endswith(f"/review?session={SESSION}")


def test_sessions_scoped_by_query_parameter(client: TestClient, tmp_path: Path) -> None:
    a = tmp_path / "a.py"
    a.write_text("x\n")
    _record(client, ["a.py"], session="session-a")
    # Session B sees nothing of session A's review.
    assert client.get("/api/review?session=session-b").json()["files"] == []
    assert client.get("/api/review?session=session-a").json()["files"]


def test_routes_require_session(client: TestClient) -> None:
    for method, path, kwargs in (
        ("get", "/api/review", {}),
        ("post", "/api/baseline/files", {"json": {"paths": ["x"]}}),
        ("post", "/api/notify", {"json": {}}),
        ("post", "/api/rejections/take", {"json": {}}),
    ):
        resp = getattr(client, method)(path, **kwargs)
        assert resp.status_code == 400
        assert "session" in resp.json()["error"]


def test_remove_approves(client: TestClient, tmp_path: Path) -> None:
    a = tmp_path / "a.py"
    a.write_text("agent\n")
    _record(client, ["a.py"])
    resp = client.request("DELETE", f"/api/baseline/files?session={SESSION}", json={"paths": ["a.py"]})
    assert resp.status_code == 200
    assert a.read_text() == "agent\n"
    assert get_service().get_change_status(SESSION)["files_in_baseline"] == 0


def test_rollback_rejects_and_queues_feedback(client: TestClient, tmp_path: Path) -> None:
    a = tmp_path / "a.py"
    a.write_text("original\n")
    _record(client, ["a.py"])
    a.write_text("agent\n")
    resp = client.post(f"/api/rollback?session={SESSION}", json={"paths": ["a.py"]})
    assert resp.status_code == 200
    assert a.read_text() == "original\n"
    assert get_service().get_change_status(SESSION)["files_in_baseline"] == 0
    # The rejection waits for the post_agent hook to take it.
    taken = client.post(f"/api/rejections/take?session={SESSION}", json={}).json()
    assert taken["rejections"] == [str(a)]
    assert client.post(f"/api/rejections/take?session={SESSION}", json={}).json()["rejections"] == []


def test_rollback_all_and_approve_all_compose(client: TestClient, tmp_path: Path) -> None:
    a = tmp_path / "a.py"
    b = tmp_path / "b.py"
    a.write_text("a0\n")
    b.write_text("b0\n")
    _record(client, ["a.py", "b.py"])
    a.write_text("a1\n")
    b.write_text("b1\n")
    paths = [file["path"] for file in get_service().get_change_status(SESSION)["files"]]
    resp = client.post(f"/api/rollback?session={SESSION}", json={"paths": paths})
    assert resp.status_code == 200
    assert a.read_text() == "a0\n" and b.read_text() == "b0\n"


def test_save_content(client: TestClient, tmp_path: Path) -> None:
    a = tmp_path / "a.py"
    a.write_text("agent\n")
    _record(client, ["a.py"])
    resp = client.post(f"/api/content?session={SESSION}", json={"path": "a.py", "content": "user\n"})
    assert resp.status_code == 200 and resp.json()["written"] is True
    assert a.read_text() == "user\n"
    # entry stays; the file is still under review and changed
    status = get_service().get_change_status(SESSION)["files"][0]
    assert status["changed"] is True


def test_save_content_requires_baseline_entry(client: TestClient, tmp_path: Path) -> None:
    (tmp_path / "free.py").write_text("x\n")
    resp = client.post(f"/api/content?session={SESSION}", json={"path": "free.py", "content": "y\n"})
    assert resp.status_code == 404


def test_unknown_path_404(client: TestClient) -> None:
    assert (
        client.request("DELETE", f"/api/baseline/files?session={SESSION}", json={"paths": ["nope.py"]}).status_code
        == 404
    )
    assert client.post(f"/api/rollback?session={SESSION}", json={"paths": ["nope.py"]}).status_code == 404


def test_out_of_root_record_400(client: TestClient, tmp_path: Path) -> None:
    resp = _record(client, ["/etc/hostname"], root=str(tmp_path))
    assert resp.status_code == 400
    assert "trusted project root" in resp.json()["error"]


def test_bad_payload_400(client: TestClient) -> None:
    assert client.post(f"/api/baseline/files?session={SESSION}", json={"paths": []}).status_code == 400
    assert (
        client.request("DELETE", f"/api/baseline/files?session={SESSION}", json={"paths": "notalist"}).status_code
        == 400
    )
    assert (
        client.post(
            f"/api/content?session={SESSION}",
            content=b"{",
            headers={"content-type": "application/json"},
        ).status_code
        == 400
    )
    assert client.post(f"/api/content?session={SESSION}", json={"path": "a"}).status_code == 400


def test_notify_once_per_turn(client: TestClient, tmp_path: Path) -> None:
    (tmp_path / "a.py").write_text("x\n")
    _record(client, ["a.py"])
    first = client.post(f"/api/notify?session={SESSION}", json={}).json()
    assert first["notify"] is True and first["url"].endswith(f"/review?session={SESSION}")
    assert client.post(f"/api/notify?session={SESSION}", json={}).json()["notify"] is False
    # The rejection take ends the turn, so the next edit notifies again.
    client.post(f"/api/rejections/take?session={SESSION}", json={})
    assert client.post(f"/api/notify?session={SESSION}", json={}).json()["notify"] is True


def test_notify_false_without_baselines(client: TestClient) -> None:
    assert client.post(f"/api/notify?session={SESSION}", json={}).json()["notify"] is False


def test_review_page_served(client: TestClient) -> None:
    resp = client.get("/")
    assert resp.status_code == 200


def test_built_gui_is_packaged() -> None:
    index = DIST_DIR / "index.html"
    assert index.exists(), "run `make webui` and commit src/aletheia_mcp/webui/dist"
    assert (DIST_DIR / "assets").exists()
    assert "aletheia" in index.read_text().lower()


def test_mutating_routes_require_json_content_type(client: TestClient) -> None:
    resp = client.post(
        f"/api/baseline/files?session={SESSION}",
        content=json.dumps({"paths": ["x"]}),
        headers={"content-type": "text/plain"},
    )
    assert resp.status_code == 403
    assert "Content-Type" in resp.json()["error"]


def test_cross_origin_requests_rejected(client: TestClient) -> None:
    for header in ("origin", "referer"):
        resp = client.post(
            f"/api/baseline/files?session={SESSION}",
            json={"paths": ["x"]},
            headers={header: "https://evil.example.com/page"},
        )
        assert resp.status_code == 403
        assert header in resp.json()["error"]
    # The rejection take is a mutating POST, so the guard covers it too.
    resp = client.post(
        f"/api/rejections/take?session={SESSION}",
        content="{}",
        headers={"content-type": "text/plain", "origin": "https://evil.example.com/"},
    )
    assert resp.status_code == 403


def test_loopback_origin_allowed(client: TestClient, tmp_path: Path) -> None:
    (tmp_path / "ok.txt").write_text("x\n")
    resp = client.post(
        f"/api/baseline/files?session={SESSION}",
        json={"paths": ["ok.txt"]},
        headers={"origin": "http://127.0.0.1:12345"},
    )
    assert resp.status_code == 200


def test_get_routes_skip_the_content_type_guard(client: TestClient) -> None:
    assert client.get(f"/api/review?session={SESSION}").status_code == 200


def test_non_loopback_host_is_rejected(client: TestClient) -> None:
    # DNS rebinding: an attacker's domain resolves to 127.0.0.1, so the
    # page looks same-origin. The Host header names the domain, and the
    # API refuses it — for reads as well as writes.
    rebound = TestClient(create_app(), base_url="http://evil.example.com")
    assert rebound.get(f"/api/review?session={SESSION}").status_code == 403
    assert rebound.post(f"/api/baseline/files?session={SESSION}", json={"paths": ["x"]}).status_code == 403


def test_root_redirects_to_review_page(client: TestClient) -> None:
    resp = client.get("/", follow_redirects=False)
    assert resp.status_code == 307
    assert resp.headers["location"] == "/review"
    assert client.get("/review").status_code == 200
