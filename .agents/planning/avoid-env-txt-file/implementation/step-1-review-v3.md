# Step 1 review — round 3: advanced (late) review of the launcher key loader

Reviewed change: commits 3b0f3d9 ("PDD implementation step 1"), f1268c4
(round-1 fixes) and 4300215 (round-2 review file) — i.e.
`skills/autonomous-pdd/scripts/launch_container.py` (new
`load_mistral_api_key()`, constants, docstring) and the launcher part of
`tests/skills/autonomous-pdd/test-autonomous-pdd.sh` (fixture key files, the
"API key file failures (K1-K7)" group, the ambient/BOM group, the
`DOCKER_STUB_ENV_DUMP` stub hook). The commit file lists match the claims:
no other code file changed, and 4300215 adds only the round-2 review file.

## Summary of what I verified, and how

- Read the plan's Working agreements, the Step 1 section and its
  Implementation notes, the design's R1/R2/R5/R9, the K1-K7 matrix and the
  Testing Strategy, rounds 1-2 and the round-1 rebuttal, then the whole
  launcher and the launcher part of the suite plus `lib.sh` — not only the
  diffs.
- Re-ran the hermetic suite in this container: `test-autonomous-pdd.sh:
  687 tests, 0 failures`. `test-install.sh` still fails 42 assertions, all
  `rc=127` because `make` is not installed (pre-existing, unrelated). Gates
  re-run with the uv cache under the gitignored `.local/uv-cache`:
  `ruff check` clean, `ruff format --check` clean, `mypy --python-version
  3.11` clean over the 10 script files.
