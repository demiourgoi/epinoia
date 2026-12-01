# Step 2 review — round 1: `--env MISTRAL_API_KEY`, no `env.txt`, stale-file cleanup

## Summary of what I verified, and how

- Read the plan's working agreements, Step 2 and its Implementation notes, the
  design's R4, R5, R6, R7, R9 and Testing Strategy, then the fix commit
  (`git show HEAD`) and the current `launch_container.py` in full, the launcher
  and stale-`env.txt` parts of `test-autonomous-pdd.sh`, and
  `test-e2e-autonomous-pdd.sh` end to end (not only the diff).
- Ran the hermetic suite: `test-autonomous-pdd.sh: 701 tests, 0 failures`
  (687 before, +14 as the notes claim); the other hermetic suites are green and
  `tests/test-install.sh` fails only because `make` is absent (its `run make -C
  … install` calls return 127). Gates: `ruff check` "All checks passed",
  `ruff format --check` "10 files already formatted", `mypy --python-version
  3.11` "no issues found in 10 source files".
- Verified the argv in the docker stub log of that run
  (`.local/autonomous-pdd-tests/launch/docker.log`): `run -d -i -t --name
  feature-login --user 1001:1001 --env MISTRAL_API_KEY -e PDD_… -v …
  autonomous-pdd:latest` — `--env` and `MISTRAL_API_KEY` are two separate
  arguments, there is no `--env-file` and no key value anywhere in the line.
  `assert_file_grep '--env MISTRAL_API_KEY'` therefore pins the two-token form
  (an `--env=NAME` regression would not match), and the two not-grep
  assertions pin the absent file and the absent value.
- Drove the launcher live with a stub `docker` and a throwaway `HOME` under the
  gitignored `.local/review-probe`, reusing a copy of the fixture run directory:
  with a planted `run/env.txt` (`MISTRAL_API_KEY=stale-value`) the launch exits
  0, prints `launch_container.py: removed stale …/checkout.run/env.txt; the API
  key now comes from ~/.mistral_key only` on stderr, deletes only that file, and
  logs `run … --env MISTRAL_API_KEY …` with zero occurrences of `--env-file`
  and zero of the stale value. With a directory in place of the file the unlink
  fails, the launcher warns (`warning: cannot remove the stale … ([Errno 21] Is
  a directory …)`), keeps the directory and still exits 0 with the container
  started. Removal sits in run-directory validation, before `check_generated_
  parameters`, `build_mounts` and `run_docker`, and touches no other path.
- Checked the leftovers: `--env-file` and the `env.txt` exit-2 requirement are
  gone from the launcher with no dead code (`env_file` is only the stale path);
  every other `-e KEY=VALUE`, mount, name, `--user` and image argument is
  unchanged; the exit-code classes stay 0/2/3; the generator still writes
  `env.txt` (its assertions are green) because Step 3 removes that writer.
- Read the e2e edit for coherence: the prerequisite now needs
  `$HOME/.mistral_key` (`-f`, `-s`, `stat -c '%a'` = 600), `install` joined the
  tool list, the key is copied into `$E2E_HOME` before the launcher runs there,
  and the `docker inspect .Config.Env` dump keeps the `MISTRAL_API_KEY` line but
  redacts its value to `MISTRAL_API_KEY=<set>`, so the live suite writes no
  second plaintext key into its dumps and the assertion is strictly stronger
  than the design's `^MISTRAL_API_KEY=` (an empty value would stay
  `MISTRAL_API_KEY=` and fail). The suite cannot run here (Docker, a real key
  and tokens), so these edits were verified by reading, and I checked the
  ordering: the step-3a assertions precede the launch, and nothing later expects
  `env.txt`. One thing to know, not a defect: in this intermediate commit every
  launch of a freshly generated run directory prints the "removed stale
  env.txt" note, because the generator still writes the file until Step 3.

## Must fix

