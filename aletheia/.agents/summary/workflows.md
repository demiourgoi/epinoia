# Workflows — aletheia

<!-- tags: workflows, flows -->

## 1. The async review flow (happy path)

```mermaid
sequenceDiagram
    participant A as Vibe agent (built-in edit)
    participant H as aletheia hooks
    participant S as review server (daemon)
    participant U as User
    A->>H: pre_tool: edit(file_path)
    H->>S: POST /api/baseline/files (snapshot pre-edit)
    A->>A: built-in edit applies, linters run
    A->>H: post_tool (success)
    H->>S: POST /api/notify
    S-->>H: {notify: true, url}
    H-->>U: system_message: review at <url>
    U->>S: opens /review?session=root, polls live diffs
    U->>S: Approve (DELETE) / edit+save (POST /api/content) / Reject (POST /api/rollback)
    A->>H: post_agent (turn end)
    H->>S: POST /api/rejections/take
    S-->>H: {rejections: [...]}
    H-->>A: decision deny: reason lists rolled-back files
```

Key properties: the diff never goes stale (computed against current
disk at request time); the URL is shown once per turn; state is
in-memory, keyed by the root session id, shared with subagents.

## 2. Server discovery and launch (launcher)

```mermaid
graph TD
    A[hook needs the server] --> B[read ~/.aletheia_port]
    B --> C{GET /api/health ok?}
    C -- yes --> D[use the base URL]
    C -- no --> E[flock ~/.aletheia_port.lock]
    E --> F{lock won?}
    F -- no --> G[await health: the winner's server]
    F -- yes --> H{re-check health?}
    H -- yes --> D
    H -- no --> I[spawn detached:<br>setsid python -m aletheia_mcp.main serve]
    I --> J[poll health up to 20 s]
    J --> D
    J -- timeout --> K[stderr note, exit 0: edit proceeds unreviewed]
```

The launch detaches in a new session because Vibe kills background
processes a hook leaves behind; the child's stdio goes to `/dev/null`
so it never holds the hook's pipes. Windows is refused with a message.

## 3. Failed edits and phantom baselines

`pre_tool` fires before the approval prompt, so a baseline can exist
for a file the tool never changed. `post_tool` sees
`tool_status == "failure"` and deletes the just-recorded entry (the
same resolved-path spelling). An approval-prompt denial fires no hook
at all: the GUI renders unchanged-since-baseline entries as ignorable
(no reject, an inline explanation), and "Reject changed" only ever
targets drifted files.

## 4. Reject (rollback) flow and rejection feedback

`rollback_to_baseline(session, paths)` resolves and dedupes, then under
the session lock prechecks every entry (a missing one fails the whole
call before any disk effect, so a change set is never half-rejected),
restores each file atomically (deleting creation-marked files), drops
the entries, and appends the paths to `pending_rejections` — only for
files actually rolled back, so a mid-call disk failure queues nothing.
At the next `post_agent` turn end, the hook takes the queue and denies
the turn; the reason names the files, the on-disk rollback, the review
URL, and the earlier-turn phrasing. The retry cap (3 per turn, shared
with `post_llm`) bounds the loop; a hook failure means Vibe accepts the
answer with a warning (fail-open).

## 5. Plugin installation flow

`aletheia plugin [directory]` copies the bundled
`plugin/` directory (manifest + `ai.mistral.vibe/hooks.toml`) to the
git root's `.vibe/plugins/aletheia/`. Committing the directory opts the
repository into Aletheia; Vibe loads project plugins only in trusted
folders. Re-install is a wholesale replace (stale files cannot
survive); a foreign same-named directory is refused. The hook commands
are `uvx --from epinoia-aletheia aletheia <hook>`, so nothing beyond
`uv` is installed.

## 6. GUI build and packaging flow

`make webui` runs `npm ci && npm run build` in `webui/` and copies the
license/asset sidecars into `src/aletheia_mcp/webui/dist`; the bundle
is **committed** so the wheel ships the GUI without Node at install
time. Rebuild and commit whenever `webui/` sources change.

## 7. Test flow

`make test` runs pytest over `tests/unit` (fast, isolated service per
test) and `tests/integration` (a real `aletheia serve` subprocess with
its own `ALETHEIA_PORT_FILE`, then the full HTTP loop and the four
hooks end-to-end). Everything is loopback-only. `make check` gates with
mypy + ruff + `uv lock --locked`.
