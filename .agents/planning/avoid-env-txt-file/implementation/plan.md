# Implementation plan — avoid env.txt in autonomous-pdd

Implements the shipped design (`design/detailed-design.md`, review round 1
fixed and rebutted in `design/detailed-design-review-v1-rebuttal.md`, review
round 2 verdict: Ship) against the real code under `skills/autonomous-pdd/`
and `tests/skills/autonomous-pdd/`.

## Checklist

- [x] Step 1: launcher reads and validates `~/.mistral_key` (K1–K7), hermetic failure-matrix tests
- [x] Step 2: launcher passes `--env MISTRAL_API_KEY`, drops the env.txt requirement, unlinks stale env.txt; happy-path and e2e prerequisite tests
- [x] Step 3: generator stops writing `env.txt` (deletes the write path, the wrapper guard, and `import subprocess`); generator and e2e env.txt test groups rewritten
- [x] Step 4: skill documentation (SKILL.md, README.md, references/references.md) plus the suite's doc-guard assertions
- [x] Step 5: repo truth contracts (AGENTS.md, tests/README.md, `.agents/summary/*.md`) and the full gate run

## Working agreements

```
Proceed step by step:

- After each step, ask me for confirmation before completing it
- When completing a step, add an "Implementation notes" subsection to its section in the plan, summarizing what we did, focusing on deviations from the plan, why we made them, and implications for subsequent steps
```

This is an unattended PDD run: the confirmation in the first bullet is given by
the committed review rounds (design review round 2 shipped the design)
rather than by a human, so the implementer proceeds step by step without
stopping. Additional working agreements for this repository:

- Run `make test` (hermetic suites), `make lint`, `make format`, `make typecheck`, and `uvx reuse lint` after each step; a step is done only when its tests and these gates pass.
- Keep tests hermetic: no network, no model calls, fixtures under the gitignored `.local/` tree; the live e2e suite (`tests/run.sh --e2e`) is updated in step but only run manually with Docker and a real key.
- Never commit; the Manager commits with the PDD commit grammar. Never run git branch/remote/push commands.
- Every step must leave the hermetic suite green: no step may leave a failing suite behind.
- Do not change `params.json` fields, the exit-code classes (2 = caller errors, 3 = runtime prerequisites), or the `MISTRAL_API_KEY is not set` stderr substring.

Step 1: launcher loads and validates `~/.mistral_key` (K1–K7)

**Objective:** `launch_container.py` gains `load_mistral_api_key()`, which
reads the raw key exclusively from `Path.home() / ".mistral_key"` and sets
`os.environ["MISTRAL_API_KEY"]`; all key-file failures exit 3. The docker
invocation still uses `--env-file` in this step (changed in Step 2), so the
suite stays green.

**Guidance — files touched:** `skills/autonomous-pdd/scripts/launch_container.py`
(new `load_mistral_api_key()` called where the old `os.environ.get("MISTRAL_API_KEY")`
check sat, after the image check; docstring exit-code text updated);
`tests/skills/autonomous-pdd/test-autonomous-pdd.sh` (launch fixture: write a
mode-600 `.mistral_key` into `$LAUNCH_HOME`, `$LAUNCH_XDG` (:1468-1481), and
`$LAUNCH_SPARSE` (:1526-1537); drop `MISTRAL_API_KEY` from `LAUNCH_ENV` and the
launch run commands; new fail-fast group cases in a dedicated keyless home).
Covers R1, R2, R5, R9 (launcher failure tests).

**Test requirements (test-first):** write the failure cases before the loader:
each asserts exit 3 and `assert_file_not_grep '^run ' "$LAUNCH_LOG"`, in the
validation order exists → regular file → mode → readable → non-empty → single
line → not a `KEY=VALUE` assignment: K1 missing file → `MISTRAL_API_KEY is not
set`; K2 `.mistral_key` as a directory → `cannot read` + `not a regular file`;
K3 mode 644 → `mode 600`; K4 unreadable → `cannot read`; K5 empty →
`MISTRAL_API_KEY is not set`; K6 two lines → `single line`; K7 a bare
`MISTRAL_API_KEY=fixture-key` line → `raw key only`. The existing happy-path
launch assertions keep passing because every launcher HOME now carries the
fixture key file.

**Integration:** none — this is the first step; it only adds a validated key
source and leaves the existing `--env-file` path working.

**Demo:** with `$LAUNCH_HOME/.mistral_key` mode 600 containing `fixture-key`,
the launcher reaches `docker run` exactly as before; with the file missing,
mode 644, empty, a directory, two lines, or a `KEY=VALUE` paste, it exits 3
with the matching `launch_container.py:` message and never invokes docker.

#### Implementation notes

Implemented test-first: the K1–K7 failure cases and the per-HOME key fixtures
were written and run against the unchanged launcher first. Ten message-level
assertions went red — without a loader every key-file case reported the old
ambient-variable message — while the exit-3 and no-`docker run` assertions
already passed because the fixtures scrub `MISTRAL_API_KEY` from the
environment, so the old check also stopped early. The loader was then added
until the whole group passed.

- `skills/autonomous-pdd/scripts/launch_container.py`: new
  `load_mistral_api_key()` plus the constants `KEY_FILE_NAME`,
  `KEY_FILE_MODE`, `KEY_READ_HINT`, `KEY_ASSIGNMENT_RE`. It validates in the
  design's order — exists → regular file → mode exactly `0600` (before any
  read) → readable as UTF-8 text → non-empty after stripping, with one leading
  BOM dropped → single line → free of NUL bytes → not an
  `(export )?MISTRAL_API_KEY=` assignment — with the design's messages, all
  through `die(3, …)`, and on success sets
  `os.environ["MISTRAL_API_KEY"] = key`. Called in `main()` right after the
  image check, replacing the old `os.environ.get("MISTRAL_API_KEY")` check;
  `import stat` added and the module docstring's exit-code text updated.
- The docker invocation still carries `--env-file <run_dir>/env.txt` and the
  launcher still requires that file; Step 2 replaces both. Until then the key
  reaches the container through `env.txt`, so the happy path is unchanged.
