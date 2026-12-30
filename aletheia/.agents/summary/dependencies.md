# Dependencies — aletheia

<!-- tags: dependencies, stack -->

From `pyproject.toml` (runtime), the dev dependency group, and
`webui/package.json` (GUI).

## Python runtime dependencies

<!-- tags: python, runtime-deps -->

| Package | Version | Used for |
| --- | --- | --- |
| `cyclopts` | >=4.23.0 | The `aletheia` CLI (`App`; `serve` command and default, `hook-*` and `plugin` subcommands) |
| `pydantic` | >=2.13.4 | Base for settings models |
| `pydantic-settings` | >=2.15.0 | `Settings` reading `ALETHEIA_*` env vars |
| `starlette` | >=0.48.0 | The review web app: routes, `LoopbackGuard` middleware, `StaticFiles`, JSON/file responses |
| `uvicorn` | >=0.38.0 | ASGI server for the standalone loopback review server |

Only the server imports Starlette/uvicorn/pydantic — the CLI module
keeps those imports inside `serve()` (a unit test enforces this). The
hook entry points and the launcher are **standard library only**
(`json`, `urllib`, `fcntl`, `subprocess`, `threading`, `pathlib`) —
each hook is a fresh process per edit and must spawn fast, and the
daemon is launched detached. `fastmcp` and `tomlkit` left with the MCP
layer and the config-mutation installer.

## Python dev dependencies

<!-- tags: python, dev-deps -->

| Package | Version | Used for |
| --- | --- | --- |
| `pytest` | >=9.0.2 | test runner (`testpaths = ["tests"]`) |
| `mypy` | >=1.19.1 | type checking over `src` (`disallow_untyped_defs`, `check_untyped_defs`, `warn_return_any`, …; uvicorn imports ignored) |
| `ruff` | >=0.15.7 | lint + format; target `py314`, line length 120; tests relax S101/S310/S603; the hooks relax S310 (they only talk to the loopback server found via the port file); `.agents` excluded |
| `httpx2` | >=2.18.4 | Starlette `TestClient` HTTP backend (web API tests) |

## Build / packaging

- **hatchling** build backend; wheel packages `src/aletheia_mcp`
  (including the plugin directory and the committed GUI bundle);
  sdist adds `src/aletheia_mcp/webui/dist` as an artifact.
- Console script: `aletheia = "aletheia_mcp.main:app"`. Distribution
  name `epinoia-aletheia` (`aletheia` is taken on PyPI).
- Toolchain: **uv** for env/lock (`uv.lock`, `uv sync`,
  `uv lock --locked`), Python pinned to 3.14. The plugin's hooks invoke
  `uvx --from epinoia-aletheia aletheia <hook>`, so releases must be
  published (`make publish` at the repo root).

## GUI (`webui/package.json`)

<!-- tags: gui, npm-deps -->

| Package | Version | Used for |
| --- | --- | --- |
| `react`, `react-dom` | ^18.3.1 | the review page UI |
| `@codemirror/merge`, `@codemirror/state`, `@codemirror/view` | ^6.x | side-by-side merge diff view with an editable right pane |
| `vite`, `@vitejs/plugin-react` | ^6 / ^4 | dev server + production build (`tsc -b && vite build`) |
| `typescript`, `@types/react`, `@types/react-dom` | ^5.7 / ^18 | type checking of the GUI sources |

Third-party GUI components (React, CodeMirror 6, Vite — all MIT) are
tracked in the repository-root `THIRD-PARTY-NOTICES.md` and
`REUSE.toml`; the built bundle carries a `LICENSE` sidecar copied by
`make webui`.

## Why these choices (design rationale)

- **Hooks + plugin over tool replacement**: the host's editing
  primitives are assumed by skills and conventions; replacing them was
  the only reason the MCP server existed. Net result: a large deletion
  and no config mutation. Accepted cost: Vibe plugin support is
  experimental.
- **Stdlib-only hooks**: each edit spawns `pre_tool` + `post_tool`
  processes through `uvx`; importing the server stack per edit would
  dwarf the HTTP call itself.
- **One machine-wide server + root-session keying**: hooks are
  separate processes with no shared memory, so the port file (with
  health check and flock) is the discovery mechanism, and the root
  session id is the isolation mechanism.
- **Starlette + uvicorn for the GUI backend**: minimal ASGI stack;
  the `LoopbackGuard` middleware pattern maps directly onto Starlette.
- **CodeMirror 6 merge view**: side-by-side diff with an editable pane
  (user tweaks before approving) out of the box.
- **Committed dist bundle**: the published wheel must serve the GUI
  without Node at install time, so `make webui` output is checked in.
- **In-memory baselines**: review state belongs to sessions, not
  projects; nothing needs to survive the server process, and the
  store stays trivially consistent (single process, lock-guarded).
