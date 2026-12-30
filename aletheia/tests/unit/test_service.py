from pathlib import Path

import pytest

from aletheia_mcp.errors import (
    DiskEffectError,
    InvalidDecisionError,
    NotInBaselineError,
    OutsideTrustedRootError,
    UnsupportedFileError,
)
from aletheia_mcp.review.service import ReviewService
from tests.conftest import SESSION


def test_record_and_status(service: ReviewService, tmp_path: Path) -> None:
    a = tmp_path / "a.py"
    a.write_text("original\n")
    result = service.record_baseline(SESSION, ["a.py", "new.py"], root=str(tmp_path))
    assert result["recorded"] == [str(a)]
    assert result["marked_for_creation"] == [str(tmp_path / "new.py")]
    assert service.get_change_status(SESSION)["files_in_baseline"] == 2


def test_status_kinds_and_changed(service: ReviewService, tmp_path: Path) -> None:
    a = tmp_path / "a.py"
    b = tmp_path / "new.py"
    c = tmp_path / "gone.py"
    a.write_text("original\n")
    c.write_text("keep\n")
    service.record_baseline(SESSION, ["a.py", "new.py", "gone.py"])
    a.write_text("edited\n")
    Path(b).write_text("created\n")
    c.unlink()
    files = {file["path"]: file for file in service.get_change_status(SESSION)["files"]}
    assert files[str(a)]["kind"] == "modified" and files[str(a)]["changed"] is True
    assert files[str(b)]["kind"] == "created" and files[str(b)]["changed"] is True
    assert files[str(c)]["kind"] == "deleted" and files[str(c)]["changed"] is True
    assert "baseline" not in files[str(a)] and "diff" not in files[str(a)]


def test_status_unchanged_file(service: ReviewService, tmp_path: Path) -> None:
    a = tmp_path / "a.py"
    a.write_text("same\n")
    service.record_baseline(SESSION, ["a.py"])
    files = service.get_change_status(SESSION)["files"]
    assert files[0]["changed"] is False


def test_sessions_are_isolated(service: ReviewService, tmp_path: Path) -> None:
    a = tmp_path / "a.py"
    a.write_text("original\n")
    service.record_baseline("session-a", ["a.py"])
    service.record_baseline("session-b", ["a.py"])
    a.write_text("edited\n")
    # Each session sees its own baseline; one session's decision never
    # touches another's review.
    assert service.get_change_status("session-a")["files_in_baseline"] == 1
    service.remove_from_baseline("session-a", ["a.py"])
    assert service.get_change_status("session-a")["files_in_baseline"] == 0
    assert service.get_change_status("session-b")["files_in_baseline"] == 1


def test_remove_adopts_working_dir(service: ReviewService, tmp_path: Path) -> None:
    a = tmp_path / "a.py"
    a.write_text("original\n")
    service.record_baseline(SESSION, ["a.py"])
    a.write_text("edited\n")
    result = service.remove_from_baseline(SESSION, ["a.py"])
    assert result["removed"] == [str(a)]
    assert result["files_in_baseline"] == 0
    assert a.read_text() == "edited\n"
    with pytest.raises(NotInBaselineError):
        service.baseline(SESSION).get(a)


def test_rollback_restores_then_removes(service: ReviewService, tmp_path: Path) -> None:
    a = tmp_path / "a.py"
    a.write_text("original\n")
    service.record_baseline(SESSION, ["a.py"])
    a.write_text("agent edit\n")
    result = service.rollback_to_baseline(SESSION, ["a.py"])
    assert result["rolled_back"] == [str(a)]
    assert result["files_in_baseline"] == 0
    assert a.read_text() == "original\n"


def test_rollback_created_file_deletes(service: ReviewService, tmp_path: Path) -> None:
    a = tmp_path / "new.py"
    service.record_baseline(SESSION, ["new.py"])
    a.write_text("created\n")
    service.rollback_to_baseline(SESSION, ["new.py"])
    assert not a.exists()
    assert len(service.baseline(SESSION)) == 0


def test_rollback_missing_created_file(service: ReviewService, tmp_path: Path) -> None:
    service.record_baseline(SESSION, ["new.py"])
    service.rollback_to_baseline(SESSION, ["new.py"])
    assert len(service.baseline(SESSION)) == 0


