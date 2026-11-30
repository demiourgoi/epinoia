# Research: secret handling — `--env` vs `--env-file`, and every leak surface

External sources (durable URLs):

- Docker CLI `docker run` reference (`--env` / `-e` and `--env-file`):
  <https://docs.docker.com/reference/cli/docker/container/run/>
- Docker CLI reference index: <https://docs.docker.com/reference/cli/docker.md>
- Docker security overview (environment variables of containers are visible to
  anyone with access to the container/daemon, e.g. via `docker inspect`):
  <https://docs.docker.com/engine/security/>
- OWASP — secrets in environment variables / process argv:
  <https://cheatsheetseries.owasp.org/cheatsheets/Secrets_Management_Cheat_Sheet.html>

## Docker mechanics (researched from the Docker docs above)

- `--env-file FILE` makes the docker client parse `FILE` as `KEY=VALUE` lines
  and inject them into the container environment. The file must be readable
  by the client; its path appears in the client argv, its *contents* do not.
- `-e KEY` / `--env KEY` (no `=`) tells the client to copy the value of `KEY`
  **from the docker client process's own environment** into the container.
  The value never appears in the client's argv.
- `-e KEY=VALUE` puts the value in the client argv (visible in `ps`) — this is
  what the change must avoid for the key. The launcher already uses `-e
  KEY=VALUE` for non-secret values (`PDD_*`, `GIT_*`), which is fine.
- Either way, the variable ends up in the container's `Config.Env`, so
  `docker inspect <c> --format '{{.Config.Env}}'` shows it, and
  `/proc/<pid>/environ` inside the container exposes it to same-uid processes.
  This was equally true with `--env-file`; the change is not a regression here.

## Leak-surface matrix for the new design

`~/.mistral_key` (mode 600) → `launch_container.py` process env → docker client
env → container env → Vibe process env.

| Surface | Old (`--env-file run/env.txt`) | New (`--env MISTRAL_API_KEY`) |
| --- | --- | --- |
| File beside the checkout (`{checkout_root}.run/env.txt`) | **leaks** (copyable secret near agents; needs wrapper-repo guard) | gone; stale copies are unlinked |
| Committed via `git add -A` in a wrapper repo | possible unless ignored | impossible (no file) |
| Docker client argv / `ps` | path only, no value | name only, no value |
| Launcher process `/proc/<pid>/environ` | no (key not in launcher env) | yes (same uid / root only) |
| Docker client process env while running | no | yes (transient, same uid / root) |
| `docker inspect .Config.Env` | yes | yes (unchanged) |
| `/proc/self/environ` inside container | yes | yes (unchanged) |
| Shell history | only if operator types the key | only if operator types the key (docs: use an editor) |
| Vibe DEBUG logs in mounted `run/vibe/logs/` | possible header capture (pre-existing, unaudited — `.agents/summary/review_notes.md:36`) | unchanged risk; the key is still a process env var |
| Mounted Vibe home `/home/agent/.vibe` | no key file | no key file |
| Image layers | no | no |
| Test docker-stub log (`"$*"` of argv) | no value | no value (new test asserts this) |

## Why the residual risks are acceptable (decision rationale)

The threat model of the rough idea is "a copyable secret file in a directory
close to agents" — i.e. anything that can be committed, copied, backed up, or
read by another local user. Process-environment exposure is limited to the
same uid and root, who can already read `~/.mistral_key` (mode 600) itself, so
the new design strictly dominates the old one: it removes the file and the
argv/path exposure class while adding only same-uid process-env exposure, which
is inherent to "Vibe needs the key in its environment" (the SKILL.md pitfall
"The API key boundary", `skills/autonomous-pdd/SKILL.md:225-233`, already
documents the docker-inspect and `/proc` exposure honestly and forbids
describing the key as unreadable inside the container).

## Mode 600 enforcement

- `os.stat(path)` (follows symlinks) → require `stat.S_ISREG` and
  `stat.S_IMODE(mode) == 0o600`; otherwise exit 3 with a `chmod 600` remedy.
- Rationale for exact 600 (not "at most 600", not 400/600 both): one documented
  mode, trivially testable, matches the rough idea ("created with 600
  permissions"). Group/world read bits are the exposure being removed, so any
  deviation is rejected rather than warned about.
- Residual: ACLs and symlinks-to-600-files are out of scope; the operator's
  home-directory hygiene is assumed (documented in the README).

## New data flow (to-be)

```mermaid
sequenceDiagram
    participant Op as Operator
    participant KF as ~/.mistral_key (mode 600, raw key)
    participant L as launch_container.py
    participant D as docker CLI (inherits env)
    participant C as container (Vibe)
    Op->>KF: create with editor, chmod 600 (one raw key line)
    L->>KF: in order: exists? regular file? mode == 600? read? non-empty? single line? not a KEY=VALUE assignment?
    alt any check fails
        L-->>Op: exit 3, launch_container.py: <reason> K1-K7 (missing/empty keep "MISTRAL_API_KEY is not set")
    end
    L->>L: os.environ["MISTRAL_API_KEY"] = key
    L->>D: docker run --env MISTRAL_API_KEY -e PDD_* … (value NOT in argv)
    D->>C: container env has MISTRAL_API_KEY (docker inspect / /proc exposure: accepted)
    Note over L,C: key exists on disk only in ~/.mistral_key
```
