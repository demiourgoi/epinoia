# Step 3 review — round 1

Step 3 (the generator stops writing `env.txt`) is committed as `8a65299`. It removes
`write_env_file`, `write_private_file`, `check_env_placement` and the private `run_git` from
`skills/autonomous-pdd/scripts/gen_container_config.py`, replaces the write with a
warn-and-continue removal of a stale file, and rewrites the three generator test groups plus the
last e2e `env.txt` bookkeeping. I reviewed the diff, ran the generator against planted leftovers,
read every changed assertion, and re-ran the hermetic suite and the gates.

What I verified, and how:

- **Diff**: `git show HEAD -- skills/autonomous-pdd/scripts/gen_container_config.py` and the same for
  `tests/skills/autonomous-pdd/test-autonomous-pdd.sh` and `test-e2e-autonomous-pdd.sh`. No
  `write_env_file`, `write_private_file`, `check_env_placement`, private `run_git`,
  `import subprocess`, `os.environ`, `os.open` or leftover `env.txt` writer remains in the module;
  `os`, `re`, `json` and `Callable` still have live users, so nothing F401-shaped was left behind.
- **Generator behaviour, by running it** in a throwaway checkout under the gitignored
  `/workspace/.local/review-probe/`: with `MISTRAL_API_KEY=secret-value` the run directory holds
  only `params.json` and `vibe/`, and the key value appears in no file; with a planted
  `env.txt` (`MISTRAL_API_KEY=stale-key`) it exits 0, prints `removed stale …; the API key now comes
  from ~/.mistral_key only` on stderr, removes the file, and still writes `params.json`; with a
  *directory* named `env.txt` it exits 0, prints `warning: cannot remove the stale … ([Errno 21] Is a
  directory…)`, keeps the leftover, and still writes `params.json`.
- **Ordering** (gen_container_config.py:316-323): the two `mkdir` calls, then
  `remove_stale_env_file(run_dir)`, then the first `write_text` at :325. A stale copy therefore cannot
  survive a regeneration, and nothing can re-create it afterwards. `params.json` is produced by
  unchanged code (`json.dumps(params, indent=2, sort_keys=True)`), so old run directories keep passing
  the launcher's drift guard; the golden fixtures still match.
- **Tests**: the layout group asserts `env.txt` and `vibe/env.txt` are missing, the exported fixture key
  appears nowhere under the run directory, no stderr line mentions `env.txt` or `MISTRAL_API_KEY`, and
  `ls -A` lists exactly `params.json vibe `; the key group plants a stale file and asserts removal plus
  the note, then plants a directory and asserts the warn-and-continue path; the wrapper group exits 0,
  writes `params.json`, removes a planted `env.txt`, and no longer expects "is not ignored there" or a
  `.gitignore` remedy. I listed every removed test line: all are env.txt/key related or the
  now-meaningless `env MISTRAL_API_KEY=` prefixes, so no unrelated assertion was dropped silently.
- **e2e**: the cleanup `rm -f "$E2E_RUN/env.txt"` and the then-unused `E2E_RUN=""` are gone; `E2E_RUN` is
  assigned at :75, before every use; the only remaining references are the two
  `assert_missing "$E2E_RUN/env.txt"` checks (:159, :175) and the unrelated `container-env.txt` dump
  (:82). The suite cannot run here (Docker, a real key, tokens), so this part is read-only verified.
- **Suite and gates**: `/workspace/tests/run.sh` → `test-autonomous-pdd.sh: 723 tests, 0 failures`
  (708 before this step), every other hermetic suite green; `tests/test-install.sh` fails only because
  `make` is not installed (42 × rc=127). `uvx ruff check`, `uvx ruff format --check` and
  `uvx mypy --python-version 3.11` are all clean.

## Must fix

None.

## Should fix

None.

## Nice to have

1. `implementation/plan.md:467` and `summary.md:347` say "the launcher's own stale-file removal (Step 2)
   remains the only `env.txt` code in the repository". That is no longer true: the generator now owns
   `remove_stale_env_file` (gen_container_config.py:191-216, called at :323), and the notes themselves
   describe it (plan.md:393-399). Why it matters: Step 4 and Step 5 build on this record; "no `env.txt`
   code" invites someone to delete the new guard or to write a repo-truth sentence that contradicts the
   code. Fix: reword to "the only code that still mentions `env.txt` is the two stale-file removals
   (generator and launcher), both warn-and-continue".
2. `implementation/plan.md:349-350` tells the implementer that "module docstring no longer mentions
   `env.txt`", but the docstring at gen_container_config.py:11-16 deliberately keeps one sentence about
   the stale-file removal, and the Implementation notes do not record that deviation (they only say the
   docstring states that the generator reads no key and writes no key file). Why it matters: it is the
   one place where a reader comparing guidance to code sees a contradiction, and Step 2's notes showed
   the value of recording exactly this kind of deviation. Fix: add one line to the notes — the docstring
   keeps a single `env.txt` sentence documenting the new removal.
3. `tests/skills/autonomous-pdd/test-autonomous-pdd.sh:1135` asserts that `fixture-key` appears nowhere
   under `$GC_WRAPPER_RUN`, but the run it checks (:1131-1133) is a bare `run_split "$GEN_CONFIG"` with
   no key exported, so no code path could put that string there; the real value check is :1114 with
   `fixture-key-123`. Why it matters: it is an assertion that cannot fail for its stated reason, which
   is the kind of green that hides a regressed wrapper path. Fix: export `MISTRAL_API_KEY=fixture-key-123`
   in that run and check `fixture-key-123`, or assert that the planted `stale` value is gone.
4. `tests/skills/autonomous-pdd/test-autonomous-pdd.sh:748-756`: `assert_no_key_under` redirects
   `grep`'s stderr to `/dev/null`, so a missing or unreadable directory yields a silent pass. Callers
   currently pass directories that exist, so the risk is small. Fix: `[[ -d "$dir" ]] || fail "$desc
   (missing $dir)"` before the grep, or drop the redirect.

The step does what the plan and R3/R6/R9 ask, the failure paths behave as the design describes, and the
new assertions fail on the regressions they name.

Verdict: Ship
