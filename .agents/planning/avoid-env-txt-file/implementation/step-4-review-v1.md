# Step 4 review — round 1

Step 4 (skill documents describe the `~/.mistral_key` flow; the suite's doc guards pin
them) is committed as `53b1e09`. I diffed the three documents and the doc-guard group,
checked every changed operator instruction against `launch_container.py` and
`gen_container_config.py`, ran the guard patterns by hand, and re-ran the suite and the
validator.

What I verified, and how:

- **Diff**: `git show HEAD -- skills/autonomous-pdd/SKILL.md README.md
  references/references.md tests/skills/autonomous-pdd/test-autonomous-pdd.sh`. Only
  key-flow text and the wrapper-repository section changed. The pre-existing guidance on
  git identity, mounts, resume, budgets, the checkout and the other troubleshooting
  entries is still there; the deleted wrapper entry described an exit 2 the generator no
  longer emits (Step 3).
- **Code facts behind the new text**: the launcher reads `Path.home()/".mistral_key"` and
  checks exists → regular file → mode `0600` (before reading) → UTF-8 read → non-empty →
  single line → no NUL → not `KEY=VALUE`, every failure `die(3)`
  (`launch_container.py:165-221`). The messages the docs paraphrase are real: "MISTRAL_API_KEY
  is not set: … is missing; create it with an editor … chmod 600", "must have mode 600
  (got 0…); run: chmod 600", "not a regular file", "is empty", "single line", "raw key
  only". The argv has `"--env", "MISTRAL_API_KEY"` as two entries (:547-548), the only
  run-directory mount is `run_dir/vibe` → `/home/agent/.vibe` (:303), and `params.json`
  stays host-only.
- **Greps**: no `env.txt`, `~/.mistral.env`, `--env-file`, `git work tree` or
  `export MISTRAL_API_KEY` remains in the three documents; the only stale repo-level
  mentions are `AGENTS.md:109` and `tests/README.md:51`, which the notes assign to Step 5.
- **Doc guards**: `assert_file_grep`/`assert_file_not_grep` use `grep -qE`
  (`tests/lib.sh:88-104`), so the escaped patterns (`\*\*Advanced\*\*`, `\-\-env-file`)
  match literally. The new loop runs 27 assertions, the `--env` pair 2, the honesty loop
  6 — 35 in total, replacing 5, which matches the reported +30.
- **Suite and gates**: `/workspace/tests/run.sh` → `test-autonomous-pdd.sh: 753 tests, 0
  failures`; `test-install.sh` 54/42, all `rc=127` because `make` is absent.
  `validate-skill.py` → 0 errors / 0 warnings; `SKILL.md` is 370 lines (< 500).

## Must fix

1. The two skill documents still make the absolute run-directory claim that R7 excludes,
   and it contradicts the DEBUG-log caveat a few lines above it
   (`skills/autonomous-pdd/README.md:209-210`, `:218-219`, `:228`;
   `skills/autonomous-pdd/SKILL.md:168-169`, `:234`, `:243`).
   - What is wrong: README:209 says "The key therefore never enters the argv, the run
     directory, or the live-mounted checkout", :218 says "`~/.mistral_key` is its only
     home, so there is nothing to clean up after a run", and :228 says "the directory
     holds no secret at all". SKILL repeats it at :168-169 ("the value never … enters …
     the run directory"), :234 ("never enters … the run directory") and closes with "no
     cleanup is needed" (:243). The launcher-scoped sentences (:209, :168-169, :234) are
     true as far as the argv and the launcher's own writes go; the defect is that :218-219,
     :228 and :243 extend the claim to the whole run directory and to cleanup. Yet
     README:213-214 and SKILL:239-240 state that Vibe's DEBUG logs in the mounted run home
     may capture the request headers — and that home is `{checkout_root}.run/vibe/`, inside
     the run directory the text calls secret-free.
   - Why it matters: the design's R7 says the absolute "never contains the key" holds for
     "the generator's output", and explicitly adds that "the mounted Vibe home is *not*
     covered by an absolute claim". These sentences turn that caveat into "nothing to
     clean up", so an operator following the manual can archive or share a run directory
     that still holds key material in its logs — the residual this change exists to make
     visible, not to deny.
   - Fix: scope the claim to the scripts ("no script in this skill writes the key to a
     file; `~/.mistral_key` is the only intentional on-disk copy"), say the layout
     contains no key file rather than "no secret at all", and replace "nothing to clean
     up" with a sentence such as "delete `{checkout_root}.run/` (or at least the `vibe/`
     logs) before sharing or archiving a run, because Vibe's DEBUG logs may contain the
     request headers". Leave the `docker inspect` / `/proc/self/environ` / "not unreadable
     inside the container" sentences unchanged; they satisfy R8.

## Should fix

2. The new guard loop does not pin the absence of the old `export MISTRAL_API_KEY=…`
   instruction (`tests/skills/autonomous-pdd/test-autonomous-pdd.sh:2087-2105`).
   - What is wrong: the loop asserts the new positive text and five old-flow strings
     (`env.txt`, `mistral.env`, `--env-file`, `source ~/.mistral`, `git work tree`), but
     the operator example in `SKILL.md` used to open with `export MISTRAL_API_KEY=...`
     and nothing forbids that line coming back. A partial revert that re-adds it to the
     example would pass every guard, because the document must still contain
     `--env MISTRAL_API_KEY` (:2107-2110) and `~/.mistral_key`.
   - Why it matters: the notes justify the extra not-greps as protection against exactly
     this kind of partial revert; the most likely leftover of the old flow — the copied
     example command — is the one not covered, so a doc regression there stays green.
   - Fix: add `assert_file_not_grep 'export MISTRAL_API_KEY'` inside the loop. No document
     contains that string today ("no `MISTRAL_API_KEY` is exported" does not match it), so
     the guard passes now and fails if the old example returns.

## Nice to have

3. `tests/skills/autonomous-pdd/test-autonomous-pdd.sh:2104-2105` forbids the phrase "git
   work tree" in all three documents. The refusal is gone and a checkout inside another
   git work tree is now supported, so a legitimate future sentence ("a checkout inside
   another git work tree works; only the run directory sits there") would fail the guard.
   Narrow it to the old refusal wording (`is not ignored there`, `.gitignore`) or drop it.
4. `tests/skills/autonomous-pdd/test-autonomous-pdd.sh:2072-2075` re-asserts the README
   key page and "Advanced" that the new loop already checks (stricter, at :2092-2095).
   Dropping the two older lines removes the duplicate without losing coverage.

The documents are accurate on every operator-facing mechanic — key path, mode, exit 3,
launcher-only re-run, run-directory layout, docker inspect and /proc exposure — and the
suite is green; only the absolute "no secret / nothing to clean up" wording, which R7
does not allow and the docs themselves contradict, keeps this from shipping.

Verdict: fix
