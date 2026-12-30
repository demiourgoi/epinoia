"""Integration: the four hook entry points against the real server.

The hook mains run in-process with a monkeypatched stdin (the `uvx`
wrapper and Vibe's spawning are outside the test's reach); the server,
port file, launcher, and HTTP are all real.
"""

from __future__ import annotations

import io
import json
from pathlib import Path

import pytest


def _stdin(monkeypatch: pytest.MonkeyPatch, payload: dict) -> None:
    monkeypatch.setattr("sys.stdin", io.StringIO(json.dumps(payload)))


def _hook_payload(**extra) -> dict:
    payload = {
        "session_id": "main-session",
        "parent_session_id": None,
        "transcript_path": "transcript.jsonl",
        "cwd": str(Path.cwd()),
        "hook_event_name": "pre_tool",
        "tool_name": "file_system.edit",
        "tool_call_id": "call-1",
        "tool_input": {"file_path": "a.py", "old_string": "x", "new_string": "y"},
    }
    payload.update(extra)
    return payload


def test_record_then_reject_reaches_post_agent(
    server, tmp_path: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    base, _process = server
    from aletheia_mcp.hooks import record, review

    a = Path.cwd() / "a.py"
    a.write_text("original\n")
    _stdin(monkeypatch, _hook_payload())
    assert record.main() == 0
    assert capsys.readouterr().out == ""  # pre_tool never speaks

    # The agent's edit lands (the built-in tool did it, not us).
    a.write_text("agent edit\n")

    # The user rejects in the GUI: the file is rolled back on disk.
    import urllib.request

    request = urllib.request.Request(
        f"{base}/api/rollback?session=main-session",
        data=json.dumps({"paths": [str(a)]}).encode(),
        headers={"content-type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(request) as response:
        assert json.loads(response.read())["rolled_back"] == [str(a)]
    assert a.read_text() == "original\n"

    # At turn end the hook denies the turn with a self-contained reason.
    _stdin(monkeypatch, _hook_payload(hook_event_name="post_agent"))
    capsys.readouterr()
    assert review.main() == 0
    deny = json.loads(capsys.readouterr().out)
    assert deny["decision"] == "deny"
    assert str(a) in deny["reason"]
    assert "rolled back" in deny["reason"]
    assert base in deny["reason"]
    assert "earlier turn" in deny["reason"]

    # Delivered once: the next turn end is accepted silently.
    _stdin(monkeypatch, _hook_payload(hook_event_name="post_agent"))
    capsys.readouterr()
    assert review.main() == 0
    assert capsys.readouterr().out == ""


def test_subagent_edits_share_the_parent_review(server, tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    base, _process = server
    from aletheia_mcp.hooks import record, review

    a = Path.cwd() / "a.py"
    a.write_text("original\n")
    subagent = _hook_payload(
        session_id="subagent-session",
        parent_session_id="main-session",
    )
    _stdin(monkeypatch, subagent)
    assert record.main() == 0

    import urllib.request

    with urllib.request.urlopen(f"{base}/api/review?session=main-session") as response:
        files = json.loads(response.read())["files"]
    assert [f["path"] for f in files] == [str(a)]
    # The subagent's own session id sees nothing: the root id is the key.
    with urllib.request.urlopen(f"{base}/api/review?session=subagent-session") as response:
        assert json.loads(response.read())["files"] == []
    _stdin(monkeypatch, subagent)
    assert review.main() == 0


def test_record_refuses_out_of_tree_paths(
    server, tmp_path: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    from aletheia_mcp.hooks import record

    outside = tmp_path / "outside.py"
    outside.write_text("x\n")
    payload = _hook_payload(tool_input={"file_path": str(outside)})
    _stdin(monkeypatch, payload)
    assert record.main() == 0
    err = capsys.readouterr().err
    assert "outside the trusted project root" in err


def test_record_fail_open_without_server(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    from aletheia_mcp.hooks import record

    monkeypatch.chdir(tmp_path)
    (tmp_path / "a.py").write_text("x\n")
    monkeypatch.setenv("ALETHEIA_PORT_FILE", str(tmp_path / "missing_port"))
    # No server, no port file, and launching cannot succeed either: the
    # hook must still exit 0 (fail-open, never block the edit).
    monkeypatch.setattr(
        "aletheia_mcp.hooks.launcher._spawn_daemon",
        lambda command: (_ for _ in ()).throw(OSError("no launcher in tests")),
    )
    _stdin(monkeypatch, _hook_payload())
    assert record.main() == 0


def test_notify_debounces_the_review_url(
    server, tmp_path: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    from aletheia_mcp.hooks import notify, record

    a = Path.cwd() / "a.py"
    a.write_text("original\n")
    _stdin(monkeypatch, _hook_payload())
    record.main()
    a.write_text("edit\n")

    _stdin(monkeypatch, _hook_payload(hook_event_name="post_tool", tool_status="success"))
    assert notify.main() == 0
    first = json.loads(capsys.readouterr().out)
    url = first["system_message"]
    assert "review" in url and "session=main-session" in url

    _stdin(monkeypatch, _hook_payload(hook_event_name="post_tool", tool_status="success"))
    assert notify.main() == 0
    assert capsys.readouterr().out == ""  # debounced within the turn


def test_notify_cleans_up_failed_edits(server, tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    base, _process = server
    from aletheia_mcp.hooks import notify, record

    a = Path.cwd() / "a.py"
    a.write_text("original\n")
    _stdin(monkeypatch, _hook_payload())
    record.main()

    # The tool failed: the phantom baseline entry is removed, and no
    # review URL is shown for a file that never changed.
    _stdin(monkeypatch, _hook_payload(hook_event_name="post_tool", tool_status="failure"))
    assert notify.main() == 0

    import urllib.request

    with urllib.request.urlopen(f"{base}/api/review?session=main-session") as response:
        assert json.loads(response.read())["files"] == []


def test_notify_failed_edit_without_baseline_stays_quiet(
    server, tmp_path: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    # No record happened (out-of-tree refusal, or the server was down at
    # pre_tool time): the cleanup DELETE answers 404, which is the desired
    # end state — the hook must not warn about it.
    from aletheia_mcp.hooks import notify

    _stdin(monkeypatch, _hook_payload(hook_event_name="post_tool", tool_status="failure"))
    assert notify.main() == 0
    captured = capsys.readouterr()
    assert captured.out == ""
    assert captured.err == ""


def test_notify_without_baselines_shows_nothing(
    server, tmp_path: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    from aletheia_mcp.hooks import notify

    _stdin(monkeypatch, _hook_payload(hook_event_name="post_tool", tool_status="success"))
    assert notify.main() == 0
    assert capsys.readouterr().out == ""


def test_context_hook_injects_model_context(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    from aletheia_mcp.hooks import session

    assert session.main() == 0
    out = json.loads(capsys.readouterr().out)
    assert "Aletheia change review is active" in out["hook_specific_output"]["additional_context"]
