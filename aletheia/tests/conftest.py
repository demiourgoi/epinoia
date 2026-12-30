"""Shared fixtures. Each test gets a fresh service untouched by ambient env."""

from pathlib import Path

import pytest

from aletheia_mcp.review.service import ReviewService, set_service

SESSION = "session-main"


@pytest.fixture
def service(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> ReviewService:
    monkeypatch.chdir(tmp_path)
    fresh = ReviewService()
    set_service(fresh)
    return fresh