1. The e2e suite now leaves the operator's real API key on disk inside the
   checkout after every live run, which R7 forbids.
   (`tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh:89`, with
   `cleanup()` at :21-28 and the kept workspace at :290)
   - What is wrong: `install -m 600 "$HOME/.mistral_key"
     "$E2E_HOME/.mistral_key"` writes a second copy of the live key into
     `$REPO_ROOT/.local/autonomous-pdd-e2e/e2e.XXXXXX/home/`, and neither
     `cleanup()` nor anything else removes it — the suite deliberately keeps
     that directory "for inspection", so the copy survives the run and one more
     accumulates per run.
   - Why it matters: R7 promises the key's only on-disk home is
     `~/.mistral_key`, "outside every checkout and run directory", and lists
     "the live checkout" among the paths that never contain the key. `.local/`
     is inside the checkout the agents work in, so a live run leaves a readable
     copy of the key beside that checkout — the exposure this whole change
     exists to remove — and a later PDD run whose checkout is this repository
     would mount it into a container.
   - Fix: keep the key on disk exactly once — replace the `install` with
     `ln -s "$HOME/.mistral_key" "$E2E_HOME/.mistral_key"` (the launcher's
     `os.stat` follows symlinks and still enforces mode 600, so the isolation
     is identical and no copy is ever written). If the copy is kept, add
     `rm -f "$E2E_HOME/.mistral_key"` to `cleanup()` so it lives only while the
     suite runs.

## Should fix

2. The e2e step-3a assertions now fail for the very setup this change
   documents. (`tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh:152-153`)
   - What is wrong: the prerequisite no longer requires an exported
     `MISTRAL_API_KEY` (:42-52), and `E2E_ENV` never sets one, so
     `gen_container_config.py` takes its "MISTRAL_API_KEY is not set" path and
     writes no `env.txt` (`gen_container_config.py:250-266`). `assert_exists
     "$E2E_RUN/env.txt"` and `assert_mode 600 "$E2E_RUN/env.txt"` then fail on
     the first live run. They pass today only if the operator still exports the
     variable — the habit this change removes.
   - Why it matters: this commit knowingly turns the live suite red for the
     documented workflow, and nothing here can catch it (the suite needs Docker
     and tokens). The plan gives these two lines to Step 3, but Step 3's own
     replacement (`assert_missing "$E2E_RUN/env.txt"`) is already the truthful
     assertion once the suite stops supplying the variable, so the deferral
     buys nothing.
   - Fix: change :152-153 to `assert_missing "$E2E_RUN/env.txt"` (optionally
     asserting it after the launch instead, which is exactly the launcher's new
     contract) and move the header comment at :7 off "needs … MISTRAL_API_KEY"
     in the same edit; otherwise record in the notes that the live suite is
     expected to fail until Step 3 lands.

## Nice to have

3. The e2e prerequisite rejects a symlinked `~/.mistral_key` that the launcher
   accepts. (`tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh:50-52`)
   - What is wrong: `stat -c '%a'` (no `-L`) reports the *link's* mode, 0777, so
     an operator whose `~/.mistral_key` is a symlink to a mode-600 file in a
     secret store is refused with "must have mode 600 (got 0777)", while the
     launcher's `os.stat` follows the link and accepts it (the design's Data
     Model says "symlinks are followed; the target must qualify").
   - Why it matters: dotfile managers and secret-store symlinks are a common
     way to hold exactly this kind of file; the live suite would refuse a setup
     the product supports.
   - Fix: use `stat -Lc '%a'` in both places so the prerequisite checks the
     target's mode, like the launcher does.

4. Nothing pins the removal to *before* `docker run`.
   (`tests/skills/autonomous-pdd/test-autonomous-pdd.sh:1300-1333`)
   - What is wrong: all three cases observe the run directory after the launch
     finished, so a regression that moved the unlink after `run_docker` (or into
     the report path) keeps every assertion green, even though the design says
     the removal belongs to run-directory validation.
   - Why it matters: it is the only part of R6 the tests cannot see, and moving
     it would mean a failed `docker run` leaves the leftover in place.
   - Fix: one extra case with `DOCKER_STUB_RUN_FAIL=1` asserting exit 3 *and*
     `assert_missing "$LAUNCH_RUN/env.txt"` (a post-run unlink would leave the
     file behind when the launch fails), or have the stub record the file's
     existence when `run` is called.

Everything else in the step checks out: the argv form, the absence of any key
value, the warn-and-continue cleanup, the untouched rest of the invocation, and
the docstring/notes claims all match the code, and the hermetic suite and gates
are green.

Verdict: fix
The launcher change is correct and well tested, but the e2e edit leaves a copy of the operator's live key inside the checkout after every run, which the step's own R7 forbids.
