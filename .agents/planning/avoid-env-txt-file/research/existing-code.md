# Research: how env.txt works today (existing code)

Sources: the autonomous-pdd skill sources and tests in this repository. All
paths are relative to the repository root; line numbers refer to the current
checkout of branch `avoid-env-txt-file`.

## The current flow

1. `skills/autonomous-pdd/scripts/gen_container_config.py` (SOP step 3a)
   writes the run directory `{checkout_root}.run/`:
   - `vibe/config.toml`, `vibe/agents/*.toml`, `vibe/manager-prompt.md`
     (rendered from `skills/autonomous-pdd/harness/vibe/` templates),
   - `params.json` (host-only drift record),
   - `env.txt`, mode 600, containing exactly `MISTRAL_API_KEY=<key>\n`
     — written by `write_env_file()` at
     `skills/autonomous-pdd/scripts/gen_container_config.py:251-270` via
     `write_private_file()` (`:192-200`, `os.open` with `0o600` + `chmod`).
   - Module docstring documents this at `gen_container_config.py:8-16`.
   - The key comes from the ambient environment:
     `os.environ.get("MISTRAL_API_KEY")` at `gen_container_config.py:253`.
     When unset, the generator warns (`MISTRAL_API_KEY is not set`,
     `:262-265`) and removes any stale `env.txt` (`:255-261`).
   - A newline in the key is rejected with exit 2 (`:268`).
   - `check_env_placement()` (`:216-248`) refuses (exit 2) to leave `env.txt`
     inside a git work tree that does not ignore it, and deletes an existing
     file in that case. It uses a local `run_git()` helper (`:202-214`).
2. `skills/autonomous-pdd/scripts/launch_container.py` (SOP steps 3b-4):
   - refuses to start when `MISTRAL_API_KEY` is unset: exit 3 with
     `MISTRAL_API_KEY is not set; … (the key is passed through the run
     directory's env.txt)` at `launch_container.py:398-403`;
   - requires `run_dir/env.txt` to exist: `launch_container.py:419-424`
     (exit 2);
   - passes `--env-file <run_dir>/env.txt` to `docker run` at
     `launch_container.py:462-463`; all other env vars are passed as
     explicit `-e KEY=VALUE` pairs built by `run_env()`
     (`scripts/run_config.py:56-73`) and `identity_env()`
     (`launch_container.py:262-293`).
   - Exit-code contract (docstring `launch_container.py:14-17`): 0 success;
     2 bad parameters / missing run directory / missing read-only mount;
     3 missing docker/image/identity, unset `MISTRAL_API_KEY`, failed docker
     invocation.
3. Mounts: only `run_dir/vibe` is mounted (at `/home/agent/.vibe`,
   `launch_container.py:283`); `env.txt` and `params.json` stay host-only.
   The checkout is mounted rw at `/workspace` (`run_config.py:14`).
4. The image (`skills/autonomous-pdd/assets/Dockerfile`) never receives or
   bakes the key; the container's Vibe CLI reads `MISTRAL_API_KEY` from its
   process environment at runtime.

## Current data flow (as-is)

```mermaid
sequenceDiagram
    participant Op as Operator shell
    participant Gen as gen_container_config.py
    participant Run as {checkout_root}.run/
    participant L as launch_container.py
    participant D as docker CLI
    participant C as container (Vibe)
    Op->>Gen: export MISTRAL_API_KEY=<key>, then run generator
    Gen->>Run: write env.txt (mode 600, MISTRAL_API_KEY=<key>)
    Gen->>Run: write params.json + vibe/
    Op->>L: run launcher
    L->>L: check env MISTRAL_API_KEY set (exit 3 if not)
    L->>L: check run/env.txt exists (exit 2 if not)
    L->>D: docker run --env-file run/env.txt -e PDD_* …
    D->>C: container env contains MISTRAL_API_KEY
    Note over Run: env.txt holds the live key on disk beside the checkout
```

## Test anchors for the current behavior

- `tests/skills/autonomous-pdd/test-autonomous-pdd.sh`:
  - gen writes env.txt: lines 766-770 (`assert_exists`, `assert_missing` under
    `vibe/`, `assert_mode 600`, content grep `^MISTRAL_API_KEY=fixture-key-123$`);
  - key-never-in-mounted-subtree check: lines 1038-1043;
  - unset-key warning + stale removal: lines 1044-1049;
  - wrapper-work-tree guard: lines 1051-1086 (exit 2, `is not ignored there`,
    stale removal, ignored case exits 0);
  - launcher `--env-file` assertion: line 1242
    (`assert_file_grep "--env-file $LAUNCH_RUN/env.txt" "$LAUNCH_LOG"`);
  - launcher unset-key failure: lines 1330-1336 (exit 3 +
    `MISTRAL_API_KEY is not set`);
  - doc assertions: lines 1797-1814 (README/SKILL key page, `git work tree`,
    `off disk`).
- `tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh`: cleanup
  `rm -f "$E2E_RUN/env.txt"` (line 27), `MISTRAL_API_KEY` prerequisite
  (lines 42-44), env.txt assertions (lines 141-142).

## Knowledge-base anchors

- `AGENTS.md` convention 15 (line 109) documents env.txt + the generator's
  unignored-work-tree refusal; convention 7 (line 101) names `MISTRAL_API_KEY`
  as an e2e prerequisite.
- `.agents/summary/interfaces.md:42-43, 217, 252, 264`;
  `.agents/summary/data_models.md:122-138`;
  `.agents/summary/architecture.md:88, 109, 121`;
  `.agents/summary/components.md:40`;
  `.agents/summary/review_notes.md:36` (Vibe DEBUG logs share env.txt's trust
  domain).
