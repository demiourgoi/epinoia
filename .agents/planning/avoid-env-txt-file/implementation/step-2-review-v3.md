# Step 2 review — round 3: advanced (late) review of `--env MISTRAL_API_KEY`

Reviewed change: commits 95ff5f5 ("PDD implementation step 2"), a73459a
(round-1 fixes, tests only — the launcher was untouched in the fix round) and
3e4e453 (the round-2 review file). The code under review is the `--env
MISTRAL_API_KEY` passthrough and the stale-`env.txt` removal in
`skills/autonomous-pdd/scripts/launch_container.py` (:490-508 stale block,
:536-548 argv), the happy-path and stale-`env.txt` groups of
`tests/skills/autonomous-pdd/test-autonomous-pdd.sh` (:1252-1255, :1300-1343)
plus the symlink pin (:1544-1553), and the e2e edits in
`tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh` (prerequisite :46-58,
`ln -s` :95, `E2E_ENV` :115, `assert_missing` :163/:179, redacted dump :206,
`<set>` assertion :226).

## Summary of what I verified, and how

- Read the plan's Step 2 section and Implementation notes, the design's
  R4-R9, Data Models, Error Handling and Testing Strategy, rounds 1-2 and
  the round-1 rebuttal, then the whole current launcher, the launcher/stale
  groups of the hermetic suite and the whole e2e suite (not only the diffs),
  and the three commits' file lists (nothing outside the named files moved).
- Re-ran the hermetic suite: `test-autonomous-pdd.sh: 708 tests, 0 failures`;
  the other hermetic suites green; `test-install.sh` fails only for the
  absent `make` (42 × rc=127, pre-existing). Gates re-run with the uv cache
  under the gitignored `.local/uv-cache`: `ruff check`, `ruff format
  --check` and `mypy --python-version 3.11` all clean.
