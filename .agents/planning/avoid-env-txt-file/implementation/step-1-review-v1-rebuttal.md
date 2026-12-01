# Step 1 review round 1 — rebuttal

All three findings are **accepted** and fixed. The artifacts reviewed were
`skills/autonomous-pdd/scripts/launch_container.py` (whole file) and the
launcher part of `tests/skills/autonomous-pdd/test-autonomous-pdd.sh`.

## Finding 1 (must fix) — undecodable and NUL-bearing key files escaped the exit-3 contract: **accept**

Confirmed against the code at the reviewed revision: `path.read_text()`
(:184) was guarded by `except OSError` only, so a `UnicodeDecodeError` (a
`ValueError`, not an `OSError`) escaped `die()` entirely, and
`os.environ["MISTRAL_API_KEY"] = key` (:206) raised `ValueError: embedded null
byte` for a NUL-bearing file. Both produced a traceback and exit 1, which
contradicts the module docstring, R5, and the working agreement that keeps the
0/2/3 exit-code classes.

Fixed in `launch_container.py`:

- the read guard is now `except (OSError, UnicodeDecodeError) as exc:` with the
  same `die(3, f"cannot read {path}: {exc}; {KEY_READ_HINT}")` message, so a
  binary file reports the ordinary launcher hint;
- a new check `if "\x00" in key:` runs after the single-line check and before
  the assignment check and exits 3 with
  `f"{path} must hold the raw key without NUL bytes; save it as one plain-text
  line"`, so the value is rejected before it can reach `os.environ`;
- the docstring now says "readable as UTF-8 text", "free of NUL bytes", and
  mentions the BOM rule (finding 3).

Two cases were added to the K group beside K4, in the same keyless home: a
mode-600 file holding `\377\376fixture-key` and one holding
`fixture-key\000x`. Each asserts exit 3, the matching message,
`assert_err_not_grep 'Traceback'`, and no `^run ` line on the docker stub log.
Test-first: both cases went red on the unpatched loader (`rc=1, want 3`,
"prints no traceback …" failing) and pass now.

## Finding 2 (should fix) — R1's "the ambient variable is not consulted" was untested: **accept**

The reviewer is right that scrubbing `MISTRAL_API_KEY` in every launcher env
array (`$LAUNCH_ENV`, `$LAUNCH_NOID_ENV`, `$LAUNCH_NAMEONLY_ENV`,
`$LAUNCH_XDG_ENV`, `$LAUNCH_SPARSE_ENV`, `$LAUNCH_KEYLESS_ENV`) meant no run
ever started with a host key exported, so a regression that preferred the
environment (or skipped validation when the variable was set) would have
passed all 674 tests.

Fixed in `test-autonomous-pdd.sh`: new group "launch_container.py: the key file
wins over the ambient environment" with
`LAUNCH_KEYLESS_AMBIENT_ENV` — the same keyless home, but with
`MISTRAL_API_KEY="stale-ambient-key"` instead of `env -u`. It asserts exit 3,
`MISTRAL_API_KEY is not set: <key file> is missing` (so the failure names the
file, not the variable), and no `^run ` line. The positive half of R1 rides on
the BOM case in the same group: with the ambient key still exported, a valid
key file launches the container and the docker client's inherited value is the
file's key (see finding 3), i.e. the export is overwritten rather than
consulted.

## Finding 3 (nice to have) — a UTF-8 BOM was kept as part of the key: **accept**

Confirmed: `text.strip()` does not remove U+FEFF, so an "UTF-8 with BOM" save
yielded `"\ufeff<key>"`; the loader then accepted it and the run went on to the
run-directory check. From Step 2 on, that stray character reaches docker and
surfaces as an opaque 401.

Fixed in `launch_container.py`: `key = text.removeprefix("\ufeff").strip()`
(exactly one leading BOM), placed before the non-empty check so a BOM-only file
still reports the empty-file message. New case in the ambient group: a mode-600
file holding `\357\273\277fixture-key` launches (exit 0) and the docker client's
environment carries exactly `fixture-key`. To observe the value at Step 1 — the
docker argv still uses `--env-file`, so the key never enters argv — the docker
stub gained an inert hook, `DOCKER_STUB_ENV_DUMP`, that writes
`${MISTRAL_API_KEY-}` when `run` is called; the case compares the dump
byte-for-byte with a `fixture-key` file (`assert_files_eq`). Test-first: the
case went red with a dump that differed only by the BOM, and passes now.

## Nothing weakened, and what stays as it was

No existing assertion was deleted or loosened; the group kept its K1–K7 cases
in the design's order (the new NUL check sits between "single line" and the
assignment check, and the BOM strip happens inside the read step), the exit
codes 0/2/3 and the pinned substrings (`MISTRAL_API_KEY is not set`,
`cannot read`, `mode 600`, `single line`, `raw key only`) are unchanged, and
Step 1's deliberate incompleteness (`--env-file` and the `env.txt` existence
check, plus the e2e prerequisite) is untouched. Step 1's Implementation notes
in `implementation/plan.md` were updated for the three fixes.

Results after the fixes: `/workspace/tests/run.sh` →
`test-autonomous-pdd.sh: 687 tests, 0 failures` (674 before, +13: 8 for the
decode/NUL cases, 5 for the ambient/BOM group); the only failing suite is
`tests/test-install.sh` (42 failures, all `rc=127` because `make` is not
installed here — pre-existing and untouched by this round). Gates:
`uvx ruff check` → "All checks passed!", `uvx ruff format --check` → "10 files
already formatted", `uvx mypy --python-version 3.11` → "Success: no issues
found in 10 source files".