- `tests/skills/autonomous-pdd/test-autonomous-pdd.sh`: every launcher HOME
  now holds `fixture-key` in a mode-600 `.mistral_key` (`$LAUNCH_HOME`,
  `$LAUNCH_XDG`, `$LAUNCH_SPARSE`; the `LAUNCH_NOID`/`LAUNCH_NAMEONLY` env
  arrays reuse `$LAUNCH_HOME`), and no launcher run passes `MISTRAL_API_KEY`
  any more. New group "launch_container.py: API key file failures (K1-K7)" in
  a dedicated keyless home (`$LAUNCH_DIR/keyless-home`) covers K1 (missing
  file, plus a case proving the key check fires before the run-directory
  check), K2 (directory), K3 (mode 644), K4 (unreadable, plus an undecodable
  file and a NUL-bearing file), K5 (empty), K6 (two lines), and K7 (bare
  `MISTRAL_API_KEY=` and `export MISTRAL_API_KEY=` pastes); every case asserts
  exit 3 and `assert_file_not_grep '^run '` on the docker stub log. The old
  "unset MISTRAL_API_KEY exits 3" case became that K1 case: same four
  assertions plus the chmod-remedy one, so nothing was weakened.
- New group "the key file wins over the ambient environment" (R1): the same
  keyless home with `MISTRAL_API_KEY=stale-ambient-key` exported instead of
  scrubbed must still fail on the missing file, and a BOM-prefixed mode-600
  key file must launch with the file's value, not the ambient one. To see that
  value before Step 2 (the argv still uses `--env-file`) the docker stub gained
  an inert hook, `DOCKER_STUB_ENV_DUMP`, which writes the inherited
  `MISTRAL_API_KEY` on `run`.

Deviations from the plan, with reasons:

1. K4 is modelled with a self-referential symlink. A mode-0600 file owned by
   the suite user is always readable by that user (and by root), so `EACCES`
   cannot be arranged hermetically; a symlink loop raises `ELOOP` for every
   user and drives the same `OSError` → `cannot read` → exit 3 branch. For
   that case to report "unreadable" rather than "missing",
   `load_mistral_api_key()` maps `FileNotFoundError` to K1 and any other
   `OSError` from `os.stat` to K4; the design's messages are unchanged. The
   design's test list omitted K4, the plan named it, so it is covered.
2. `env -u MISTRAL_API_KEY` stays in the launcher env arrays (the plan said to
   drop `MISTRAL_API_KEY` from `LAUNCH_ENV`). The per-run
   `MISTRAL_API_KEY="fixture-key"` overrides are gone, so no launcher run
   supplies the key through the environment; keeping the scrub makes the suite
   independent of whatever a developer's shell exports. The ambient case added
   in review round 1 uses its own array with the variable exported instead.
   Generator runs keep their `MISTRAL_API_KEY=…` until Step 3 removes the
   generator's use of it.
3. The plan's gate commands assume `make`; this container has no `make`, and
   the run's approval policy denies `bash <script>`. The equivalent commands
   were run directly (`/workspace/tests/run.sh`, `uvx ruff check`,
   `uvx ruff format --check`, `uvx mypy` with the Makefile's flags, and
   `uvx reuse lint`); results are recorded in summary.md. `reuse lint` already
   fails on unannotated planning artifacts that predate this step.
4. The branch was rebased onto `6a7d38a` (the merged respawn-limits work)
   after this step was committed. The only conflict was
   `tests/skills/autonomous-pdd/test-autonomous-pdd.sh`, in the
   "generated-parameter drift" group: the rebased base adds the two
   respawn-limit drift cases (coding rounds, reviewer rounds) and the
   old-format `params.json` case, and all of their launcher runs still carried
   `MISTRAL_API_KEY="fixture-key"`. Resolution: keep the base's three cases
   verbatim and take this step's side for the key plumbing, so those runs use
   `${LAUNCH_ENV[@]}` with no per-run key override, exactly like every other
   launcher run in the file. The launcher side of the rebase merged without a
   conflict and keeps both the respawn-limit parameters and
   `load_mistral_api_key()`. `$LAUNCH_HOME` already carries the mode-600
   `.mistral_key` fixture, so the added cases launch for the same reason they
   did on the base. Full suite after the resolution: 907 tests, 0 failures.

Review round 1 (`implementation/step-1-review-v1.md`, verdict: fix): all three
findings accepted and fixed, the rebuttal is
`implementation/step-1-review-v1-rebuttal.md`. (a) The read now catches
`UnicodeDecodeError` alongside `OSError` (a binary key file used to escape the
exit-3 contract with a traceback and rc 1), and a NUL byte in the key is
rejected with its own exit-3 message before `os.environ` is touched; two cases
beside K4 cover an undecodable file and a NUL-bearing file, asserting exit 3,
the message, no `Traceback` and no `docker run`. (b) R1's "the ambient
`MISTRAL_API_KEY` is not consulted" is now tested by the ambient group above
(keyless home with the variable exported must still fail on the file;
`DOCKER_STUB_ENV_DUMP` is the test-only stub hook that observes the exported
value). (c) A leading UTF-8 BOM is stripped from the key
(`text.removeprefix("\ufeff")`) and pinned by a case asserting the docker
client's inherited value is byte-identical to `fixture-key`. Behaviour the
design did not spell out (decode failures, NUL, BOM) stays inside the
documented 0/2/3 classes, and the design's seven-step order is unchanged
(the BOM strip happens inside the read step, the NUL check sits between
"single line" and the assignment check). Suite after the fixes:
`test-autonomous-pdd.sh: 687 tests, 0 failures` (674 before; +13 assertions:
8 for the decode/NUL cases, 5 for the ambient/BOM group), ruff check/format
and mypy clean.

Implications for later steps: the launcher already puts the validated key in
its own environment, which is exactly what Step 2's `--env MISTRAL_API_KEY`
passthrough needs; `--env-file` and the `env.txt` existence check are the only
key plumbing left in the launcher. The fixture key value (`fixture-key`)
matches what the generator writes into `env.txt`, so Step 2 can assert
`--env MISTRAL_API_KEY` in the argv and `assert_file_not_grep 'fixture-key'`
against the same fixtures. Step 5 should expect `uvx reuse lint` to need a
`REUSE.toml` decision for `.agents/planning/avoid-env-txt-file/**` and the
tracked `avoid_env.txt_file.md` (see summary.md).

Step 2: launcher passes `--env MISTRAL_API_KEY` and forgets env.txt

**Objective:** the `docker run` argv carries `--env MISTRAL_API_KEY` (name
only) instead of `--env-file <run_dir>/env.txt`; the launcher no longer
requires `run_dir/env.txt` and unlinks a stale one with a stderr note.

