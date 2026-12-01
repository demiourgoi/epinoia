# Step 1 review — round 1: launcher reads and validates `~/.mistral_key` (K1–K7)

## Summary of what I verified, and how

- Read the plan's "Working agreements", the Step 1 section and its
  Implementation notes, then the design's R1, R2, R5, R9, the K1–K7 error
  matrix and the Testing Strategy. Reviewed the committed diff (`git show HEAD`)
  and then the whole of `launch_container.py` and the launcher part of
  `test-autonomous-pdd.sh` plus `lib.sh`, not only the diff.
- Ran the hermetic suite: `/workspace/tests/run.sh` →
  `test-autonomous-pdd.sh: 674 tests, 0 failures`; the only failing suite is
  `test-install.sh`, and all of its failures are `rc=127` because `make` is not
  installed here (the suite drives the Makefile's `install` target).
- Ran the gates directly (uvx cache under the gitignored `.local/uv-cache`):
  `ruff check`, `ruff format --check` and `mypy --python-version 3.11` over
  `skills/autonomous-pdd/scripts` are all clean, matching the notes.
  `uvx reuse lint` fails on 16 files, all `.agents/planning/**` artifacts plus
  the tracked `avoid_env.txt_file.md`; none is a file this step's diff touches,
  so it is pre-existing and belongs to Step 5 as the notes say.
- Drove the real launcher with a stub `docker` and a throwaway `HOME` under the
  gitignored `.local/review-probe`: the K1, K3, K6 and K7 messages and exit
  codes match the design matrix character for character, the mode check fires
  before the file is read (a mode-644 binary file reports `got 0644`, not a
  decode error), and a valid mode-600 `fixture-key` file passes the loader and
  then stops at the run-directory check (exit 2), which is exactly Step 1's
  intended state. No network, no real Docker, nothing in the repository
  modified (`git status` clean; only `.local/` ignored).
- Counted the Implementation-notes claims against the code: the three fixture
  homes do get `fixture-key` in a mode-600 `.mistral_key`
  (`$LAUNCH_HOME` :1185-1186, `$LAUNCH_XDG` :1575-1576, `$LAUNCH_SPARSE`
  :1636-1637); no launcher run sets `MISTRAL_API_KEY` any more; the new group
  holds exactly the claimed 32 assertions; the retired
  "an unset MISTRAL_API_KEY exits 3" case reappears as K1 with all four of its
  old assertions plus the `chmod 600` remedy, so nothing was weakened; and the
  "ten message-level assertions went red" claim adds up exactly (K1 remedy 1,
  K2 2, K3 2, K4 1, K5 1, K6 1, K7 2).
- Checked the validation order in the code: exists → regular file → mode
  exactly 0600 (before any read) → readable → non-empty after strip → single
  line → not an `(export )?MISTRAL_API_KEY=` assignment, all through
  `die(3, …)`, called after the image check and before the run-directory
  checks. K2 (directory) and K3 (mode 644) together pin the file-type and
  mode-before-content ordering, so the tests fail if that order or a check is
  dropped.
- Confirmed the step's deliberate incomplete state: `--env-file` and the
  `env.txt` existence check are untouched, and the live e2e suite still checks
  the exported variable (its key-file prerequisite is Step 2's job), so the
  hermetic suite stays green as the working agreements require.

## Must fix

1. A key file the launcher cannot decode, or one holding a NUL byte, crashes
   with a Python traceback and exit 1 instead of the clean exit 3.
   (`skills/autonomous-pdd/scripts/launch_container.py:184` and `:206`)
   - What is wrong: `path.read_text(encoding="utf-8")` raises
     `UnicodeDecodeError`, and `os.environ["MISTRAL_API_KEY"] = key` raises
     `ValueError` for an embedded NUL. Neither is an `OSError`, so the
     `except OSError` guard at :185 does not catch them.
   - Reproduced against the real launcher: a mode-600 `~/.mistral_key` filled
     from `/bin/true` gives `UnicodeDecodeError … line 184` and rc 1; a
     mode-600 file containing `fixture-key\0x` gives
     `ValueError: embedded null byte … line 206` and rc 1.
   - Why it matters: the module docstring (and R5, and the working agreement
     not to change the exit-code classes) promises only 0/2/3, with every
     key-file failure at 3 and a `launch_container.py:` hint. An operator who
     copies the wrong file into `~/.mistral_key` gets a stack trace, and any
     caller that treats 3 as "fix the key and re-run the launcher" misses it.
     The step's whole job is a complete failure matrix; this is the one input
     class that escapes it (the design matrix does not enumerate it, so it is an
     inherited gap, not a deviation).
   - Fix: widen the read guard to
     `except (OSError, UnicodeDecodeError) as exc: die(3, f"cannot read {path}: {exc}; {KEY_READ_HINT}")`,
     and reject a NUL before exporting (`if "\x00" in key: die(3, …)`), then add
     one case beside K4: a mode-600 file with non-UTF-8 bytes → exit 3,
     `cannot read`, and no `docker run` line. Two lines of code, one test case.

## Should fix

2. R1's "an ambient `MISTRAL_API_KEY` is neither required nor consulted" has no
   test. (`tests/skills/autonomous-pdd/test-autonomous-pdd.sh:1346`, plus the
   same scrub at :1206, :1524, :1550, :1570, :1631)
   - What is wrong: every launcher run in the suite starts from
     `env -u MISTRAL_API_KEY`, so no run ever has a host key exported when
     `load_mistral_api_key()` runs.
   - Why it matters: a regression that keeps the file loader but adds "use the
     exported key when it is set", or checks the environment first and skips
     validation, passes all 674 tests. The design rejected two key sources
     precisely because rotation then becomes ambiguous and a stale exported key
     can win silently.
   - Fix: one extra case in the K1 block that runs the same keyless home with
     `MISTRAL_API_KEY=stale-ambient-key` set instead of `-u`, asserting exit 3,
     `MISTRAL_API_KEY is not set`, and no `docker run` line. Three assertions,
     no new fixture.

## Nice to have

3. A UTF-8 BOM at the start of the key file is silently kept as part of the key.
   (`skills/autonomous-pdd/scripts/launch_container.py:187`)
   - What is wrong: `text.strip()` does not remove U+FEFF (it is not
     whitespace), so a file saved by an editor as "UTF-8 with BOM" yields
     `"\ufeff<key>"`. Verified: a mode-600 file starting with `EF BB BF` passed
     validation and the run went on to the run-directory check.
   - Why it matters: from Step 2 on that value reaches docker, so the container
     gets a key with a stray leading character and the operator sees an opaque
     401 with nothing pointing at the file.
   - Fix: strip a leading `"\ufeff"` before the other checks (or reject any
     non-printable character in the key), optionally with one assertion.

The key-file validation itself is correct, complete in the design's order, and
well tested; the only blocker above is the two unguarded exception paths, both a
one-line fix.

Verdict: fix
With finding 1 open, a malformed `~/.mistral_key` still escapes the documented exit-3 contract with exit 1 and a stack trace, which the step exists to prevent.
