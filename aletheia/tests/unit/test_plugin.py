"""Unit tests: the bundled plugin manifest, hooks file, and installer."""

from __future__ import annotations

import json
import shutil
import subprocess
import sys
import tomllib
from pathlib import Path

import pytest

from aletheia_mcp.plugin_install import bundled_plugin_dir, install_plugin

HOOK_COMMANDS = {
    "record-baseline": "pre_tool",
    "notify-review": "post_tool",
    "review-feedback": "post_agent",
    "session-context": "session_start",
}


def test_manifest_is_valid_plugin_10() -> None:
    manifest = json.loads((bundled_plugin_dir() / "plugin.json").read_text(encoding="utf-8"))
    assert manifest["$schema"] == "https://agent-plugins.org/schemas/1.0.0/plugin.schema.json"
    assert manifest["name"] == "aletheia"
    assert manifest["extensions"]["ai.mistral.vibe"]["schemaVersion"] == 1


def test_hooks_toml_declares_the_four_hooks() -> None:
    hooks = tomllib.loads((bundled_plugin_dir() / "ai.mistral.vibe" / "hooks.toml").read_text(encoding="utf-8"))
    entries = {hook["name"]: hook for hook in hooks["hooks"]}
    assert set(entries) == set(HOOK_COMMANDS)
    for name, kind in HOOK_COMMANDS.items():
        hook = entries[name]
        assert hook["type"] == kind
        command = hook["command"]
        # A bare PATH executable only: plugin paths must stay inside the
        # plugin, so no absolute paths.
        assert command.startswith("uvx --from epinoia-aletheia aletheia ")
        assert not command.startswith("/") and "./" not in command
        assert "strict" not in hook  # fail-open by default
    assert entries["record-baseline"]["match"] == "re:edit|write_file"
    assert entries["notify-review"]["match"] == "re:edit|write_file"


def test_plugin_files_ship_in_the_wheel() -> None:
    for relative in ("plugin.json", "ai.mistral.vibe/hooks.toml"):
        assert (bundled_plugin_dir() / relative).exists()


def test_install_copies_into_project(tmp_path: Path) -> None:
    subprocess.run(["git", "init", "-q", str(tmp_path)], check=True)  # noqa: S607
    target = install_plugin(tmp_path)
    assert target == tmp_path / ".vibe" / "plugins" / "aletheia"
    assert json.loads((target / "plugin.json").read_text())["name"] == "aletheia"
    assert (target / "ai.mistral.vibe" / "hooks.toml").exists()


def test_install_is_idempotent(tmp_path: Path) -> None:
    subprocess.run(["git", "init", "-q", str(tmp_path)], check=True)  # noqa: S607
    first = install_plugin(tmp_path)
    (first / "stale.txt").write_text("from an older version\n")
    second = install_plugin(tmp_path)
    assert second == first
    # A wholesale replace: stale files from a previous install are gone.
    assert not (first / "stale.txt").exists()


def test_install_refuses_foreign_plugin_dir(tmp_path: Path) -> None:
    subprocess.run(["git", "init", "-q", str(tmp_path)], check=True)  # noqa: S607
    foreign = tmp_path / ".vibe" / "plugins" / "aletheia"
    foreign.mkdir(parents=True)
    (foreign / "plugin.json").write_text(json.dumps({"$schema": "x", "name": "other"}))
    with pytest.raises(ValueError, match="not an Aletheia plugin"):
        install_plugin(tmp_path)
    assert json.loads((foreign / "plugin.json").read_text())["name"] == "other"


def test_install_falls_back_to_directory_without_git(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.chdir(tmp_path)
    outside = tmp_path / "sub" / "dir"
    outside.mkdir(parents=True)
    shutil.rmtree(tmp_path / ".git", ignore_errors=True)
    target = install_plugin(outside)
    assert target == outside / ".vibe" / "plugins" / "aletheia"


def test_cli_declares_the_hook_commands() -> None:
    # The hooks' `uvx --from epinoia-aletheia aletheia <hook>` commands
    # rely on the CLI exposing each of them.
    result = subprocess.run(
        [sys.executable, "-m", "aletheia_mcp.main", "--help"],
        capture_output=True,
        text=True,
        check=True,
    )
    for command in ("hook-record", "hook-notify", "hook-review", "hook-context", "plugin"):
        assert command in result.stdout