- **Proved the key value cannot reach any argv, log line or on-disk
  artifact**, with two distinctive marker values driven through the real
  launcher under `.local/advanced-review-s2` (stub docker, fixture HOMEs, no
  network, `git status` stays clean): the key file held `FILE-KEY`, while the
  still-present generator writer put a *different* `GEN-KEY` into
  `run/env.txt` (the Step-3 intermediate state, reproduced exactly). After a
  successful launch a full-tree scan of every artifact the code produced —
  the docker stub log (the argv), the launcher's stdout report, its stderr,
  the run directory and the checkout — finds **zero** occurrences of either
  marker; the argv is `run -d -i -t --name … --user … --env MISTRAL_API_KEY
  -e PDD_…` (two separate tokens, no `--env-file`, no value); the report and
  every message name no key; and the only on-disk copy of the file key is the
  key file itself. The stub's `DOCKER_STUB_ENV_DUMP` observation file (test
  infra only, gitignored) holds exactly `FILE-KEY` even though `env.txt`
  held `GEN-KEY` — which proves both the R4 passthrough (the docker client's
  inherited environment carries the *file's* key) and that `env.txt` is
  truly dead.
- **Checked every failure path for leftovers.** A failed `docker run`
  (planted `env.txt` + `DOCKER_STUB_RUN_FAIL=1`) exits 3, and the stale
  `env.txt` is gone *before* the run — no marker value anywhere afterwards.
  A key-file failure (mode 644) exits 3 with the mode message and writes
  nothing new; a *pre-existing* stale `env.txt` survives that failed attempt
  because the design puts the removal in run-directory validation, after the
  key check — it is removed on the next good launch (verified). Edge probes:
  an `env.txt` symlink to a file outside the run dir is unlinked as a link
  only (the out-of-tree target survives byte-identical); an `env.txt`
  *directory* only warns (`warning: cannot remove the stale … [Errno 21]
  Is a directory …`) and the launch proceeds; a dangling `env.txt` symlink
  is left alone (finding 1 below).
- **Mutation-checked the new assertions** with 7 mutated launcher copies
  under `.local` (tracked files untouched), each driven with the suite's
  exact fixture input and scored against the suite's own assertions:
  `--env=MISTRAL_API_KEY` (the `=` form) → RED on the two-token grep; the
  value in the argv (`-e MISTRAL_API_KEY=<key>`) → RED on the
  `fixture-key` not-grep; removal disabled → RED on the stale, failed-run
  and unremovable cases; removal moved *after* `docker run` → RED on the
  failed-run `assert_missing` (and the stale case's note assertions);
  fatal unlink failure (exit 2) → RED on the unremovable case; symlink
  rejection (`os.lstat`) → RED on the new symlink case — the hermetic pin
  the live e2e suite now depends on; the note printed unconditionally → RED
  on the "says nothing about env.txt" case. 10 of 11 evaluations red, the
  one green (the unconditional note *with* a stale file present) is caught by
  the no-file case instead; the unmutated launcher passes all six
  assertion sets. An earlier run of this probe had a missing `PYTHONPATH`,
  which made every mutant die at import — those vacuous reds were discarded
  and re-run properly; the numbers above are from the fixed probe.
- **Checked the e2e suite as it would run on a real host** (it cannot run
  here — no Docker, no key, no tokens, and `bash -n` is denied, so the file
  was verified by reading, consistent with rounds 1-2): the prerequisite
  checks the operator's real `~/.mistral_key` with `-f` (regular file,
  symlinks followed — a symlink to a fifo or directory is refused here),
  `-s`, and the *target's* mode via `stat -Lc '%a'` (a dotfile-managed or
  secret-store key passes, matching the launcher's `os.stat`; the remedy
  prints the mode it compared). `ln -s` into `$E2E_HOME` writes no key bytes
  under `$REPO_ROOT` — the kept-for-inspection workspace holds only a
  symlink. `E2E_ENV` scrubs `MISTRAL_API_KEY`, so the generator's
  `write_env_file` deterministically writes nothing and both
  `assert_missing` calls (after step 3a and after the launch) are
  deterministic; a leftover export from the old workflow can neither
  satisfy the launch nor flip them. The `Config.Env` dump redacts the value
  to `MISTRAL_API_KEY=<set>` before it touches disk, and the assertion is
  strictly stronger than the design's `^MISTRAL_API_KEY=` (an empty value
  stays `=` and fails). The key is single-line validated upstream, so the
  sed redaction cannot be split across lines. Nothing in the changed lines
  can fail for a reason unrelated to the change; the container-log dump is
  unchanged from before the step (the container env held the key via
  `env.txt` then too) and remains the documented R8 residual.
- **Checked the interaction with the still-present generator writer**
  (Step 3 removes it): while an operator still exports
  `MISTRAL_API_KEY`, every *freshly generated* run directory gets an
  `env.txt`, and the first launch of that directory prints the "removed
  stale …; the API key now comes from ~/.mistral_key only" note exactly
  once (verified: the second launch of the same directory prints nothing).
  For the documented new workflow (no export) and for the e2e suite the
  note never fires. This is **acceptable for this intermediate commit and
  must not change**: the note is truthful, stderr-only, is R6's designed
  wording, targets exactly the migration audience, and disappears by itself
  when Step 3 deletes the writer; suppressing it in the launcher would
  contradict R6 and add complexity for a two-commit window.
- Confirmed no dead code or contradiction: `env.txt` appears in the
  launcher only in the docstring's stale-file sentence and the removal
  block; the docstring's exit-code text stays accurate (the removal can
  only warn); the exit classes stay 0/2/3; `params.json` drift handling is
  untouched, so old run directories still pass the drift guard and lose
  their `env.txt` on the next launch (R6).

## Must fix

None. The key value provably stays out of the argv, every log line and every
generated artifact; all failure paths leave no new secret; the stale-file
contract holds before `docker run` and on unremovable leftovers; the e2e
edits are deterministic, redacted and pinned hermetically; and nothing in
the step contradicts the design or the plan.

## Should fix

None.

## Nice to have