def test_rollback_records_pending_rejection(service: ReviewService, tmp_path: Path) -> None:
    a = tmp_path / "a.py"
    b = tmp_path / "b.py"
    a.write_text("a0\n")
    b.write_text("b0\n")
    service.record_baseline(SESSION, ["a.py", "b.py"])
    a.write_text("a1\n")
    b.write_text("b1\n")
    service.rollback_to_baseline(SESSION, ["a.py", "b.py"])
    # The rejection is queued once, not duplicated by re-polling.
    first = service.take_rejections(SESSION)
    assert first["rejections"] == [str(a), str(b)]
    assert service.take_rejections(SESSION)["rejections"] == []


def test_rollback_disk_failure_records_no_rejection(
    service: ReviewService, tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    import aletheia_mcp.review.disk as disk_module

    def boom(path: Path, content: str) -> None:
        raise OSError("read-only")

    a = tmp_path / "a.py"
    a.write_text("original\n")
    service.record_baseline(SESSION, ["a.py"])
    a.write_text("edit\n")
    monkeypatch.setattr(disk_module, "write_text", boom)
    with pytest.raises(DiskEffectError, match="rollback"):
        service.rollback_to_baseline(SESSION, ["a.py"])
    # Nothing was actually rejected, so the agent is not told it was —
    # and the entry survives, so the GUI can retry the reject.
    assert service.take_rejections(SESSION)["rejections"] == []
    assert len(service.baseline(SESSION)) == 1


def test_rollback_across_multiple_files_stops_at_failure(
    service: ReviewService, tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    import aletheia_mcp.review.disk as disk_module

    write = disk_module.write_text
    calls: list[Path] = []

    def failing_write(path: Path, content: str) -> None:
        calls.append(path)
        if len(calls) > 1:
            raise OSError("read-only")
        write(path, content)

    a = tmp_path / "a.py"
    b = tmp_path / "b.py"
    a.write_text("a0\n")
    b.write_text("b0\n")
    service.record_baseline(SESSION, ["a.py", "b.py"])
    a.write_text("a1\n")
    b.write_text("b1\n")
    monkeypatch.setattr(disk_module, "write_text", failing_write)
    with pytest.raises(DiskEffectError):
        service.rollback_to_baseline(SESSION, ["a.py", "b.py"])
    # The whole reject failed: BOTH entries stay in the baseline (the
    # GUI can retry; a re-write of the already-reverted a.py is
    # idempotent) and no rejection is queued for the agent.
    paths = [str(path) for path in service.baseline(SESSION).paths()]
    assert sorted(paths) == sorted([str(a), str(b)])
    assert service.take_rejections(SESSION)["rejections"] == []


def test_write_file_content(service: ReviewService, tmp_path: Path) -> None:
    a = tmp_path / "a.py"
    a.write_text("agent\n")
    service.record_baseline(SESSION, ["a.py"])
    service.write_file_content(SESSION, "a.py", "user tweak\n")
    assert a.read_text() == "user tweak\n"
    service.remove_from_baseline(SESSION, ["a.py"])
    with pytest.raises(NotInBaselineError):
        service.write_file_content(SESSION, "a.py", "not under review\n")


def test_operations_require_paths(service: ReviewService) -> None:
    for loader in (
        lambda: service.record_baseline(SESSION, []),
        lambda: service.remove_from_baseline(SESSION, []),
        lambda: service.rollback_to_baseline(SESSION, []),
    ):
        with pytest.raises(InvalidDecisionError):
            loader()


def test_operations_require_session(service: ReviewService, tmp_path: Path) -> None:
    (tmp_path / "a.py").write_text("x\n")
    with pytest.raises(InvalidDecisionError):
        service.record_baseline("", ["a.py"])
    with pytest.raises(InvalidDecisionError):
        service.get_change_status("")


def test_operations_on_unknown_paths(service: ReviewService, tmp_path: Path) -> None:
    with pytest.raises(NotInBaselineError):
        service.remove_from_baseline(SESSION, ["never.py"])
    with pytest.raises(NotInBaselineError):
        service.rollback_to_baseline(SESSION, ["never.py"])


def test_record_rejects_directory(service: ReviewService, tmp_path: Path) -> None:
    (tmp_path / "d").mkdir()
    with pytest.raises(UnsupportedFileError, match="directory"):
        service.record_baseline(SESSION, ["d"])


def test_record_rejects_outside_trusted_root(service: ReviewService, tmp_path: Path) -> None:
    (tmp_path / "inside.py").write_text("ok\n")
    service.record_baseline(SESSION, ["inside.py"], root=str(tmp_path))
    with pytest.raises(OutsideTrustedRootError):
        service.record_baseline(SESSION, ["/etc/hostname"], root=str(tmp_path))


def test_review_payload_has_contents_and_diffs(service: ReviewService, tmp_path: Path) -> None:
    a = tmp_path / "a.py"
    a.write_text("original\n")
    service.record_baseline(SESSION, ["a.py"])
    a.write_text("edited\n")
    payload = service.review_payload(SESSION)
    file = payload["files"][0]
    assert file["baseline"] == "original\n"
    assert file["current"] == "edited\n"
    assert "-original" in file["diff"] and "+edited" in file["diff"]


def test_rerecord_resets_round(service: ReviewService, tmp_path: Path) -> None:
    a = tmp_path / "a.py"
    a.write_text("one\n")
    service.record_baseline(SESSION, ["a.py"])
    service.remove_from_baseline(SESSION, ["a.py"])
    a.write_text("two\n")
    service.record_baseline(SESSION, ["a.py"])
    assert service.baseline(SESSION).get(a).content == "two\n"
    service.rollback_to_baseline(SESSION, ["a.py"])
    assert a.read_text() == "two\n"


def test_rollback_duplicate_spellings_are_one_path(service: ReviewService, tmp_path: Path) -> None:
    a = tmp_path / "a.txt"
    a.write_text("original\n")
    service.record_baseline(SESSION, ["a.txt"])
    a.write_text("edited\n")
    # Two spellings of one path must not double-apply a rollback.
    result = service.rollback_to_baseline(SESSION, [str(a), "a.txt", str(tmp_path / "." / "a.txt")])
    assert result["rolled_back"] == [str(a)]
    assert a.read_text() == "original\n"
    assert len(service.baseline(SESSION)) == 0


def test_rollback_missing_path_fails_before_any_disk_effect(service: ReviewService, tmp_path: Path) -> None:
    a = tmp_path / "a.txt"
    a.write_text("original\n")
    b = tmp_path / "b.txt"
    b.write_text("b-original\n")
    service.record_baseline(SESSION, ["a.txt", "b.txt"])
    a.write_text("a-edited\n")
    b.write_text("b-edited\n")
    with pytest.raises(Exception, match="not under review"):
        service.rollback_to_baseline(SESSION, ["a.txt", "nowhere.txt"])
    # Nothing was reverted: the precheck failed before the disk effects.
    assert a.read_text() == "a-edited\n"
    assert b.read_text() == "b-edited\n"
    assert service.baseline(SESSION).paths() == [a, b]


def test_notify_once_per_turn_and_only_with_baselines(service: ReviewService, tmp_path: Path) -> None:
    # Nothing under review: the user must not get a URL to an empty page.
    assert service.should_notify(SESSION) is False
    (tmp_path / "a.py").write_text("x\n")
    service.record_baseline(SESSION, ["a.py"])
    assert service.should_notify(SESSION) is True
    # Debounced for the rest of the turn...
    assert service.should_notify(SESSION) is False
    # ...and reset when the turn ends (the rejection take).
    service.take_rejections(SESSION)
    assert service.should_notify(SESSION) is True
    assert service.should_notify(SESSION) is False


def test_notify_is_per_session(service: ReviewService, tmp_path: Path) -> None:
    (tmp_path / "a.py").write_text("x\n")
    service.record_baseline("session-a", ["a.py"])
    assert service.should_notify("session-a") is True
    assert service.should_notify("session-b") is False


def test_ended_sessions_are_pruned(service: ReviewService, tmp_path: Path) -> None:
    (tmp_path / "a.py").write_text("x\n")
    # A live session under review must survive the pruning sweep.
    service.record_baseline("live-session", ["a.py"])
    for index in range(ReviewService.MAX_IDLE_SESSIONS):
        service.record_baseline(f"ended-{index}", ["a.py"])
        service.remove_from_baseline(f"ended-{index}", ["a.py"])
    # The sweep ran on the last creation: the ended sessions are gone,
    # the live one (baselines present) is kept.
    assert "ended-0" not in service._sessions
    assert "live-session" in service._sessions
    assert service.get_change_status("live-session")["files_in_baseline"] == 1
