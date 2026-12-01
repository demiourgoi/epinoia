# Step 2 review — round 2: the round-1 fixes

## Summary of what I verified, and how

- Read the round-1 review, the rebuttal, the fix commit (`git show HEAD`), the
  plan's updated Step 2 notes and Step 3 clause, the summary's open item, the
  design's R4–R7/R9 and Testing Strategy, and the current
  `launch_container.py`, the launcher/stale-`env.txt` parts of
  `test-autonomous-pdd.sh` and `test-e2e-autonomous-pdd.sh`.
- Every rebuttal claim checks out against the code. `install -m 600` is gone
  from the tree (`git grep "install -m"` in `tests/` returns nothing); the e2e
  fixture home now gets `ln -s "$HOME/.mistral_key" "$E2E_HOME/.mistral_key"`
  (`test-e2e-autonomous-pdd.sh:95`), so no key bytes are written under
  `$REPO_ROOT`; `ln` replaced `install` in the required-tool list (:32); the
  prerequisite reads the target's mode with `stat -Lc '%a'` into
  `MISTRAL_KEY_MODE` (:52) and the remedy message prints the same value;
  `E2E_ENV` gained `-u MISTRAL_API_KEY` (:115) so a leftover export can neither
  satisfy the launch nor make the generator write `env.txt`; step 3a now
  asserts `assert_missing "$E2E_RUN/env.txt"` (:163) plus a second
  `assert_missing` after the launch (:179); the header names the mode-600
  `~/.mistral_key` (:7-9); the cleanup `rm -f "$E2E_RUN/env.txt"` stays (:27)
  and is still Step 3's to delete.
- `launch_container.py` was not touched in this round (the commit touches only
  the two test files and the planning notes), so the launcher side of Step 2 is
  unchanged; I re-checked it anyway: `--env`/`MISTRAL_API_KEY` are two separate
  arguments with no value, no `--env-file` anywhere, and the stale-`env.txt`
  unlink sits in run-directory validation before `check_generated_parameters`,
  `build_mounts` and `run_docker`, removing only `run_dir/env.txt` and only
  warning on `OSError`.
- Verified the symlink property the live suite now depends on, both by reading
  (`load_mistral_api_key` uses `os.stat`, which follows links, and
  `stat.S_ISREG`/`S_IMODE` then apply to the target) and by driving the real
  launcher with a stub `docker` and throwaway HOMEs under the gitignored
  `.local/review-probe`: symlink → mode-600 file is accepted (the run proceeds
  to the parameter-drift check, exit 2, i.e. past the key load); symlink →
  mode-644 file exits 3 with `must have mode 600 (got 0644)`; symlink → a
  directory exits 3 with `not a regular file`; a dangling symlink exits 3 with
  `MISTRAL_API_KEY is not set: … is missing`. All four are clean
  `launch_container.py:` messages, never a traceback.
- Checked the two new hermetic cases are real, not decoration. The symlink case
  (`test-autonomous-pdd.sh:1540-1553`) links the fixture key to a mode-600 file
  in a "secret store" and asserts exit 0, `--env MISTRAL_API_KEY` in the stub
  log and no `fixture-key` in it — a launcher that used `os.lstat`, rejected
  symlinks, or dropped the `--env` pair turns it red, which is exactly the
  guarantee the live suite now leans on. The failed-run case (:1332-1343)
  plants `run/env.txt`, launches with `DOCKER_STUB_RUN_FAIL=1` and asserts
  exit 3, `docker run failed` and `assert_missing "$LAUNCH_RUN/env.txt"`, so an
  unlink moved after the returncode check leaves the leftover and fails it.
  Both are non-vacuous (the file is planted immediately before and the stub log
  is truncated immediately before).
- Ran the hermetic suite: `test-autonomous-pdd.sh: 708 tests, 0 failures`
  (701 before, +7 for the two new cases, as the rebuttal says); the other
  hermetic suites are green and `tests/test-install.sh` fails only for the
  absent `make` (42 × rc=127, unchanged). Gates: `ruff check` "All checks
  passed", `mypy --python-version 3.11` "no issues found in 10 source files"
  (`ruff format --check` was clean in round 1 and the Python tree is untouched
  since).
- Checked the deferred design wording is recorded honestly: the plan's Step 2
  notes carry a "Deviation carried by finding 1" paragraph naming design R9
  and the Testing Strategy's copy sentence as stale, the Step 3 guidance no
  longer asks for the work already done here, and `summary.md` lists it as an
  explicit "Open item for the Manager" with the line references.
- Also checked the e2e edit for coherence without running it: the step-3a
  `assert_missing` is now deterministic (the suite unsets the variable, so
  `write_env_file()` cannot write the file), nothing later expects `env.txt`,
  and the `Config.Env` dump still redacts the value to `MISTRAL_API_KEY=<set>`.
  No key bytes end up under `$REPO_ROOT`: the only `.mistral_key` under
  `tests/` that is not a fixture `printf` is the e2e symlink.

## Must fix

None.

## Should fix

None.

## Nice to have

1. Design R9 and the Testing Strategy still prescribe the key *copy* the code
   no longer makes. (`design/detailed-design.md:102-103` and `:373-374`)
   - What is wrong: R9 says the suite "copies it in with `install -m 600
     \"$HOME/.mistral_key\" \"$E2E_HOME/.mistral_key\"`" and the Testing
     Strategy says "the suite then copies the verified key in"; both sentences
     contradict R7 and now describe no code.
   - Why it matters: the design is the artifact later rounds (and the final
     review) check the code against; left as is, the symlink choice reads as
     drift rather than as the considered fix it is. The author recorded it in
     the plan and the summary as an open item instead of editing a
     Manager-owned artifact, which is the right call, but it should be closed
     before the final review.
   - Fix: replace those two sentences with the symlink wording (`ln -s
     \"$HOME/.mistral_key\" \"$E2E_HOME/.mistral_key\"`, target mode 600
     enforced through `os.stat`), keeping the Testing Strategy's
     `assert_missing "$E2E_RUN/env.txt"` line, which this round implemented.

2. The generator's "no key" warning still claims the launcher will refuse.
   (`skills/autonomous-pdd/scripts/gen_container_config.py:262-263`)
   - What is wrong: `write_env_file()` warns "… `env.txt` was not written
     (launch_container.py will refuse to start the container)". Since Step 1 the
     launcher reads `~/.mistral_key` and never refuses for a missing
     `env.txt`, and since this round the e2e suite always takes that branch
     (`E2E_ENV` unsets the variable), so every live run prints a statement that
     is no longer true.
   - Why it matters: an operator who runs the generator without exporting the
     variable — the documented workflow — is told the launch will fail, and it
     then succeeds; that invites a bogus troubleshooting detour.
   - Fix: drop the parenthetical now, or leave it to Step 3, which deletes
     `write_env_file()` outright; either way make sure Step 3 does not ship the
     sentence.

Everything the round-1 review asked for is fixed, the fixes are tested (two new
non-vacuous cases), R4–R7 and R9 hold for this step, and the suite and gates are
green.

Verdict: Ship
All four round-1 findings are closed in the code and pinned by tests or recorded as a Manager open item, the live suite now keeps exactly one on-disk copy of the key, and the hermetic suite and gates are green.
