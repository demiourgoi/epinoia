# Step 2 review round 1 — rebuttal

All four findings are accepted. Nothing is rejected.

## Must fix

### 1. The e2e suite left a copy of the operator's live key inside the checkout — **Accept**

The finding is right about the code and about the requirement: `install -m 600
"$HOME/.mistral_key" "$E2E_HOME/.mistral_key"` wrote real key bytes into
`$REPO_ROOT/.local/autonomous-pdd-e2e/e2e.XXXXXX/home/`, the workspace is kept
"for inspection" (`test-e2e-autonomous-pdd.sh:303`) and `cleanup()` never
removed it, so the copy outlived every run. R7 lists "the live checkout" among
the paths that never contain the key, so the fix had to keep the key on disk
exactly once; I took the symlink option because it writes no key material at
all, which is stronger than removing a copy afterwards (a killed run, or any
future edit that drops the `rm`, would leave the copy behind).

Changed (`tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh:90-95`):
`ln -s "$HOME/.mistral_key" "$E2E_HOME/.mistral_key"` replaces `install -m
600`, and `install` leaves the required-tool list (`ln` joins it). This works
because the launcher's `load_mistral_api_key()` uses `os.stat()`, which follows
the link, so the target's mode is still enforced — the design's Data Model says
so explicitly ("symlinks are followed; the target must qualify",
`detailed-design.md:252`). Because the e2e suite cannot run here, the property
it now relies on is pinned hermetically instead
(`test-autonomous-pdd.sh`, group "the key file wins over the ambient
environment"): a new case links `$KEY_FILE` to a mode-600 file in a "secret
store" and asserts exit 0, `--env MISTRAL_API_KEY` in the stub log and the key
value absent from it, so hardening the launcher against symlinks would fail the
suite rather than silently breaking the live run. Judgement call for the
Manager: design R9 still says the suite "copies it in with `install -m 600`";
that sentence contradicts R7 and now describes no code. I did not edit the
design (the plan and the design belong to the Manager); it is recorded in
`summary.md` as an open item.

## Should fix

### 2. The e2e step-3a `env.txt` assertions fail for the documented setup — **Accept (done now, deferral overruled)**

The reviewer is right that the deferral buys nothing, and the design settles
it: R9 (`detailed-design.md:110-112`) requires that the e2e suite "asserts the
run directory has no `env.txt`", and the Testing Strategy spells the exact line
out (`:375`: "After step 3a: `assert_missing \"$E2E_RUN/env.txt\"`"), so the two
`assert_exists`/`assert_mode` lines were the only place where the test
contradicted the design's own contract — with the prerequisite no longer
exporting `MISTRAL_API_KEY`, `write_env_file()` takes its "not set" branch
(`gen_container_config.py:251-266`), writes nothing and exits 0, so both lines
fail on the first live run for exactly the workflow this change documents.

Changed in `tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh`:

- `:163` (replacing the `assert_exists`/`assert_mode` pair the review cites at
  `:152-153`): the two `env.txt` assertions became
  `assert_missing "$E2E_RUN/env.txt" "writes no key file beside the run"` (the
  design's Testing Strategy `:375` asks for exactly this), and
  a second `assert_missing` after `assert_rc 0 "launch_container.py exits 0"`
  (`:179`) pins the launcher's own contract — no key file survives the launch
  either.
- `:7-9`: the header no longer claims the suite needs `MISTRAL_API_KEY`; it
  names the mode-600 `~/.mistral_key` prerequisite.
- `:112-116`: `E2E_ENV` is now `env -u MISTRAL_API_KEY …`, so a variable left
  over from the old workflow cannot flip the new assertion red (or satisfy the
  launch); the suite proves the documented path — key file in, name-only
  passthrough out.
- `:27`: `cleanup()`'s `rm -f "$E2E_RUN/env.txt"` stays; with the generator
  still writing the file until Step 3 it is a harmless belt-and-braces line and
  Step 3 deletes it as planned.

Because the plan assigned these lines to Step 3, I removed that assignment from
Step 3's guidance text (one clause) so the plan does not ask for work already
done, and recorded the change in Step 2's Implementation notes.

## Nice to have

### 3. The prerequisite rejects a symlinked `~/.mistral_key` the launcher accepts — **Accept**

Correct: plain `stat -c '%a'` reports the link's own mode (0777), so an operator
whose key lives in a secret store and is linked into `~/.mistral_key` would be
turned away with "must have mode 600 (got 0777)" while the launcher, per Data
Model `:252`, would accept the very same file. Changed
(`test-e2e-autonomous-pdd.sh:50-56`): the mode is read once into
`MISTRAL_KEY_MODE="$(stat -Lc '%a' …)"` and both the check and the remedy
message use it, so the prerequisite follows the link like `os.stat()` and the
message can no longer print a mode that differs from the one it compared.

### 4. Nothing pinned the removal to *before* `docker run` — **Accept**

Correct: every existing stale-`env.txt` case observed the run directory after a
successful launch, so moving the unlink after `run_docker` (or into the report
path) would have kept the suite green while a failed launch left the leftover
beside the checkout. The docker stub already had the hook, so the new case
(`test-autonomous-pdd.sh`, group "stale env.txt from an older version") plants
`MISTRAL_API_KEY=stale`, launches with `DOCKER_STUB_RUN_FAIL=1`, and asserts
exit 3, the failed `docker run` on stderr, the `run -d -i -t` attempt in the
stub log, and `assert_missing "$LAUNCH_RUN/env.txt"` — a post-run unlink leaves
the file behind and fails it.

## Verification

Hermetic suite `/workspace/tests/run.sh`:
`test-autonomous-pdd.sh: 708 tests, 0 failures` (701 before, +7 for the two new
cases), `test-validate-skill.sh` 31/0, `test-compute-diff.sh` 33/0,
`test-run-review.sh` 87/0, `test-install.sh` 54 tests / 42 failures, all
`rc=127` from the absent `make` (pre-existing, unchanged). Gates: `uvx ruff
check` "All checks passed!", `uvx ruff format --check` "10 files already
formatted", `uvx mypy --python-version 3.11` "Success: no issues found in 10
source files". The e2e suite was again **not** run (Docker, a real key, model
tokens, and this container denies `bash -n`); its edits were verified by
reading, and an operator now sees: prerequisite checks on the real
`~/.mistral_key` (mode of the target, not of a link), a fixture home whose
`.mistral_key` is a symlink to that file, a step-3a `assert_missing` on
`$E2E_RUN/env.txt`, and `MISTRAL_API_KEY=<set>` from `docker inspect
.Config.Env`. No key bytes are written under `$REPO_ROOT` at any point.
