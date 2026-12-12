"""ReviewService: the seam between hooks/HTTP and the review core.

One process-wide instance (see `get_service`) serves every Vibe session
on the machine: baselines, the once-per-turn notify flag, and pending
rejections are keyed by the root session id (the main agent's session
id, which subagent recordings inherit through their parent id), so a
parent agent, its subagents, and concurrent sessions never share or
clobber each other's reviews.

This module never imports transport code and never starts the web
server: the review URL is derived by the caller (the web app from the
request, the hooks from the port file), not stored here.
"""

from __future__ import annotations

import threading
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

from aletheia_mcp.errors import DiskEffectError, InvalidDecisionError, OutsideTrustedRootError
from aletheia_mcp.review import disk, roots
from aletheia_mcp.review.baselines import BaselineStore, read_text_or_none
from aletheia_mcp.review.diffs import has_text_change, unified_diff


@dataclass
class SessionReview:
    """The review state of one root session.

    `notified` debounces the review URL (once per turn);
    `pending_rejections` carries GUI rejections to the agent's next
    turn end. Both live here, per session, because hook invocations are
    separate processes with no shared memory.
    """

    baselines: BaselineStore = field(default_factory=BaselineStore)
    lock: threading.Lock = field(default_factory=threading.Lock)
    notified: bool = False
    pending_rejections: list[str] = field(default_factory=list)


class ReviewService:
    """Coordinates per-session baselines and live diffs."""

    # Sessions whose review ended (empty store, no pending rejections) are
    # pruned when the map grows past this bound: the server is a long-lived
    # daemon serving every session on the machine, so an only-growing map is
    # a slow leak, and a dead session is indistinguishable from one that
    # never comes back.

    MAX_IDLE_SESSIONS = 64

    def __init__(self) -> None:
        self._sessions: dict[str, SessionReview] = {}
        self._lock = threading.Lock()

    def _session(self, session_id: str) -> SessionReview:
        _require_session(session_id)
        with self._lock:
            if len(self._sessions) >= self.MAX_IDLE_SESSIONS:
                ended = [
                    key
                    for key, session in self._sessions.items()
                    if len(session.baselines) == 0 and not session.pending_rejections
                ]
                for key in ended:
                    del self._sessions[key]
            return self._sessions.setdefault(session_id, SessionReview())

    def baseline(self, session_id: str) -> BaselineStore:
        """The session's baseline store (introspection and tests)."""
        return self._session(session_id).baselines

    def record_baseline(self, session_id: str, paths: list[str], root: str | None = None) -> dict[str, Any]:
        """Snapshot the pre-edit content of the given paths (add to the baseline)."""
        session = self._session(session_id)
        resolved = _resolve_all(paths)
        if not resolved:
            msg = "record_baseline needs at least one file path."
            raise InvalidDecisionError(msg)
        trusted = _trusted_root(root)
        for path in resolved:
            if not roots.contains(trusted, path):
                msg = (
                    f"Refusing to track {str(path)!r}: it is outside the trusted project root "
                    f"{str(trusted)!r}. Only files inside the project are reviewed."
                )
                raise OutsideTrustedRootError(msg)
        recorded = session.baselines.record(resolved)
        return {
            "recorded": sorted(str(path) for path, b in recorded.items() if b.content is not None),
            "marked_for_creation": sorted(str(path) for path, b in recorded.items() if b.content is None),
        }

    def get_change_status(self, session_id: str) -> dict[str, Any]:
        """Live drift of every baseline file against the working directory.

        Cheap by construction: one file read per baseline path, no unified
        diff and no contents in the payload.
        """
        session = self._session(session_id)
        files = []
        for path in session.baselines.paths():
            baseline = session.baselines.get(path).content
            current = read_text_or_none(path)
            files.append({
                "path": str(path),
                "kind": _kind(baseline, current),
                "changed": has_text_change(baseline, current),
            })
        return {"files_in_baseline": len(files), "files": files}

    def remove_from_baseline(self, session_id: str, paths: list[str]) -> dict[str, Any]:
        """Adopt the working directory for the given paths (approve-file)."""
        session = self._session(session_id)
        resolved = _resolve_all(paths)
        if not resolved:
            msg = "remove_from_baseline needs at least one file path."
            raise InvalidDecisionError(msg)
        session.baselines.remove(resolved)
        return {
            "removed": sorted(str(path) for path in resolved),
            "files_in_baseline": len(session.baselines),
        }

    def rollback_to_baseline(self, session_id: str, paths: list[str]) -> dict[str, Any]:
        """Restore pre-change content on disk, then end review of the paths.

        The rolled-back paths are recorded as pending rejections for the
        session, so the agent learns about the rejection at its next turn
        end without any MCP tool or polling.

        Two-phase by necessity: every entry is looked up before any disk
        effect (a missing path fails the whole call before a byte moves),
        and the baselines are dropped and the rejections queued only after
        *every* write succeeded. A write that fails midway leaves earlier
        files reverted on disk (unavoidable), but their baseline entries
        stay, so the GUI can retry the reject and the agent is never told
        a file was rolled back when the operation as a whole failed.
        """
        session = self._session(session_id)
        resolved = _resolve_all(paths)
        if not resolved:
            msg = "rollback_to_baseline needs at least one file path."
            raise InvalidDecisionError(msg)
        with session.lock:
            snapshots = {path: session.baselines.get(path).content for path in resolved}
            for path, baseline in snapshots.items():
                try:
                    if baseline is None:
                        disk.delete(path)
                    else:
                        disk.write_text(path, baseline)
                except OSError as error:
                    raise DiskEffectError(str(path), "rollback") from error
            session.baselines.remove(resolved)
            session.pending_rejections.extend(sorted(str(path) for path in resolved))
        return {
            "rolled_back": sorted(str(path) for path in resolved),
            "files_in_baseline": len(session.baselines),
        }

    def write_file_content(self, session_id: str, path: str, content: str) -> None:
        """Write user-edited content to the working directory (GUI save-edit)."""
        session = self._session(session_id)
        resolved = _resolve_all([path])
        session.baselines.get(resolved[0])  # only files under review are editable here
        try:
            disk.write_text(resolved[0], content)
        except OSError as error:
            raise DiskEffectError(str(resolved[0]), "save_edit") from error

    def review_payload(self, session_id: str) -> dict[str, Any]:
        """Full live review payload for the web GUI (contents and diffs)."""
        session = self._session(session_id)
        files = []
        for path in session.baselines.paths():
            baseline = session.baselines.get(path).content
            current = read_text_or_none(path)
            files.append({
                "path": str(path),
                "kind": _kind(baseline, current),
                "changed": has_text_change(baseline, current),
                "baseline": baseline,
                "current": current,
                "diff": unified_diff(baseline, current, str(path)),
            })
        return {"files": files}

    def should_notify(self, session_id: str) -> bool:
        """True once per turn, and only when something is under review.

        Flips the per-session notify flag: the first `post_tool` call of a
        turn gets `True`, the rest get `False` until the turn ends. A
        session whose recording never landed (out-of-tree path,
        unsupported file) has nothing under review, so the user is not
        sent a URL to an empty page.
        """
        session = self._session(session_id)
        with session.lock:
            if session.notified or len(session.baselines) == 0:
                return False
            session.notified = True
            return True

    def take_rejections(self, session_id: str) -> dict[str, Any]:
        """Pop the session's pending rejections and end its turn.

        Called once by the `post_agent` hook at every turn end: the
        rejections are delivered at most once, and the notify flag resets
        so the next turn shows the review URL again.
        """
        session = self._session(session_id)
        with session.lock:
            rejections = session.pending_rejections
            session.pending_rejections = []
            session.notified = False
        return {"rejections": rejections}


