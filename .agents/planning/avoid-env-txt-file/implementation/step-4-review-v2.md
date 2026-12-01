# Step 4 review — round 2

The round-1 fixes (commit `20055a5`) are in: the documents now scope the on-disk claim to the
code, give the cleanup action, and the doc guards pin the honest wording. I re-read the two
changed document sections against `launch_container.py` / `gen_container_config.py`, checked each
rebuttal claim, ran the suite and the validator, and looked for defects the fix introduced.

What I verified, and how:

- **Fix diff**: `git show 20055a5 -- skills/autonomous-pdd/README.md SKILL.md
  tests/skills/autonomous-pdd/test-autonomous-pdd.sh`. README now says "No script in this skill
  writes the key into the docker argv or into a file in the run directory, and the launcher mounts
  no key file" and "`~/.mistral_key` is the only intentional on-disk copy of the key"; the
  "nothing to clean up" and "holds no secret at all" sentences are gone, replaced by "the run
  directory is not secret-free … delete `{checkout_root}.run/`, or at least its `vibe/` session
  logs". SKILL has the equivalent scoping; the `docker inspect`, `/proc/self/environ` and
  "Do not describe the key as unreadable inside the container" sentences are untouched. The
  claims are true of the code: no script writes the key anywhere (`launch_container.py:220` only
  sets `os.environ`; the argv is `"--env", "MISTRAL_API_KEY"` at :547-548; the generator never
  reads it), the only run-directory mount is `run_dir/vibe` (:303), and the e2e dump redacts the
  value (`test-e2e-autonomous-pdd.sh:202`, `MISTRAL_API_KEY=<set>`), so `~/.mistral_key` really is
  the only on-disk copy.
- **Guards**: the loop now also forbids `export MISTRAL_API_KEY` (:2099-2100) and the narrowed
  `is not ignored there|does not ignore it` plus `move the checkout outside any` (:2104-2107);
  the two honesty guards (:2123, :2125) and three negative guards (:2127-2131) run over SKILL.md
  and README.md. All are real: the deleted README text contained "is not ignored there" and
  "move the checkout outside any work tree", the deleted SKILL text contained "does not ignore it",
  and the docs currently contain none of the banned strings (grep and suite confirm). The narrowed
  work-tree guard no longer bans "git work tree", which is right now that a checkout inside another
  work tree is supported; the rebuttal's reason for not banning `.gitignore` is true
  (`SKILL.md:127` legitimately mentions it).
- **Record**: the plan's round-1 section and the summary entry describe the fix accurately except
  for one overstatement (finding 1 below). `summary.md:390` onward correctly says only repo-level
  files remain for Step 5, which matches `AGENTS.md:109` / `tests/README.md:51`.
- **Suite and gates**: `/workspace/tests/run.sh` → `test-autonomous-pdd.sh: 767 tests, 0
  failures` (753 before; +14 as the notes say), `test-install.sh` 54/42 all `rc=127` from the
  absent `make`; `validate-skill.py` → 0 errors / 0 warnings; `SKILL.md` 374 lines (< 500).

## Must fix

None.

## Should fix

1. The SOP's cleanup instruction does not name the directory, and the plan/summary say it does
   (`skills/autonomous-pdd/SKILL.md:245-247` vs `implementation/plan.md:595-596` and
   `summary.md:405-406`).
   - What is wrong: README tells the operator to "delete `{checkout_root}.run/`, or at least its
     `vibe/` session logs" (`README.md:221-223`); SKILL says "before you share or archive a run,
     delete it (or at least its `vibe/` session logs)" (`SKILL.md:246-247`). "it" follows "a run"
     two words earlier, while the previous sentence's "it" was the key file ("rotating it is an
     edit of that file"), so the one destructive instruction in the section is the ambiguous one.
     The plan and summary nevertheless state that "both documents now say to delete
     `{checkout_root}.run/`", which is not true of SKILL.md.
   - Why it matters: SKILL.md is the text an agent relays to the operator; an ambiguous "delete
     it" in the run-directory cleanup guidance can be read as the key file or the run, and the
     record now claims precision the SOP does not have.
   - Fix: in SKILL.md replace "delete it (or at least its `vibe/` session logs)" with "delete
     `{checkout_root}.run/` (or at least its `vibe/` session logs)", exactly as README does. The
     `before you share or archive` guard stays satisfied and the plan/summary sentence becomes
     true.

## Nice to have

2. The two new positive guards pin sentence wording rather than the claim
   (`tests/skills/autonomous-pdd/test-autonomous-pdd.sh:2123`, `:2125`). "only intentional
   on-disk copy" and "before you share or archive" would fail on a legitimate reword such as
   "the sole intentional copy on disk" or "before sharing or archiving a run", with no regression
   behind it. Relax to `intentional on-disk copy` and `before (you share|sharing)`, or pin the
   action (`delete .*run/`) so a future honest edit does not have to touch the test.
3. The comment above the narrowed work-tree guard is stale (`test-autonomous-pdd.sh:2101-2102`).
   It says "the phrase itself is what must not return", but the guard no longer bans "git work
   tree" — it bans the two refusal wordings. Reword to something like "the refusal wording is
   gone; the phrase 'git work tree' itself is allowed, because a checkout inside another work tree
   is now supported", so a later editor does not widen the guard back.

The round-1 defect is fixed: both documents now say the run directory is not secret-free, give the
delete action, and the guards would fail if the old absolute wording came back. The suite is green
and the remaining items are wording and test-maintenance cleanups.

Verdict: Ship
