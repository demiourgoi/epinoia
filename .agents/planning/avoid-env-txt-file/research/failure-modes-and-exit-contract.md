# Research: failure modes and the exit-code contract

Sources: `skills/autonomous-pdd/scripts/launch_container.py` (current checkout),
`skills/autonomous-pdd/scripts/gen_container_config.py`, and
`tests/skills/autonomous-pdd/test-autonomous-pdd.sh`.

## Existing exit-code contract (launch_container.py:14-17 docstring)

- **0** — success; stdout is the operator report.
- **2** — caller errors: bad/unknown options, missing `--checkout-root` /
  `--project-git-branch`, unsupported harness, checkout root not a directory,
  missing read-only mount entry, missing/incomplete generated run directory
  (`params.json`, `vibe/` files, previously `env.txt`), drifted parameters vs
  `params.json`.
- **3** — runtime prerequisites: `docker`/`git` binary missing, image missing,
  no resolvable git identity, unset `MISTRAL_API_KEY`
  (`launch_container.py:398-403`), failed `docker run`.

The hermetic tests pin these: unset key → exit 3 +
`MISTRAL_API_KEY is not set` (test-autonomous-pdd.sh:1330-1336); missing run
dir → exit 2 naming `gen_container_config.py` (1338-1344); drift → exit 2
(1346-1372); docker run failure → exit 3 (1402-1408); missing docker/git →
exit 3 (1410-1424).

## New failure matrix for the key file (decision)

All key-file failures are **runtime prerequisites → exit 3**, checked right
after the image check and before the run-directory checks (same position as
the old env check at launch_container.py:398-403), so a bad key fails fast
before any mount/identity work. Every message is prefixed `launch_container.py:`
by the existing `die()`.

| # | Condition | Detection | Exit | Message |
| --- | --- | --- | --- | --- |
| K1 | `~/.mistral_key` missing | `path.exists()` / `is_file()` | 3 | `MISTRAL_API_KEY is not set: ~/.mistral_key is missing; create it with an editor (one raw key line) and run: chmod 600 ~/.mistral_key` |
| K2 | not a regular file (dir, fifo, …) or unreadable | `stat.S_ISREG` / `OSError` on `read_text` | 3 | `cannot read ~/.mistral_key: <oserror>; the launcher reads the raw key there (mode 600)` |
| K3 | mode ≠ 0600 | `stat.S_IMODE(os.stat(path).st_mode) != 0o600` | 3 | `~/.mistral_key must have mode 600 (got 0NNN); run: chmod 600 ~/.mistral_key` |
| K4 | empty after `.strip()` | `not key` | 3 | `MISTRAL_API_KEY is not set: ~/.mistral_key is empty; put the raw key in it as a single line` |
| K5 | embedded newline/CR after strip | `"\n" in key or "\r" in key` | 3 | `~/.mistral_key must contain a single line (the raw key), not an export statement or multiple lines` |

Contract notes:

- K1 and K4 keep the exact substring `MISTRAL_API_KEY is not set` so the
  existing tested stderr contract (test-autonomous-pdd.sh:1335) and operator
  tooling keep matching; the tests are re-pointed at the file source (fake
  `HOME` without the file) but the substring is preserved deliberately.
- The check order is: exists → stat (regular + mode) → read → strip →
  non-empty → single line. Mode is checked **before** reading the contents so
  a wrong-mode file's contents are never even loaded into the process.
- The old generator-side newline check (gen_container_config.py:268, exit 2)
  disappears with `write_env_file`; K5 replaces it at the launcher.
- `Path.home()` respects `HOME`, which is how the hermetic tests inject a
  fixture home (`LAUNCH_HOME`, test-autonomous-pdd.sh:1130-1131) — no
  extra flag is needed.

## What does NOT change

- Exit 2 cases and messages (parameters, run directory, mounts, drift) are
  untouched; `params.json` fields are unchanged, so old run directories still
  pass the drift guard.
- `docker run` failure still exits 3 with docker's stderr passed through.
- The generator's exit codes: with `write_env_file` removed it no longer has
  key-related failures at all (it never sees the key); its remaining contract
  (0 / 2 bad parameters / 3 incomplete installation or filesystem failure)
  is unchanged.

## Mermaid: where the key check sits in the launcher flow

```mermaid
flowchart TD
    A[parse args, harness, checkout-root] --> B{docker and git binaries?}
    B -- no --> E3a[exit 3: docker/git is required]
    B -- yes --> C{image exists?}
    C -- no --> E3b[exit 3: image not found + setup.py hint]
    C -- yes --> K{load ~/.mistral_key:<br/>exists, regular, mode 600,<br/>readable, non-empty, single line}
    K -- fails --> E3c[exit 3: K1-K5 message]
    K -- ok --> F[os.environ MISTRAL_API_KEY = key]
    F --> G{run dir: vibe/ files + params.json?}
    G -- no --> E2a[exit 2: run gen_container_config.py]
    G -- yes --> H{params match?}
    H -- no --> E2b[exit 2: drifted parameter]
    H -- yes --> I[mounts + identity + name]
    I --> J[docker run --env MISTRAL_API_KEY …]
    J -- fails --> E3d[exit 3: docker run failed]
    J -- ok --> R[stdout: operator report, exit 0]
```
