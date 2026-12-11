# Data models — aletheia

<!-- tags: data-models, state, errors -->

## `Baseline` (`review/baselines.py`)

<!-- tags: baseline -->

Frozen dataclass with one field: `content: str | None`. `None` is the
**creation marker**: the file did not exist when the baseline was
recorded, so the diff is computed against the empty text and rejecting
the change deletes the file on disk. Recording overwrites a previous
entry — that is how a new review round anchors after a decision.

## `BaselineStore` (`review/baselines.py`)

Thread-safe `dict[Path, Baseline]` keyed by resolved path. An entry
exists only while its file is under review: approve (remove) and
reject (rollback) delete entries. All paths are resolved and deduped
before use, so two spellings of one file are one entry.

## `SessionReview` / `ReviewService` (`review/service.py`)

The service holds `dict[str, SessionReview]` keyed by the **root
session id** (the main agent's `session_id`; subagent payloads carry
it as `parent_session_id`). A `SessionReview` is:

- `baselines: BaselineStore` — the session's snapshots.
- `lock` — serializes rollback and the notify/rejection flag flips.
- `notified: bool` — debounces the review URL: `should_notify`
  returns true only on the first request of a turn *and* only when
  something is under review; `take_rejections` resets it (the turn
  boundary).
- `pending_rejections: list[str]` — paths rolled back by the GUI,
  delivered once to the `post_agent` hook.

Ended sessions (empty store, no pending rejections) are pruned when the
map passes `MAX_IDLE_SESSIONS = 64`; a session under review never is.
The id is namespacing, not authentication.

## Payload shapes

<!-- tags: payloads -->

Status/review file entries (status omits contents/diff):

```json
{"path": "/abs/file.py", "kind": "modified", "changed": true}
{"path": "/abs/file.py", "kind": "modified", "changed": true,
 "baseline": "old text", "current": "new text", "diff": "--- ...\n+++ ..."}
```

API results (`url` is derived by the web app from the request):

```json
{"recorded": ["..."], "marked_for_creation": ["..."], "url": ".../review?session=S"}
{"removed": ["..."], "files_in_baseline": 0}
{"rolled_back": ["..."], "files_in_baseline": 0}
{"notify": true, "url": ".../review?session=S"}
{"rejections": ["/abs/file.py"], "url": ".../review?session=S"}
```

Hook responses on stdout (Vibe contract): `{"system_message": str}`,
`{"decision": "deny", "reason": str}`, or
`{"hook_specific_output": {"additional_context": str}}`.

## Trusted root

Each recording carries its own root: the recorder hook computes
`roots.trusted_root(cwd)` (git root of the hook's working directory,
falling back to it) and sends it as `root`; the service re-checks
`roots.contains(root, path)` after full resolution, so `..`,
absolute-outside, and symlink-escape spellings all fail.

## Error taxonomy (`errors.py`)

<!-- tags: errors -->

All extend `AletheiaError`; messages are written for an agent (name
the offending value + recovery action). Hook entry points additionally
catch *everything* and fail open (stderr note, exit 0).

| Error | Raised when | HTTP status |
| --- | --- | --- |
| `UnsupportedFileError` | path is a directory or non-UTF-8 | 500 |
| `NotInBaselineError(path)` | path not under review (never recorded, or review already ended) | 404 |
| `InvalidDecisionError` | malformed payload, empty path list, missing session | 400 |
| `DiskEffectError(path, action)` | on-disk write/delete failed (file left unchanged) | 500 |
| `OutsideTrustedRootError` | resolved path outside the recording's trusted root | 400 |
| `ServerStartError` | review web server could not start | — |