**Guidance — files touched:** `skills/autonomous-pdd/scripts/launch_container.py`
(replace the `--env-file` pair in `docker_args` with `"--env", "MISTRAL_API_KEY"`;
remove the `env_file` existence check; add the stale-`env.txt` unlink during
run-directory validation, warn-and-continue on `OSError`);
`tests/skills/autonomous-pdd/test-autonomous-pdd.sh` (line ~1242: assert
`--env MISTRAL_API_KEY` in the docker stub log, `assert_file_not_grep -- '--env-file'`,
and `assert_file_not_grep 'fixture-key'` proving the value never enters the
argv; new stale-env.txt case: plant `run/env.txt`, launch, assert removed +
stderr note + exit 0);
`tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh` (prerequisite at
:42-44 becomes a real-`~/.mistral_key` exists/regular/mode-600/non-empty check,
then the verified key is made visible to the launcher, which runs under
`HOME="$E2E_HOME"` (:95) — `ln -s "$HOME/.mistral_key" "$E2E_HOME/.mistral_key"`
rather than a copy, because a copy would leave the live key inside this
checkout, which R7 forbids; see the review-round notes; the `docker inspect
.Config.Env` dump additionally asserts `^MISTRAL_API_KEY=`). Covers R4, R5, R6
(launcher side), R7 (behaviour), R9 (launcher happy-path/e2e tests).

**Test requirements (test-first):** update the docker-stub log assertions
before changing `docker_args`: the happy-path launch must log `--env
MISTRAL_API_KEY`, must not log `--env-file`, and must not log the string
`fixture-key`; all `-e PDD_*`, `-e GIT_*`, mount, name, and report assertions
stay unchanged. The stale-env.txt case asserts removal plus a stderr note.

**Integration:** builds on Step 1's validated key in `os.environ`, which the
docker client inherits and resolves for `--env MISTRAL_API_KEY`. The
generator still writes `env.txt` in this step, so all generator test groups
keep passing unchanged.

**Demo:** the stubbed launch logs `run … --env MISTRAL_API_KEY …` with no key
value and no `--env-file`; a run directory containing a stale `env.txt` from
an older version launches fine and the file is gone afterwards with a stderr
note; in the e2e flow the real container's `Config.Env` shows
`MISTRAL_API_KEY=…`.

#### Implementation notes

Implemented test-first: the docker-argv assertions and the stale-`env.txt`
cases were written and run against the Step 1 launcher first. Two happy-path
assertions went red (`--env MISTRAL_API_KEY` absent, `--env-file` present; the
third, "keeps the key value out of the argv", was already green because the
value travelled in the env file, not in the argv) plus four stale-case
assertions (no removal, no stderr note, no `~/.mistral_key` hint, and the
leftover still blocking the launch). `docker_args` and the run-directory
validation were then changed until the group passed; the note patterns were
also checked against the launcher's real stderr with `grep -E` so no assertion
can pass by never matching.

- `skills/autonomous-pdd/scripts/launch_container.py`: `docker_args` carries
  `"--env", "MISTRAL_API_KEY"` (name only) in place of
  `"--env-file", <run_dir>/env.txt`; every other `-e KEY=VALUE` pair, mount,
  name, user and image argument is untouched, so the key value never enters
  the argv (the docker client resolves it from the launcher's inherited
  environment that Step 1 populated). The `env.txt` existence check (exit 2) is
  gone: run-directory validation now unlinks a leftover `run_dir/env.txt` with
  a stderr note (`removed stale …; the API key now comes from ~/.mistral_key
  only`) and only warns when the unlink raises `OSError` (`warning: cannot
  remove the stale …`), so a leftover never blocks a resume (R6). The module
  docstring states the new transport.
- `tests/skills/autonomous-pdd/test-autonomous-pdd.sh`: the happy path now
  asserts `--env MISTRAL_API_KEY`, no `--env-file`, and no `fixture-key` in the
  docker stub log; the new group "stale env.txt from an older version" covers
  removal plus the stderr note, a run directory without `env.txt`, and an
  unremovable leftover (exit 0, `docker run` still logged).
- `tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh`: the prerequisite is
  the operator's real `~/.mistral_key` (exists, regular, non-empty, mode 600,
  read with `stat -Lc` so a symlinked key is accepted) instead of an exported
  variable; the key is linked into the fixture home with
  `ln -s "$HOME/.mistral_key" "$E2E_HOME/.mistral_key"` because the launcher
  runs under `HOME="$E2E_HOME"` (a copy would leave the live key inside this
  checkout; see the review round below); the `docker inspect .Config.Env` dump
  keeps the `MISTRAL_API_KEY` line and asserts it is non-empty.

Deviations and judgement calls:

1. The e2e `Config.Env` dump redacts the value (`MISTRAL_API_KEY=<set>`)
   instead of writing the real key into `.local/…/container-env.txt`. The
   assertion is the design's `^MISTRAL_API_KEY=` in a stronger form
   (`^MISTRAL_API_KEY=<set>`: an empty value stays `MISTRAL_API_KEY=` and
   fails), and the suite no longer leaves a second plaintext copy of the key on
   disk, which is what R7 requires.
2. The warn-and-continue path is modelled with a *directory* in place of the
   file: a read-only run directory cannot model `EACCES` when the suite runs as
   root, while `unlink()` fails for every user on a directory.
3. The plan assigns the e2e header comment (:7) and the step-3a `env.txt`
   assertions (:141-142) to Step 3. Round 1 of the code review overruled that
   deferral (design R9 already requires the e2e suite to assert that the run
   directory has no `env.txt`, and the two `assert_exists`/`assert_mode` lines
   fail for the documented workflow now that no `MISTRAL_API_KEY` is
   exported), so those lines moved into this step; see the review-round
   paragraph below. Only the cleanup `rm -f "$E2E_RUN/env.txt"` (:27) is still
   Step 3's.