1. A dangling `env.txt` symlink is never removed, because `Path.exists()`
   follows the link. (`skills/autonomous-pdd/scripts/launch_container.py:493-494`)
   - **What this is:** the removal is guarded by `env_file.exists()`, which
     resolves symlinks; for a dangling symlink (`ln -s /gone
     checkout.run/env.txt`) it returns False, so every launch leaves the
     link, prints nothing, and exits 0 (verified by probe).
   - **Problem:** the design says a stale `env.txt` in the run directory is
     unlinked on launch; a lexically present leftover survives forever. The
     impact is cosmetic — the link holds no secret and blocks nothing — and
     reaching it requires a manually created symlink (the generator always
     wrote a real file), which is why this is not a should-fix.
   - **Fix:** drop the `exists()` guard and let `unlink()` report:
     `try: env_file.unlink()` / `except FileNotFoundError: pass` /
     `except OSError as exc: <warn>` / `else: <note>`. This also removes
     the check-then-unlink race and is one branch simpler.
   - **If we skip it:** a manually planted dangling link named `env.txt`
     outlives every launch; nobody is misled and nothing leaks.

2. The e2e prerequisite does not check that the operator can *read* their
   key file. (`tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh:46-58`)
   - **What this is:** the prerequisite checks `-f`, `-s` and the target's
     mode with `stat -Lc` — none of which needs read permission on the file
     itself (stat needs only traversal on the parents). Reasoned case, not
     probed (modelling it needs a second uid): a key created with `sudo`
     (root-owned, mode 600) passes the prerequisite, then the launcher's
     `read_text` fails and the suite dies at step 3b with K4's clean
     `cannot read …` exit-3 message instead of failing at step 0.
   - **Problem:** the failure is loud and diagnostic, but it happens after
     the image build and the fixture scaffolding; a one-line prerequisite
     check would fail fast with the remedy.
   - **Fix:** add `if [[ ! -r "${HOME}/.mistral_key" ]]; then echo "FAIL …
     is not readable by you" >&2; exit 1; fi` next to the mode check (the
     suite runs the launcher as the same user, so `-r` is exactly the
     launcher's condition).
   - **If we skip it:** an operator with a root-owned key gets a correct
     but late diagnosis, at the launch step instead of the prerequisite.

3. Carried from round 2, still open and re-verified: the design still
   prescribes the key *copy* the code no longer makes.
   (`design/detailed-design.md:102-103` (R9) and `:373-374` (Testing
   Strategy))
   - **What this is:** both sentences still say the e2e suite "copies it
     in with `install -m 600`"; the code links (`ln -s`, target mode 600
     enforced through `os.stat`), which is what R7 requires and what rounds
     1-2 approved.
   - **Problem:** the design is the artifact the final review checks the
     code against; the symlink choice should read as the considered fix it
     is, not as drift. The author correctly left this Manager-owned edit
     recorded in `summary.md` as an open item.
   - **Fix:** replace the two copy sentences with the symlink wording
     before the final review.
   - **If we skip it:** the final review rediscovers it, or worse, waves
     the design through with a sentence describing no code.

4. Carried from round 2, still open and re-verified: the generator's
   "no key" warning still claims the launcher will refuse.
   (`skills/autonomous-pdd/scripts/gen_container_config.py:262-263`)
   - **What this is:** without an exported `MISTRAL_API_KEY` (now the
     documented workflow, and exactly what the e2e suite runs),
     `write_env_file` warns "… was not written (launch_container.py will
     refuse to start the container)" — false since this step; the launch
     proceeds on `~/.mistral_key` alone.
   - **Problem:** every e2e generator run prints a false statement; an
     operator following the new docs is told the launch will fail, and it
     then succeeds.
   - **Fix:** none needed in this step — Step 3 deletes `write_env_file`
     outright; just make sure Step 3 does not carry the sentence anywhere.
   - **If we skip it:** the sentence disappears with Step 3 anyway; until
     then it is one misleading stderr line per generator run without the
     variable.

## Verdict

No blocker: the secret-reach proof, the failure-path probes, the mutation
battery (10 genuine reds), the hermetic 708-test green suite with clean
gates, and the by-reading e2e verification all hold, the one intermediate-state
wart (the removal note firing once per still-exported-var generation) is
truthful, designed R6 wording that Step 3 erases, and the only findings are
two tiny hardening items plus two already-recorded open items.

Verdict: Ship
