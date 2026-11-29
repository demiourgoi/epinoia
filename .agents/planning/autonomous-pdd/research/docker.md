# Research: Docker setup

Sources:
- https://docs.docker.com/reference/cli/docker.md (CLI reference, to be
  linked from `skills/autonomous-pdd/references/references.md`)
- Vibe install docs: https://docs.mistral.ai/llms/vibe/code/llms.txt
- General Docker/base-image knowledge (no external fetch performed for image
  comparison; the choice below can be validated during implementation).

## Base image choice

Requirements from the rough idea: secure, open source, lightweight, and must
preinstall: Mistral Vibe CLI, opencode, uv, sdkman, nvm (+ LTS Node).

| Candidate | Pros | Cons |
| --- | --- | --- |
| `alpine` | tiny (~5 MB) | musl libc; sdkman/Java and many npm/electron-ish tools assume glibc; nvm/node on musl is a known source of breakage |
| `debian:bookworm-slim` | glibc, ~75 MB, official, minimal, apt; everything in the toolchain works | bigger than alpine (still small) |
| `ubuntu:24.04` | glibc, very well supported, LTS | larger than debian-slim, more preinstalled cruft |

**Recommendation: `debian:bookworm-slim`.** All the preinstalled tools
(uv, sdkman, nvm, opencode, vibe) are curl/bash-based installers that assume
a glibc environment; alpine's musl makes Java (sdkman) and Node tooling
fragile. `debian:bookworm-slim` is the standard "small but boring" choice.

## Dockerfile sketch (findings that drive it)

- Base packages needed by the installers: `ca-certificates`, `curl`, `bash`,
  `git`, `unzip`, `zip` (sdkman), `procps` (sdkman quirk), plus `ripgrep`
  (the rough idea assumes `rg` inside the container).
- Install order: uv (`curl -LsSf https://astral.sh/uv/install.sh | sh`) →
  vibe (`uv tool install --python 3.14 mistral-vibe`) → sdkman
  (`curl -s "https://get.sdkman.io" | bash`) → nvm
  (`curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.41.0/install.sh | bash`
  then `nvm install --lts && nvm use --lts`) → opencode
  (`curl -fsSL https://opencode.ai/install | bash` or via npm).
- Install per-user (non-root `appuser`) rather than as root: the harnesses
  (`~/.vibe`, `~/.sdkman`, `~/.nvm`) are home-directory based, and running
  the session as non-root is the secure default. HOME must be set
  consistently for `docker exec` shells.
  (Superseded by the detailed design: the fixed non-root user is `agent`,
  home `/home/agent`.)
- A pinned tag (e.g. `FROM debian:bookworm-slim@sha256:...` or at least a
  fixed release tag) keeps builds reproducible; document digest pinning as a
  hardening follow-up.
- The setup script builds the image if not built locally already
  (`docker build -t <image-name> skills/autonomous-pdd/assets/`).

## `docker run` invocation (findings that drive it)

- Name: `{project_git_branch}`, suffix `-1`, `-2`, ... if taken
  (`docker ps -a --format` to check).
- Detached with a TTY: `docker run -d -it ...` — `-it` keeps stdin alive so
  the operator can `docker exec -it <name> bash` into the harness session
  later; progress is visible via `docker logs -f <name>`.
- No `--rm`: the container persists for inspection.
- Consider `--init` (PID 1 signal handling / zombie reaping) since the
  container supervises long-lived agent processes.
- Mounts:
  - worktree → read-write (`-v <worktree>:<worktree>`) at the **same host
    path** so PDD artifact paths and git metadata stay consistent;
  - `read_only_mount_paths` and `tools_mount_paths` → read-only
    (`-v <path>:<path>:ro`), skipping non-existent paths; `~/.m2` from the
    hardcoded read-write exception list;
  - `~/.gitconfig` read-only if present (git identity);
  - harness dirs (skills, custom agents, generated config) → read-only,
    via `VIBE_HOME`/`agent_paths`/`skill_paths` so vibe finds them;
  - mount the *same* absolute paths inside and outside so agent
    instructions that name mount paths are valid in both worlds.
- Env: `-e MISTRAL_API_KEY` (forwarded from the host; required for vibe
  inside the container), plus `GIT_AUTHOR_*`/identity only if the
  `~/.gitconfig` mount is absent.
- Read-only mounts of files (like `~/.gitconfig`) require the parent
  directory mount trick or `--mount type=bind` with a file source; bind
  mounts of single files work but inode-swap edits on the host won't
  propagate — acceptable for config files.

## Log readability

The harness session should run in programmatic mode with
`--output streaming` (see `research/vibe-cli.md`), so `docker logs` shows a
steady stream of one-JSON-per-message progress instead of TUI escape codes.
The SOP step "use the right format setting for {harness} CLI" resolves to
that flag for the `vibe` harness.

## What the container prints at the end (SOP step 4)

The SOP prints for the operator: container name, `docker logs -f <name>`,
and `docker exec -it <name> bash` — deterministic string building that
belongs in a `scripts/` helper, not prose.