- Drove the real launcher under `.local/advanced-review/` with a stub docker
  (no network, no real docker, fixture HOMEs only): 29 hostile-input checks
  covering the whole K matrix plus cases the suite does not have — a FIFO, a
  broken symlink, a self-referential symlink, a symlink to a valid mode-600
  file, modes 644/400/664/2600, a mode-644 *binary* file, CRLF, an embedded
  CR without LF, a trailing blank line, a BOM-only file, NUL at EOF, and an
  ambient key with no file. Every failure exits 3, every failing stderr line
  starts with `launch_container.py: `, every message matches the design's
  matrix (path substituted), and in every failure the stub log contains only
  `image inspect autonomous-pdd:latest` — the design's order (image check,
  then key check, before any run-directory work) holds, and `docker ps` /
  `docker run` are never reached. Verified as design-conformant behaviour:
  a broken symlink reports K1 "is missing" (nothing is readable there), a
  CRLF or trailing-blank-line file passes (the design checks "single line"
  *after* stripping), a symlink whose target qualifies is accepted (the
  design says symlinks are followed), and a lowercase `mistral_api_key=`
  paste is accepted (the design's regex is case-sensitive as written).
- Mutation-checked the new tests with 9 mutated copies of the launcher under
  `.local/advanced-review/mutants/` (the tracked file is untouched; `git
  status` stayed clean): validation-disabled, mode-check-removed,
  ambient-wins, BOM-kept, NUL-check-removed, key-check-moved-after-the-
  run-dir-check, read-guard-narrowed-to-OSError, K1-exit-2 and
  die-prefix-dropped, each driven with the exact fixture input the suite
  uses and scored against the suite's own assertions. 13 of 20 evaluations
  go RED: every real regression above is caught, so the K group and the
  ambient/BOM group are not vacuous. The exceptions: the die-prefix mutant
  passes everything (finding 2), and moving the key check past the run-dir
  check is caught only by the dedicated order case (`k1_order`), not by the
  plain K1 case — as designed.
- Audited hermeticity of the new tests: stub docker first on a fixture PATH,
  every launcher run sets a fixture `HOME` (`$LAUNCH_HOME`, `$LAUNCH_XDG`,
  `$LAUNCH_SPARSE`, `$LAUNCH_KEYLESS`), no launcher run passes
  `MISTRAL_API_KEY` any more (only generator runs still do, which is Step
  3's scope), the git fixtures are local, and the `DOCKER_STUB_ENV_DUMP`
  hook is inert unless set, writes only in the stub's `run` branch, and the
  `diff`-based comparison fails if the launcher never reached `docker run`
  — the observation cannot pass vacuously (also confirmed by the red
  ambient-wins and BOM-kept mutants).
- Checked plan/design compliance: validation order and messages match the
  design verbatim; R1 (ambient not consulted), R2 (order), R5 (exit classes,
  kept substrings) and R9 (fixture homes, keyless failure home) are all
  covered; the deliberate incompleteness (`--env-file`, the `env.txt`
  existence check, the e2e prerequisite) is exactly Step 1's scope and the
  suite stays green; the two documented deviations (ELOOP for K4, keeping
  `env -u`) are sound.

## Must fix

None. I could not construct any key-file input that escapes the exit-3
contract, loses the launcher prefix, or starts the container, and nothing in
the step contradicts the design or the plan. The two should-fixes below are
real but small; neither blocks.

## Should fix

1. A launcher run with `HOME` unset dies with a Python traceback and exit 1
   instead of the documented exit 3.
   (`skills/autonomous-pdd/scripts/launch_container.py:168`, called at
   `:469`)
   - **What this is:** `load_mistral_api_key()` is now the first code in the
     launcher to resolve the home directory, via
     `path = Path.home() / KEY_FILE_NAME`. With `HOME` unset and no usable
     passwd entry, `Path.home()` raises `RuntimeError: Could not determine
     home directory.`
   - **Problem:** reproduced under `.local/advanced-review/`: `env -u HOME
     python3 launch_container.py …` exits 1 with a stack trace pointing at
     line 168, no `launch_container.py:` message. The module docstring (and
     R5, and the working agreement on exit classes) promises only 0/2/3.
     This is not a regression — the pre-step-1 launcher crashed in the same
     environment, later, in `build_mounts` — but the loader's own contract
     ("every failure exits 3 before docker runs") now reads false for the
     one input class left open. Docker is not invoked (the log holds only
     `image inspect`), so nothing unsafe happens; an operator or wrapper
     keying on exit codes just misclassifies the failure.
   - **Fix:** guard the resolution —
     `try: path = Path.home() / KEY_FILE_NAME` /
     `except RuntimeError: die(3, "MISTRAL_API_KEY is not set: HOME is not set; the launcher reads the raw key from $HOME/.mistral_key")` —
     plus one hermetic case in the K group reusing the keyless array with
     `env -u HOME` (asserting exit 3, the message, and no `^run ` line).
   - **If we skip it:** a hardened cron/CI invocation with a cleared
     environment gets a stack trace instead of the launcher's own remedy,
     and the "all key-source failures exit 3" claim stays quietly false.

2. No test pins the `launch_container.py:` stderr prefix the design promises
   for every failure message. (`tests/skills/autonomous-pdd/
   test-autonomous-pdd.sh:1356-1363` and the whole K group, versus
   `design/detailed-design.md:280` "all stderr prefixed `launch_container.py:`
   via `die()`")
   - **What this is:** every K-case assertion greps a message substring;
     none asserts the prefix `die()` prints (`launch_container.py:71-73`).
   - **Problem:** proven by mutation: a copy of the launcher whose `die()`
     prints the message without `PROG` passes all 687 tests (all six
     K-case assertion sets stayed green on the mutant, while the current
     tree passes them only with the prefix). The gen and launch scripts
     share one SOP, so the prefix is the only thing telling an operator
     which script complained.
   - **Fix:** one extra assertion on the existing K1 case:
     `assert_err_grep '^launch_container\.py: '` (or pin the full first
     stderr line once per group). One line, no new fixture.
   - **If we skip it:** a future refactor of `die()`/`PROG` ships silently
     with a documented output contract broken.

## Nice to have

3. The design still does not describe the BOM and NUL rules the loader
   implements (round 2, finding 1 — still open).
   (`design/detailed-design.md:49-56` (R2), `:251-254` (Data Model rows),
   `:280-296` (K1-K7 table) versus `launch_container.py:190` and `:203-208`)
   - **What this is:** the loader strips one leading UTF-8 BOM and rejects
     NUL bytes; neither rule appears in R2's validation order, the Data
     Model content row, or the error matrix.
   - **Problem:** the design is the contract the final review checks the
     code against; a loader both more lenient (BOM) and stricter (NUL) than
     the written rule is exactly the drift a final review flags.
   - **Fix:** add "a leading UTF-8 BOM is ignored; NUL bytes are rejected"
     to R2 and the content row, and one extra row to the matrix with the
     exact message the code emits.
   - **If we skip it:** Step 4/5 or the final review rediscovers the gap.

4. The docker stub's hook comment names a docker flag form that does not
   exist (round 2, finding 2 — still open).
   (`tests/skills/autonomous-pdd/test-autonomous-pdd.sh:1167`)
   - **What this is:** the comment reads "(docker run --env FILE would
     forward it)"; docker's forms are `--env NAME` and `--env-file FILE`,
     and Step 2 passes `--env MISTRAL_API_KEY`.
   - **Problem:** this hook is the only place the key value becomes visible
     before Step 2, so it is the line a Step-2 implementer reads first; a
     wrong flag name invites a wrong assumption.
   - **Fix:** reword to "docker run --env MISTRAL_API_KEY will forward it".
   - **If we skip it:** one misleading comment survives into the step that
     changes the passthrough.

5. "Mode is checked before the contents are read" is not observable in the
   suite. (`launch_container.py:182-188` versus the K3 case at
   `tests/skills/autonomous-pdd/test-autonomous-pdd.sh:1384-1393`)
   - **What this is:** K3's file is valid text with mode 644, so a loader
     that reads first and checks the mode afterwards still passes every K
     assertion — both orders exit 3 with a message for text files. The only
     distinguishing input is a *binary* file with a wrong mode (mode-first
     says "must have mode 600 (got 0644)"; read-first says "cannot read …
     codec"); my probe confirms the shipped code reports the mode. Round
     1's review claimed K2+K3 pin this order — they do not.
   - **Problem:** R2 pins the order, and nothing currently fails if a
     refactor reorders it; the operator-visible effect is only a less
     precise message.
   - **Fix:** one case beside K3: a mode-644 `.mistral_key` with non-UTF-8
     bytes, asserting `must have mode 600` and
     `assert_err_not_grep "codec"`.
   - **If we skip it:** a reordered loader keeps passing the suite with a
     worse message on one input class.

## Verdict

No blocker: every K1-K7 path I could construct — plus the decode, NUL,
FIFO, symlink and mode variants the suite does not have — exits 3 with the
launcher-prefixed design message before any docker run, the new tests
mutate red on every real regression tried, the suite and gates are green
and hermetic, and nothing contradicts the design or the plan; the two
should-fixes are one-line hardening that can ride with Step 2's launcher
work.

Verdict: Ship