4. Environment limits: `make` is not installed, so the gates ran through `uvx`
   (see Step 1's notes). The e2e suite was **not** run — it needs Docker, a real
   key and model tokens — and this container's approval policy denies
   `bash -n`/`bash <script>`, so the e2e edits were verified by reading only;
   the first real execution happens when an operator runs
   `tests/run.sh --e2e`.
5. The branch was rebased onto `6a7d38a` (the merged respawn-limits work)
   after this step was committed. The only conflict was
   `tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh`, in the
   `Config.Env` assertions after the read-only-path check: the base adds the
   two respawn-limit assertions and this step adds the redacted
   `MISTRAL_API_KEY=<set>` one at the same spot. Both are kept, in the
   base-then-step order: the dump's `grep -E '^(PDD_|MISTRAL_API_KEY=)'` keeps
   the `PDD_MAX_*` lines intact and the `sed` redaction rewrites only the
   `MISTRAL_API_KEY=` line, so the three assertions read the same dump
   independently. The launcher auto-merged cleanly and still spreads both
   respawn limits through `run_env()`, so the added assertions hold.

Results: `/workspace/tests/run.sh` → `test-autonomous-pdd.sh: 701 tests, 0
failures` (687 before; +14 assertions), other hermetic suites green,
`tests/test-install.sh` still failing only for the missing `make`; `uvx ruff
check` / `ruff format --check` / `uvx mypy --python-version 3.11` clean. After
the review round below: `708 tests, 0 failures` and the same gate output.

Review round 1 (fix round) — all four findings accepted, none rejected:

1. Must fix: the suite wrote a copy of the operator's live key into
   `$REPO_ROOT/.local/autonomous-pdd-e2e/…/home/.mistral_key`, and the
   workspace is kept "for inspection", so every run left the key inside this
   checkout — exactly what R7 forbids. Fixed by linking instead of copying:
   `ln -s "$HOME/.mistral_key" "$E2E_HOME/.mistral_key"`, with `install`
   leaving the required-tool list and `ln` joining it. The launcher's
   `os.stat()` follows the link, so mode 600 is still enforced on the target
   (design Data Model :252) and no key bytes are ever written. The property the
   live suite now relies on is pinned hermetically so a future
   "refuse symlinks" hardening fails the hermetic suite instead of silently
   breaking the live one: a new case in "the key file wins over the ambient
   environment" links the fixture key file to a mode-600 file in a "secret
   store" and asserts exit 0, `--env MISTRAL_API_KEY` in the argv and the value
   absent from it.
2. Should fix: the step-3a `env.txt` assertions now assert absence (before and
   after the launch), which is R9's own wording ("asserts the run directory has
   no `env.txt`"), so the plan's deferral to Step 3 is overruled; the header
   comment no longer claims the suite needs `MISTRAL_API_KEY`, and `E2E_ENV`
   gained `-u MISTRAL_API_KEY` so a leftover exported variable can neither
   satisfy the launch nor make the generator write the file — the live suite
   now tests the documented path only.
3. Nice to have: the prerequisite reads the mode with `stat -Lc '%a'` into
   `MISTRAL_KEY_MODE`, so a symlinked `~/.mistral_key` (which the launcher
   accepts) passes, and the remedy message prints the mode it compared.
4. Nice to have: a new stale-`env.txt` case launches with
   `DOCKER_STUB_RUN_FAIL=1` and asserts exit 3, `docker run failed` on stderr
   and `assert_missing "$LAUNCH_RUN/env.txt"`, pinning R6's "removal during
   run-directory validation" against a regression that unlinks after
   `docker run`.

Deviation carried by finding 1: the design still prescribes the copy — R9
("copies it in with `install -m 600`") and the Testing Strategy ("the suite
then copies the verified key in"). Both contradict R7 and now describe no code;
the design is the Manager's to edit, so the stale lines are recorded in
summary.md as an open item rather than changed here. The Testing Strategy's
"After step 3a: `assert_missing \"$E2E_RUN/env.txt\"`" is what this round
implements.

Suite after the round: `test-autonomous-pdd.sh: 708 tests, 0 failures` (701
before; +7 for the two new cases), other hermetic suites unchanged
(`test-install.sh` still fails only for the missing `make`), ruff check/format
and mypy clean. The e2e suite was again **not** run (Docker, a real key, model
tokens, and `bash -n` is denied here).

Implications for later steps: the launcher no longer reads `env.txt` at all,
so Step 3 can delete the generator's write path without breaking any launch
(a regenerated run directory simply never contains the file, and an old one
loses it on the next launch). Step 3 inherits only the e2e cleanup
`rm -f "$E2E_RUN/env.txt"` from the e2e file plus its own generator groups.
Step 4's doc guards must describe `--env MISTRAL_API_KEY`; the launcher
docstring already does.

Step 3: generator stops writing env.txt

**Objective:** `gen_container_config.py` never reads `MISTRAL_API_KEY` and never
writes `env.txt`; the wrapper-work-tree guard is gone; regeneration unlinks a
stale `env.txt`.

**Guidance — files touched:** `skills/autonomous-pdd/scripts/gen_container_config.py`
(delete `write_env_file`, `write_private_file`, `check_env_placement`,
`run_git`, and the now-unused `import subprocess` (:32, only used by `run_git`
at :202-204 — otherwise ruff F401 fails `make lint`); unlink a stale
`run_dir/env.txt` on regen with warn-and-continue; module docstring no longer
mentions `env.txt`);
`tests/skills/autonomous-pdd/test-autonomous-pdd.sh` (run-directory-layout
group ~753-786: assert no `env.txt` even with `MISTRAL_API_KEY` set, key value
nowhere under the run dir; "env.txt only with MISTRAL_API_KEY" group
~1029-1049 becomes "generator never touches the key": no file, no warning,
stale file removed on regen; wrapper group ~1051-1086 rewritten: exit 0,
`params.json` written, no key file, with and without `*.run/` ignored; drop the
now-meaningless `env MISTRAL_API_KEY=…` wrappers at ~1102/1109/1116/1192/etc.);
`tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh` (only the cleanup
`rm -f "$E2E_RUN/env.txt"` :27 is left to delete here; the header comment, the
`install`→`ln` switch and the step-3a `assert_missing` moved into Step 2 during
its review round 1). Covers R3, R6 (generator side),
R9 (generator tests).

**Test requirements (test-first):** rewrite the generator groups before
deleting the functions: with `MISTRAL_API_KEY=fixture-key-123` in the
environment the run directory must contain no `env.txt` (and none under
`vibe/`) and the string `fixture-key-123` must appear nowhere under the run
directory; regenerating over a planted stale `env.txt` removes it; the wrapper
repo exits 0 and writes no key file. `params.json` assertions stay unchanged.

**Integration:** Step 2 already made the launcher ignore `env.txt`, so
removing the writer breaks nothing downstream; `params.json` stays
byte-compatible, so old run directories still pass the launcher's drift guard.

**Demo:** `gen_container_config.py` exits 0 with `MISTRAL_API_KEY` set and the
run directory contains only `vibe/` and `params.json`; inside a wrapper git
work tree it exits 0 (no more "not ignored there" exit 2) and stages nothing
secret; a pre-existing `env.txt` is removed on regeneration.

#### Implementation notes

Implemented test-first: the three generator groups were rewritten and run
against the unchanged generator first. Sixteen assertions went red — a written
`env.txt` beside the run, the key value inside the run directory, the run
directory holding a third entry, no removal or stderr note on regeneration, no
warning for an unremovable leftover, and the wrapper work tree still exiting 2
— and the writer, the placement guard and its git helper were then deleted
until every group passed.

- `skills/autonomous-pdd/scripts/gen_container_config.py`:
  `write_env_file`, `write_private_file`, `check_env_placement` and `run_git`
  are deleted together with `import subprocess` (no other user in the module;
  the other scripts keep their own `run_git`). The new
  `remove_stale_env_file(run_dir)` unlinks a leftover `run_dir/env.txt` right
  after the run directory exists and before any file is written, so a
  regeneration that fails later still leaves no key copy behind. It is silent
  when the file is absent (`FileNotFoundError`), prints `removed stale …; the
  API key now comes from ~/.mistral_key only` on success (the launcher's
  wording) and only warns (`warning: cannot remove the stale …`) on `OSError`,
  so a leftover never blocks a regeneration (R3, R6). The module docstring now
  states that the generator never reads `MISTRAL_API_KEY` and writes no key
  file. `params.json`, the env-var table and the exit-code classes 0/2/3 are
  untouched; the generator no longer has a wrapper-work-tree exit 2 at all.
- `tests/skills/autonomous-pdd/test-autonomous-pdd.sh`: a test-local helper
  `assert_no_key_under <dir> <value>` (recursive `grep -rlF`, no new
  dependency). The layout group asserts no `env.txt` beside the run and none
  under `vibe/`, the key value nowhere under the run directory, no
  `env.txt`/`MISTRAL_API_KEY` on stderr, and — a stronger form of "the run
  directory contains only `vibe/` and `params.json`" — that `ls -A` lists
  exactly those two entries. "env.txt only with MISTRAL_API_KEY" became "the
  generator never touches the key": with `MISTRAL_API_KEY=secret-value` there
  is no key file and the value appears nowhere under the run directory; a
  planted `env.txt` is removed on regeneration with the stderr note; a
  *directory* in place of the file is the `OSError` model (warn, exit 0,
  leftover kept), the same trick as Step 2's launcher case. "env.txt placement
  in a wrapper work tree" became "a wrapper git work tree is not special":
  exit 0, `params.json` written, no key file, the key value nowhere under the
  wrapper tree, and neither "is not ignored there" nor a `.gitignore` remedy; a
  planted `env.txt` is removed on the next run; with `*.run/` ignored the
  result is identical.
- `tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh`: the cleanup
  `rm -f "$E2E_RUN/env.txt"` and the then-unused `E2E_RUN=""` initialisation
  are gone, and the `-u MISTRAL_API_KEY` comment no longer mentions a
  generator-written `env.txt`. The two `assert_missing "$E2E_RUN/env.txt"`
  assertions (step 3a and after the launch) stay: with the writer deleted they
  are the plain contract, not a race with the generator.

Deviations and judgement calls:

1. The removal is a named function (`remove_stale_env_file`) rather than
   inline `main()` code: it keeps the `FileNotFoundError`/`OSError` split
   readable and reuses the launcher's two messages verbatim; the plan fixed
   only the behaviour.
2. The plan asked to drop the "now-meaningless `env MISTRAL_API_KEY=…`"
   wrappers. They are gone from the guards group (3) and from all six
   launch-fixture generator calls, but kept on the two generator runs whose
   *point* is that an exported key changes nothing (the layout group and the
   new "never touches the key" group) — dropping those would delete the
   evidence for R3.
3. The `ls -A` entry-list assertion is added on top of the per-file checks
   because `assert_missing` can only catch the paths someone thought of.
4. Environment limits: `make` is not installed, so the gates ran through
   `uvx` (see Step 1's notes); `uvx reuse lint` still fails on the unannotated
   planning artifacts (pre-existing, Step 5 open item). The e2e suite was
   **not** run — Docker, a real key and model tokens — and `bash -n` is denied
   here, so its edits were verified by reading: an operator sees a `cleanup()`
   that only removes the container and two absence checks on
   `$E2E_RUN/env.txt`.

Results: `/workspace/tests/run.sh` → `test-autonomous-pdd.sh: 723 tests, 0
failures` (708 before; +15 assertions across the three generator groups),
`test-validate-skill.sh` 31/0, `test-compute-diff.sh` 33/0,
`test-run-review.sh` 87/0, `tests/test-install.sh` still failing only for the
missing `make` (42 × rc=127); `uvx ruff check` "All checks passed!", `uvx ruff
format --check` "10 files already formatted", `uvx mypy --python-version 3.11`
"Success: no issues found in 10 source files". Golden fixtures and
`params.json` are byte-identical, as designed.

Implications for later steps: no code path in this repository writes the key
to disk any more, so Step 4 must delete every `env.txt`, `~/.mistral.env` and
wrapper-repository statement from `SKILL.md`, `README.md` and
`references/references.md` and can then assert
`assert_file_not_grep 'env\.txt'` on all three, as the design's Testing
Strategy requires. Step 5's repo-truth files still describe `env.txt` today
(`AGENTS.md` point 15 describes the mode-600 file and the generator's wrapper
guard) and must be rewritten there; the launcher's own stale-file removal
(Step 2) remains the only `env.txt` code in the repository.

Step 4: skill documentation and the suite's doc guards

**Objective:** the skill's own documents describe the new key flow truthfully:
`~/.mistral_key` (raw key, one line, `chmod 600`), `--env MISTRAL_API_KEY`
passthrough, no `env.txt` anywhere, residual exposure (docker inspect, /proc,
Vibe DEBUG logs) stated honestly.

**Guidance — files touched:** `skills/autonomous-pdd/SKILL.md` (frontmatter
`compatibility` :5; step 1 prerequisites :58-61; step 3 prose/constraints
:132,168,171; resume pitfall :220; "The API key boundary" pitfall :225-233 —
keep the docker-inspect/`/proc` honesty, change the mechanism; troubleshooting
`MISTRAL_API_KEY is not set` :325-329 now names `~/.mistral_key` + launcher-only
re-run; delete the wrapper-repo section :355-360; example :259);
`skills/autonomous-pdd/README.md` (Requirements :20-36 replace `~/.mistral.env`+
`source` with raw-key `~/.mistral_key`; Running :117; "API key boundary"
:211-224; "Run directory" :228-236; How-to :243-250; Troubleshooting :304);
`skills/autonomous-pdd/references/references.md` ("Mistral API key" :20-22);
`tests/skills/autonomous-pdd/test-autonomous-pdd.sh` (doc-guard group
~1797-1814: keep the `chat.mistral.ai/code/extensions` assertions; assert
`~/.mistral_key` + `chmod 600` in all three documents; add
`assert_file_not_grep 'env\.txt'` on SKILL.md, README.md, **and**
references/references.md; replace the `git work tree`/`off disk` assertions;
keep the `never exists inside the container` / `stays out of docker inspect`
not-grep honesty guards). Covers R7/R8 (doc wording), R10 (skill documents),
R9 (doc guards).

**Test requirements (test-first):** write the doc-guard assertions first; they
must pass together with `validate-skill.py` (run by the suite at ~1790) and
the SKILL.md < 500 lines check.

**Integration:** documents exactly the behaviour delivered by Steps 1-3; no
code changes, so the hermetic suite stays green as long as the guards match
the new text.

**Demo:** `make test` passes with the new doc guards; reading SKILL.md/README.md
an operator learns to create `~/.mistral_key` with an editor and `chmod 600`,
and no skill document mentions `env.txt` or `~/.mistral.env`.

#### Implementation notes

Implemented test-first: the doc-guard group was rewritten and run against the
unchanged documents first. Seventeen assertions went red — `~/.mistral_key` in
all three documents, `chmod 600` in SKILL.md and references.md, `env.txt` in
SKILL.md and README.md, `~/.mistral.env`/`source ~/.mistral`/`--env-file`/
`git work tree` in README.md (and `--env-file`/`git work tree` in SKILL.md),
plus the name-only `--env MISTRAL_API_KEY` sentence and the DEBUG-log residual —
and the documents were then rewritten until the group passed.

- `tests/skills/autonomous-pdd/test-autonomous-pdd.sh`: the three per-document
  `chat.mistral.ai/code/extensions` assertions became a loop over `SKILL.md`,
  `README.md` and `references/references.md` that asserts `~/.mistral_key`,
  `chmod 600`, the key page and **Advanced** in each, and that none of them
  mentions `env.txt`, `mistral.env`, `--env-file`, `source ~/.mistral*` or the
  wrapper-work-tree refusal (narrowed in review round 1, see below). Two
  further loops assert the name-only
  `--env MISTRAL_API_KEY` sentence in the SOP and the manual and the honest
  residuals (`docker inspect`, `/proc/self/environ`, Vibe's `DEBUG logs`) in
  both. The old `git work tree` and `off disk` assertions are gone; the two
  "does not overstate" not-grep guards stayed.
- `skills/autonomous-pdd/SKILL.md`: frontmatter `compatibility` now names
  `~/.mistral_key` (mode 600); step 1 tells the operator to paste the raw key
  into `~/.mistral_key` with an editor and `chmod 600` it (nothing sourced or
  exported), and its constraint checks "the `~/.mistral_key` file"; step 3
  describes the run directory as `vibe/` plus host-only `params.json`, states
  the name-only `--env MISTRAL_API_KEY` passthrough, and drops `env.txt` from
  both constraint bullets; the resume pitfall lists `params.json`/`vibe/`; the
  API-key-boundary pitfall keeps the `docker inspect`, `/proc/self/environ` and
  "not unreadable inside the container" honesty, adds the DEBUG-log residual,
  and says rotation is an edit of the file; the example opens with the
  `~/.mistral_key` + `chmod 600` step instead of `export MISTRAL_API_KEY`; the
  `MISTRAL_API_KEY is not set` entry names the file and says to re-run only the
  launcher; the wrapper-repository `env.txt` section is deleted. 370 lines, so
  the < 500 rule holds.
- `skills/autonomous-pdd/README.md`: Requirements describe the raw-key file
  with the `chmod 600` step and no `source`; the manual-run script block no
  longer sources anything; "API key boundary" documents the file read, the
  name-only passthrough, the same dishonest-claim guard rails plus the DEBUG
  logs, and that nothing needs cleaning up after a run; "Run directory" holds
  no secret; "Get a Mistral API key" is the four-step editor + `chmod` recipe
  with the exit-3 failure list; the troubleshooting row names `~/.mistral_key`
  and a launcher-only re-run.
- `skills/autonomous-pdd/references/references.md`: the key entry points at the
  extensions page, `~/.mistral_key` as one raw line, `chmod 600`, and the
  name-only passthrough.

Deviations and judgement calls:

1. The design asks for `assert_file_not_grep 'env\.txt'` on the three
   documents; the guard loop also forbids `~/.mistral.env`, `--env-file`,
   `source ~/.mistral*` and `git work tree`, because those are the same old
   flow and a partial revert would otherwise pass.
2. Two new positive honesty guards (`docker inspect`,
   `/proc/self/environ`, `DEBUG logs`) sit next to the two existing
   "does not overstate" not-greps: the design forbids both understating and
   overstating the residual, and only the pair pins both directions.
3. Grep guards are line-oriented, so one README sentence was re-wrapped to keep
   `DEBUG logs` on a single line rather than loosening the pattern.
4. Environment limits: `make` is not installed, so the gates ran through `uvx`
   (see Step 1's notes); `uvx reuse lint` still fails on the unannotated
   planning artifacts (Step 5 open item). `validate-skill.py` (which the suite
   runs, including its Agents Skills spec check via `uvx`) still reports 0
   errors and 0 warnings after the rewrite.
5. The branch was rebased onto `6a7d38a` (the merged respawn-limits work)
   after this step was committed. The only conflict was `SKILL.md`, in two
   places: the "same parameters" constraint and the drift-guard
   troubleshooting entry. The base adds the two respawn limits to both
   sentences; this step removes `env.txt` and the wrapper-work-tree refusal.
   Resolution keeps both changes ("same branch, budgets, respawn limits, and
   read-only mount paths", and a generator read list of `params.json` and
   `vibe/`), and deletes the base's
   "`env.txt` is not ignored in a wrapping repository" section outright: Step 3
   removed the generator's write path and its `git work tree`/
   `.gitignore` guard, so the entry described no code and the step's own doc
   guards forbid `env.txt`, `git work tree` and `.gitignore` in `SKILL.md`.
   Suite after the resolution: 986 tests, 0 failures; `validate-skill.py` 0
   errors, 0 warnings.

Results: `/workspace/tests/run.sh` → `test-autonomous-pdd.sh: 753 tests, 0
failures` (723 before; +30 doc-guard assertions), `test-validate-skill.sh`
31/0, `test-compute-diff.sh` 33/0, `test-run-review.sh` 87/0,
`tests/test-install.sh` still failing only for the missing `make` (42 ×
rc=127); `uvx ruff check` / `ruff format --check` / `uvx mypy --python-version
3.11` clean (no Python changed in this step).

Implications for later steps: no skill document mentions `env.txt`,
`~/.mistral.env`, `--env-file` or the wrapper work tree any more, so Step 5's
repo-truth edits (`AGENTS.md` point 15, `tests/README.md`, `.agents/summary/*`)
are the only remaining stale statements; nothing in Step 4 constrains them
beyond the same facts.

Review round 1 (fix round) — all four findings accepted, none rejected:

1. Must fix: the documents extended R7's "never contains the key" to the whole
   run directory ("`~/.mistral_key` is its only home, so there is nothing to
   clean up", "the directory holds no secret at all", "no cleanup is needed"),
   while the paragraph above them said Vibe's DEBUG logs in the mounted
   `{checkout_root}.run/vibe/` home may capture the request headers — and R7
   explicitly excludes that home from the absolute claim. The claim is now
   scoped to the code ("no script in this skill writes the key into the docker
   argv or into a file in the run directory"; "the layout holds no key file"),
   R7's own wording is used for the on-disk statement ("`~/.mistral_key` is the
   only intentional on-disk copy"), and both documents now say to delete
   `{checkout_root}.run/` (or at least its `vibe/` session logs) "before you
   share or archive a run". The `docker inspect` / `/proc/self/environ` /
   "not unreadable inside the container" sentences are untouched, as R8 needs.
   The honest wording is pinned so it cannot silently re-inflate:
   `only intentional on-disk copy` and `before you share or archive` are
   asserted, and `holds no secret`, `nothing to clean up`, `no cleanup is
   needed` are forbidden, in SKILL.md and README.md.
2. Should fix: `assert_file_not_grep 'export MISTRAL_API_KEY'` joined the
   per-document loop, because the old SKILL.md example opened with exactly that
   line and only `source ~/.mistral` was guarded before.
3. Nice to have: the over-broad `git work tree` ban became `is not ignored
   there|does not ignore it` plus `move the checkout outside any`, so a future
   sentence about a checkout inside another work tree (now supported) is
   allowed while the deleted refusal text still cannot come back. `.gitignore`
   alone could not be used: SKILL.md step 2 legitimately mentions it.
4. Nice to have: the two per-README `chat.mistral.ai/code/extensions` and
   `Advanced` assertions were dropped; the loop covers all three documents and
   is stricter (literal `**Advanced**`).

Suite after the round: `test-autonomous-pdd.sh: 767 tests, 0 failures` (753
before; net +14 = +3 export guards, +3 from splitting the work-tree guard, +10
honesty guards, −2 duplicates), other suites unchanged, `validate-skill.py`
0 errors / 0 warnings, SKILL.md 374 lines, ruff check/format and mypy clean.

Step 5: repo truth contracts and the full gate run

**Objective:** every repo-level document that states the e2e prerequisite or
the run-directory layout is truthful, and the whole touched tree passes all
gates.

**Guidance — files touched:** `AGENTS.md` (convention 15 :109 rewritten: run dir
= `vibe/` mounted + `params.json` host-only, key read from `~/.mistral_key`
(mode 600) and passed as `--env MISTRAL_API_KEY`, no generator work-tree
refusal; convention 7 :101 reworded to "Docker and a mode-600
`~/.mistral_key`"); `tests/README.md` (:49-51 same rewording);
`.agents/summary/interfaces.md` (:42-43, 217, 252, 264),
`.agents/summary/data_models.md` (:122-138),
`.agents/summary/architecture.md` (:88, 109, 121),
`.agents/summary/components.md` (:40), `.agents/summary/review_notes.md`
(:36 — trust domain becomes `~/.mistral_key`),
`.agents/summary/workflows.md` (:117) and `.agents/summary/dependencies.md`
(:78 — prerequisite reworded). Then run the full gates over the touched tree:
`make lint`, `make format --check` (via `make lint`), `make typecheck`,
`make test`, and `uvx reuse lint` (no `REUSE.toml` change is expected: no new
top-level files, every edited file already annotated). Covers R8, R10 (repo
contracts), and closes R9.

**Test requirements (test-first):** after the doc edits, re-run
`tests/skills/autonomous-pdd/test-autonomous-pdd.sh` via `make test`; add no
new assertions — this step's tests are the existing suite plus the Step 4
doc guards, which must all pass. The e2e suite is updated but only run
manually (`tests/run.sh --e2e-only`) with Docker and a real key.

**Integration:** wires the documentation to the shipped code; it changes no
behaviour, so it must end with the whole hermetic suite and all quality gates
green.

**Demo:** `make test`, `make lint`, `make typecheck`, and `uvx reuse lint` all
exit 0; `git status` shows exactly the design's impact list modified and
nothing else; no `env.txt` reference remains anywhere under `skills/` or the
knowledge base.

#### Implementation notes

Done file by file against a `rg` sweep for `env.txt`, `~/.mistral.env`,
`--env-file` and `MISTRAL_API_KEY` over the tracked tree. Every hit was
classified: statements about the *current* key flow were false and rewritten;
hits that describe the reviewed stale-file cleanup stayed and were reworded to
the new truth; the one `MISTRAL_API_KEY` hit in
`skills/mistral-vibe-cli/SKILL.md` is Vibe's own key lookup and was left alone,
as were `avoid_env.txt_file.md` (the run's rough idea) and the design's R9
(Manager-owned).

- `AGENTS.md` 7: the autonomous-pdd e2e prerequisite is now "Docker and a
  mode-600 `~/.mistral_key`". 15: run directory = `vibe/` mounted + host-only
  `params.json`, "no script writes a key file there", the launcher reads
  `~/.mistral_key` (mode 600) and passes the variable by name, no key value in
  the `docker run` argv, plus the DEBUG-log caveat ("treat an archived run
  directory as sensitive"). The work-tree-refusal sentence is gone.
- `tests/README.md`: the same prerequisite rewording, with the parenthetical
  that the launcher reads the raw key from that file.
- `interfaces.md`: the generator row no longer claims `env.txt` or the refusal
  and states that it never reads `MISTRAL_API_KEY`; the mount/key paragraph
  describes the name-only `--env MISTRAL_API_KEY` resolved from the launcher's
  environment, no key value in the argv, and `.Config.Env` still showing it;
  the run-directory file contract and the `MISTRAL_API_KEY` env row follow.
- `data_models.md`: `env.txt` is dropped from the run-directory tree, and the
  paragraph says the directory holds no key file, where the key really lives,
  and that both scripts unlink a stale `env.txt`.
- `architecture.md`: the run-directory principle, the trust-boundary principle
  (name-only `--env`, `docker inspect`/`/proc` caveat) and the
  failure-containment line ("writes no key material at all").
- `components.md`: the run-configuration row loses `env.txt`.
- `review_notes.md`: the DEBUG-log risk now says the log is written inside the
  mounted `vibe/logs/`, the key lives in `~/.mistral_key` and in the launcher's
  and container's environments, and the key file is "not provably the only
  on-disk copy during a run" — the honesty Step 4's review round 1 demanded.
- `workflows.md` and `dependencies.md`: prerequisite reworded only.

Deviation 1 — `make` is absent in this container, so the gates were driven
directly: `/workspace/tests/run.sh`, `uvx ruff check`, `uvx ruff format
--check`, `uvx mypy --python-version 3.11` and `uvx reuse lint`, all with the
caches under `/workspace/.local/`. `tests/test-install.sh` still reports 54
tests / 42 failures, every one `rc=127` — the missing `make`, pre-existing and
unrelated to this step.

Deviation 2 — `REUSE.toml` **did** need a change, contrary to the guidance's
"no `REUSE.toml` change is expected". `uvx reuse lint` listed 30 files without
copyright/licensing information: 29 are this run's own bookkeeping
(`avoid_env.txt_file.md` plus `.agents/planning/avoid-env-txt-file/**`, all
tracked and committed in the earlier steps) and one is another run's record
(`.agents/planning/autonomous-pdd-prevent-ctx-window-exhaustion/rough-idea.md`).
Two precise globs were added to the existing original-content annotation —
`"avoid_env.txt_file.md"` and `".agents/planning/avoid-env-txt-file/**"` — and
no other path was touched (no broad ignore, no wildcard over the planning
tree). Lint now reports 279/280 files with copyright and license information
and still exits non-zero, because the remaining file belongs to a different
run: the operator must add
`".agents/planning/autonomous-pdd-prevent-ctx-window-exhaustion/**"` (or that
single file) to the same `[[annotations]]` block. It was left alone on purpose
— annotating it would change the compliance status of a file this step was not
asked to touch.

Deviation 3 — the Demo's "no `env.txt` reference remains anywhere under
`skills/` or the knowledge base" holds for the key-flow prose but not
literally: `launch_container.py`, `gen_container_config.py`, `interfaces.md`
and `data_models.md` still mention `env.txt` when describing the reviewed
stale-file cleanup of Steps 2-3. Removing those mentions would delete
behaviour the suite pins (`removed stale …`, "says nothing about env.txt when
it is absent", "removes the stale env.txt").

Operator note — the bare `uvx reuse lint` crashes in this image before linting
(`NoEncodingModuleError`: the `file` binary is missing), so the gate has to run
as `uvx --from 'reuse[charset-normalizer]' reuse lint`.

Deviation 4 (rebase resolution) — the branch was rebased onto `6a7d38a` (the
merged respawn-limits work) after this step was committed. This step touched
seven files that the base had also edited, and every conflict was the same
shape: the base adds *instance respawn* facts (the two new parameters, the
`## Respawn log`, the twice-spawned Architect) while this step rewrites the
*key flow* (`~/.mistral_key`, name-only `--env MISTRAL_API_KEY`, no
`env.txt`). In each case both sets of facts are true and independent, so both
were kept:

- `REUSE.toml`: both planning globs, `autonomous-pdd-prevent-ctx-window-exhaustion/**`
  (base) and `avoid-env-txt-file/**` (this step), in the same annotation
  block. This also resolves Deviation 2's open item — the foreign planning
  file is now annotated — so `uvx reuse lint` passes 331/331.
- `architecture.md`: kept the base's respawn principle and used this step's
  run-directory principle (no key file) and trust-boundary principle
  (name-only `--env`), merging the base's respawn clause into the
  "Bounded, verdict-driven loops" bullet.
- `data_models.md`: one shared `params.json` paragraph; merged the base's two
  respawn fields into this step's rewritten sentence and dropped the base's
  now-false "`env.txt` is written only when `MISTRAL_API_KEY` is set" clause.
- `interfaces.md`: the `scaffold_pdd.py` row keeps the base's respawn-limit
  mention; the `gen_container_config.py` row takes this step's version (no
  key file, no work-tree refusal).
- `review_notes.md`: kept the base's new `reviewer-basic` provider bullet and
  this step's rewritten DEBUG-log bullet (log under `vibe/logs/`, key not
  provably the only on-disk copy).

`AGENTS.md`, `tests/README.md`, `components.md`, `dependencies.md` and
`workflows.md` auto-merged; each was diffed against this step's original and
verified to be additions from the base only, with no base `env.txt`/
`--env-file` text reintroduced.

Rebase-era environment note — this checkout does have `make`, so the plan's
gate commands ran as written: `tests/run.sh` → ALL 5 SUITES PASSED (including
`test-install.sh` 54/0, which failed in the original container), `make lint`
"All checks passed!", `make format` "10 files left unchanged", `make
typecheck` "no issues found in 10 source files", and plain `uvx reuse lint`
331/331.

Results: `/workspace/tests/run.sh` →
`test-autonomous-pdd.sh: 767 tests, 0 failures` (unchanged — this step adds no
assertions, as required; Step 4's doc guards already cover the three skill
documents it does not touch), `test-validate-skill.sh` 31/0,
`test-compute-diff.sh` 33/0, `test-run-review.sh` 87/0, `test-install.sh` 54/42
(absent `make`); `uvx ruff check` "All checks passed!", `uvx ruff format
--check` "10 files already formatted", `uvx mypy --python-version 3.11`
"Success: no issues found in 10 source files"; `uvx reuse lint` 279/280 as
above.

Implications for the final review: no `env.txt`, `~/.mistral.env` or
`--env-file` statement survives that describes the current flow — the only
remaining references document the cleanup. The two open items are the foreign
planning file above and the design's R9/Testing-Strategy sentence that still
says `install -m 600` (recorded in `summary.md`, Manager-owned).
