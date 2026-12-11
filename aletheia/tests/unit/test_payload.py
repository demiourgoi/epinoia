"""Unit tests: Vibe hook payload parsing."""

from __future__ import annotations

from pathlib import Path

from aletheia_mcp.hooks import payload


def test_root_session_prefers_parent() -> None:
    # A subagent's root is its parent: the whole conversation tree
    # shares one review.
    subagent = {"session_id": "sub", "parent_session_id": "main"}
    assert payload.root_session_id(subagent) == "main"
    main = {"session_id": "main", "parent_session_id": None}
    assert payload.root_session_id(main) == "main"


def test_root_session_missing() -> None:
    assert payload.root_session_id({}) is None
    assert payload.root_session_id({"session_id": "  "}) is None


def test_edited_path_spellings() -> None:
    for key in ("file_path", "path", "filename"):
        assert payload.edited_path({"tool_input": {key: "a.py"}}) == "a.py"
    assert payload.edited_path({"tool_input": {"other": 1}}) is None
    assert payload.edited_path({"tool_input": None}) is None
    assert payload.edited_path({}) is None


def test_resolved_edited_path_relative_to_cwd(tmp_path: Path) -> None:
    hook = {"cwd": str(tmp_path), "tool_input": {"file_path": "a.py"}}
    assert payload.resolved_edited_path(hook) == (tmp_path / "a.py").resolve()
    hook = {"cwd": str(tmp_path), "tool_input": {"file_path": str(tmp_path / "b.py")}}
    assert payload.resolved_edited_path(hook) == (tmp_path / "b.py").resolve()
    assert payload.resolved_edited_path({"tool_input": {}}) is None


def test_tool_input_tolerates_wrong_types() -> None:
    assert payload.tool_input({"tool_input": "oops"}) == {}
    assert payload.working_dir({"cwd": 3}) is None
