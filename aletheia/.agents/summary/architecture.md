# Architecture — aletheia

<!-- tags: architecture, design, invariants -->

## Overview

Aletheia is hook-native: the host agent keeps its built-in
`edit`/`write_file` tools, and review happens beside them. Two kinds of
processes make up the system:

```mermaid
graph TB
    V[Vibe CLI session<br>built-in edit / write_file] --> H1[pre_tool hook<br>hooks/record.py]
    V --> H2[post_tool hook<br>hooks/notify.py]
    V --> H3[post_agent hook<br>hooks/review.py]
    V --> H4[session_start hook<br>hooks/session.py]
    H1 & H2 & H3 --> L[launcher<br>hooks/launcher.py — port file + health check + flock relaunch]
    L -->|HTTP loopback| S[aletheia serve<br>web/server.py — daemon]
    S --> A[Starlette app<br>web/app.py]
    A --> R[ReviewService<br>review/service.py — session-keyed]
    R --> B[BaselineStore<br>review/baselines.py — per session]
    R --> D[disk / diffs / roots<br>review/]
    U[User browser] -->|/review?session=root| A
```

- **The hooks** are lean, standard-library-only processes spawned by
  Vibe (`uvx --from epinoia-aletheia aletheia <hook>`). Each parses the
  Vibe payload from stdin, makes at most one localhost HTTP request,
  and exits. They never import uvicorn/Starlette/pydantic (D9).
- **The review server** (`aletheia serve`) is one machine-wide
  daemon, launched lazily by the first hook that needs it. It binds
  `ALETHEIA_HOST` (default `127.0.0.1`) on port 0, discovers the
  OS-assigned port, and publishes it in `~/.aletheia_port` with an
  atomic replace.
- **The launcher** (`hooks/launcher.py`) health-checks the port file's
  server on every read; a dead server is relaunched under an exclusive
  `flock` on `~/.aletheia_port.lock`, re-checked after winning the lock
  (two racing hooks are safe), and the port file is rewritten only by
  a healthy winner. The launch detaches with `start_new_session=True`
  (`setsid(2)`), because the Vibe hook contract kills background
  processes a hook leaves behind. Windows is refused with a message.

## Design invariants

<!-- tags: invariants -->

1. **Live diff.** The baseline holds a pre-edit snapshot; every diff is
   computed against the *current* working-directory content at request
   time, so the review page never goes stale while the agent keeps
   editing.
2. **Root-session keying.** Every stateful API call carries the root
   session id (`parent_session_id` or `session_id` of the hook
   payload). The parent agent and all its subagents share one review;
   concurrent sessions are isolated. The id is namespacing, not
   authentication — acceptable behind `LoopbackGuard`.
3. **Port file as cache, never truth.** Health check on every read;
   relaunch under lock on failure; never deleted on shutdown (shutdown
   code does not run on SIGKILL, crash, or laptop sleep).
4. **Fail-open hooks.** Any hook failure is a stderr note and exit 0;
   `strict = false` in the plugin's hooks.toml. A broken review
   side-channel must never block an edit.
5. **Phantom cleanup, not prevention.** `pre_tool` fires before the
   approval prompt, so a baseline can exist for a never-applied edit.
   `post_tool` deletes the entry on `tool_status == "failure"`; the
   approval-prompt denial fires no hook at all, so the GUI treats
   unchanged-since-baseline entries as ignorable.
6. **Trusted-root confinement.** The recorder hook resolves the edited
   path (following symlinks) and requires containment in the git
   repository root of the hook's `cwd`; the server re-checks the same
   invariant (defense in depth).
7. **Atomic disk effects.** `review/disk.py` is the only module that
   writes or deletes files; writes use a temp file in the same
   directory plus `os.replace`, and the server never creates parent
   directories.
8. **Bounded memory.** Ended sessions (empty store, no pending
   rejections) are pruned when the session map passes 64 entries; a
   session under review is never pruned.

## Module map

```mermaid
graph LR
    subgraph package src/aletheia_mcp
    main[main.py<br>cyclopts CLI] --> hooks
    hooks[hooks/<br>payload, http, launcher, record, notify, review, session]
    hooks --> ports[ports.py<br>port file]
    web[web/<br>Starlette + uvicorn] --> review
    review[review/<br>core] --> ports
    plugin[plugin/<br>manifest + hooks.toml]
    main --> install[plugin_install.py]
    settings[settings.py] --> web
    errors[errors.py] --> review
    end
```

| Module | Role |
| --- | --- |
| `main.py` | cyclopts CLI: default `serve`; `hook-*` commands; `plugin` |
| `hooks/payload.py` | Vibe payload parsing: root session id, edited path |
| `hooks/http.py` | one-shot urllib JSON call (`None` on any failure) |
| `hooks/launcher.py` | port-file discovery, health check, flock-guarded daemon relaunch |
| `hooks/record.py` | `pre_tool`: baseline the edit target; refuse out-of-tree |
| `hooks/notify.py` | `post_tool`: phantom cleanup; review URL once per turn |
| `hooks/review.py` | `post_agent`: take rejections; deny the turn |
| `hooks/session.py` | `session_start`: one static model-context line |
| `ports.py` | the machine-wide port file (stdlib only) |
| `review/service.py` | `ReviewService`: session-keyed dispatch; `get_service` |
| `review/baselines.py` | `Baseline`, `BaselineStore`, `read_text_or_none` |
| `review/diffs.py` | `unified_diff`, `has_text_change` |
| `review/disk.py` | atomic `write_text` / `delete` |
| `review/roots.py` | `git_root`, `trusted_root`, `contains` |
| `web/app.py` | session-scoped Starlette routes, `LoopbackGuard` |
| `web/server.py` | standalone uvicorn; publishes the port file |
| `plugin/` | the shipped Vibe plugin (`plugin.json`, `ai.mistral.vibe/hooks.toml`) |
| `plugin_install.py` | `aletheia plugin`: copy the plugin into the project |
| `settings.py` | pydantic-settings `Settings` (`ALETHEIA_HOST`) |
| `errors.py` | domain error hierarchy rooted at `AletheiaError` |
| `webui/dist/` | committed built GUI bundle (generated; never hand-edit) |
