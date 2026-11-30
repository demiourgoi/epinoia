# Step 1 review — round 2: does the round-1 fix stand?

## Summary of what I verified, and how

- Read the round-1 review (`step-1-review-v1.md`), the rebuttal
  (`step-1-review-v1-rebuttal.md`), the fix commit (`git show HEAD`), the
  design's R1, R2, R5, R9, K1–K7 matrix and Testing Strategy, the plan's
  Step 1 Implementation notes (updated in the same commit) and the whole of
  `load_mistral_api_key()` plus the launcher part of the suite, not only the
  diff.
- Checked every rebuttal claim against the code, and all of them hold:
  `except (OSError, UnicodeDecodeError)` at `launch_container.py:187` with the
  unchanged `cannot read …; KEY_READ_HINT` message; the NUL check at :203-208
  between the single-line check (:197) and the assignment check; the BOM strip
  at :190 (`text.removeprefix("\ufeff").strip()`, so a BOM-only file still
  reports "is empty"); the updated docstring; the two new cases at
  `test-autonomous-pdd.sh:1406-1425`; the ambient group at :1461-1492; and the
  stub hook at :1166-1170.
- Ran the hermetic suite: `test-autonomous-pdd.sh: 687 tests, 0 failures`
  (674 before, +13 exactly as claimed: 4+4 for the decode/NUL cases, 3+2 for
  the ambient/BOM group). The only failing suite is `tests/test-install.sh`,
  whose 42 failures all come from the missing `make` (it shells out with
  `run make -C "$REPO_ROOT" install …`; every call returns 127). Nothing else
  regressed.
- Ran the gates: `ruff check` → "All checks passed", `ruff format --check` →
  "10 files already formatted", `mypy --python-version 3.11` → "no issues
  found in 10 source files", all with the uv cache under the gitignored
  `.local/uv-cache`.
- Drove the fixed loader live with a stub `docker` and a throwaway `HOME`
  under the gitignored `.local/review-probe`: a mode-600 binary key file now
  exits 3 with `cannot read … 'utf-8' codec can't decode byte 0xd0 …` (before
  the fix: `UnicodeDecodeError` traceback, rc 1), a NUL-bearing file exits 3
  with the new `must hold the raw key without NUL bytes` message, and the K1,
  K3, K6 and K7 messages are byte-identical to round 1.
- Checked that the new observations are real and not scaffolding: the suite's
  own artefact `.local/autonomous-pdd-tests/launch/key-env.dump` is exactly 11
  bytes, `fixture-key` — no BOM, no trailing newline and not
  `stale-ambient-key` — so the BOM strip and the overwrite of the exported
  variable are genuinely observed. The dump is written only by the stub's
  `run` branch, and `assert_files_eq` uses `diff -q`, so a launcher that never
  reached `docker run` (or exported the ambient value, or kept the BOM) fails
  the comparison; the assertion cannot pass vacuously. The hook is inert
  unless `DOCKER_STUB_ENV_DUMP` is set, it changes neither the argv nor the
  stub log, and only the one new case sets it.
- Looked for damage the fixes could have done: the widened `except` wraps only
  `path.read_text(...)`, so it can add `UnicodeDecodeError` and nothing else
  (no unrelated `ValueError`/`OSError` is swallowed); the NUL check sits after
  "single line" and before the assignment check, so K1–K7 each still produce
  their own design message in the design's order; `str.removeprefix` needs
  Python 3.9+ and this repo targets 3.11 and already uses it
  (`create_project.py:88`); the test diff removes **no** line, so no existing
  assertion was deleted or loosened; and `assert_err_not_grep 'Traceback'`,
  `assert_rc 3` and the dump comparison all fail on the pre-fix loader, so the
  cases are red-then-green tests rather than decoration.
- Re-checked the rest of the step against the design: `--env-file` and the
  `env.txt` existence check are still in place and the e2e prerequisite is
  still Step 2's, so the step stays a green, self-consistent intermediate
  state; the exit-code classes are 0/2/3 only.

## Must fix

None.

## Should fix

None.

## Nice to have

1. The design still describes a narrower content rule than the shipped loader.
   (`design/detailed-design.md:49-56` (R2), `:254` (Data Model "content" row),
   `:295` (K7 row) versus `launch_container.py:190` and `:203-208`)
   - What is wrong: the loader now ignores one leading UTF-8 BOM and rejects
     NUL bytes, but neither rule appears in R2, in the Data Model content row,
     or in the K1–K7 matrix. The plan notes and summary record the additions,
     the design itself does not.
   - Why it matters: the design is the contract later rounds (and Step 4's
     docs, and the final review) check the code against; a loader that is both
     more lenient (BOM) and stricter (NUL) than the written rule is exactly the
     drift a final review flags, and it costs nothing to close now.
   - Fix: add "a leading UTF-8 BOM is ignored; NUL bytes are rejected" to R2
     and to the Data Model content row, and one `K8` row to the Error Handling
     table with the message the code already emits.

2. A comment in the docker stub misnames the flag Step 2 will use.
   (`tests/skills/autonomous-pdd/test-autonomous-pdd.sh:1167`)
   - What is wrong: the hook's comment says "(docker run --env FILE would
     forward it)"; docker's forms are `--env NAME` and `--env-file FILE`, and
     Step 2 passes `--env MISTRAL_API_KEY`, so the comment reads as if a file
     were forwarded.
   - Why it matters: this hook is the only place the key value becomes visible
     in Step 1, so it is the line a future implementer will read when Step 2
     moves the passthrough; a wrong flag name there invites a wrong assumption.
   - Fix: reword to "docker run --env MISTRAL_API_KEY will forward it".

The round-1 must fix (decode/NUL escaping the exit-3 contract) and both lesser
findings are genuinely closed, the new cases test the new behaviour, and
nothing in the step is weakened.

Verdict: Ship
All three round-1 findings are fixed and pinned by tests that fail on the pre-fix loader, the design's matrix and order still hold, and the suite and gates are green.