def _kind(baseline: str | None, current: str | None) -> str:
    if baseline is None:
        return "created"
    if current is None:
        return "deleted"
    return "modified"


def _resolve_all(paths: list[str]) -> list[Path]:
    """Resolve hook/GUI-supplied paths (absolute or CWD-relative), deduped.

    Two spellings of one file ("a.txt" and "./a.txt") are one path; without
    the dedup the same file could be acted on twice in one operation.
    """
    ordered_unique: dict[Path, None] = {}
    for path in paths:
        ordered_unique.setdefault(Path(path).expanduser().resolve())
    return list(ordered_unique)


def _trusted_root(root: str | None) -> Path:
    """The trusted root for a recording: the caller's (the recorder hook's)
    root, falling back to the git root of the working directory."""
    if root:
        return Path(root).expanduser().resolve()
    return roots.trusted_root(Path.cwd())


def _require_session(session_id: str) -> None:
    if not isinstance(session_id, str) or not session_id.strip():
        msg = "A non-empty 'session' (root session id) query parameter is required."
        raise InvalidDecisionError(msg)


_service_lock = threading.Lock()
_service: ReviewService | None = None


def get_service() -> ReviewService:
    """The process-wide service (lazy singleton; both hooks and HTTP use it)."""
    global _service
    with _service_lock:
        if _service is None:
            _service = ReviewService()
        return _service


def set_service(service: ReviewService | None) -> None:
    """Replace the process-wide service (used by tests for isolation)."""
    global _service
    with _service_lock:
        _service = service


__all__ = ["ReviewService", "get_service", "set_service"]
