# Final review — round 1: the whole `avoid-env-txt-file` branch

**Verdict up front: the branch is ready to merge.** It does exactly what the
rough idea asked, all ten design requirements are delivered in code and
pinned by tests, the key provably never reaches the docker argv or any
generated file, the documents tell the truth about the residual exposure, and
the only red gate (`reuse lint`) is red on the base branch too. Nothing below
is a merge blocker; the four should-fixes are wording and test-pin gaps a
maintainer can fix in follow-ups, and a human merging this branch owes it
exactly one thing this container cannot provide: a live
`tests/run.sh --e2e-only` run.

## What I verified, and how

- **The rough idea against the delivery.** The idea's three bullets are the
  shipped behaviour verbatim: read the raw key from `~/.mistral_key` created
  with 600 permissions (`load_mistral_api_key()`,
  `launch_container.py:164-221`), set `os.environ["MISTRAL_API_KEY"]` for the
  script so `subprocess.run` inherits it (:220), and pass
  `"--env", "MISTRAL_API_KEY"` as two argv tokens with no value (:547-548).
  The motivating risk it names — the key file sitting beside the agents — is
  gone: the generator no longer writes it, both scripts unlink a stale one,
  and no code path writes the key anywhere (proven by full-tree marker scans
  in my step-2/3 probes). Nothing unrequested crept in: the validation
  matrix, the stale cleanup, the doc/guard work and the two REUSE globs are
  all design-reviewed decisions or repo conventions (AGENTS.md convention 9
  requires annotating the planning files this run commits).
- **R1-R10 one by one** (each re-checked against code and tests this run):
  R1 key source exclusively from `Path.home()/.mistral_key`, ambient variable
  neither required nor consulted — tested by the ambient group and proven by
  mutation (an ambient-wins mutant turns the suite red). R2 validation order
  exists → regular → mode exactly 0600 before reading → UTF-8 readable →
  non-empty (one BOM stripped) → single line → no NUL → not a `KEY=VALUE`
  paste, all `die(3)` — the K1-K7 group plus decode/NUL cases; my step-1
  mutation battery (validation-disabled, mode-removed, BOM-kept,
  NUL-removed, read-guard-narrowed, exit-2) went red on every case. R3 the
  generator never reads or writes the key; `write_env_file`,
  `write_private_file`, `check_env_placement`, the private `run_git` and the
  wrapper-work-tree exit 2 are gone — exit 0 in wrapper work trees is
  asserted, and my step-3 old-vs-new probe proved `params.json`, the whole
  `vibe/` subtree and the stdout table byte-identical. R4 name-only
  passthrough — the argv assertions plus the stub's env-dump hook proved the
  docker client inherits the *file's* key while a planted `env.txt` held a
  different value. R5 exit classes 0/2/3 with the `MISTRAL_API_KEY is not
  set` substring and the chmod remedy kept — verified message-by-message
  against every failure I could construct (one corner escapes, finding 4).
  R6 backwards compatibility — old run directories keep passing the drift
  guard (params byte-identity probed), a stale `env.txt` is removed on launch
  and on regeneration before anything is written, and an unremovable leftover
  only warns (probed with a directory, a symlink and a failed regen).
  R7 no code path writes the key to disk — marker scans after successful,
  failed and key-failure launches found zero key-value occurrences in any
  file, log or dump the code produces; `~/.mistral_key` is the only
  intentional on-disk copy. R8 the residual is stated, not hidden —
  `docker inspect .Config.Env`, `/proc/self/environ` and Vibe's DEBUG logs
  appear in SKILL.md, README.md, AGENTS.md:109 and `review_notes.md:36`, the
  e2e dump is redacted to `MISTRAL_API_KEY=<set>`, and the docs never call
  the key unreadable inside the container. R9 every launcher fixture HOME
  carries a mode-600 key, failure fixtures use a keyless home, the argv and
  key-value-absence assertions exist, the stale cases exist, the generator
  groups exist, and the e2e prerequisite checks the operator's real
  `~/.mistral_key` (through symlinks, `stat -Lc`) and links it into the
  fixture home without copying key bytes. R10 all named documents were
  rewritten and are guarded. **Nothing was quietly dropped**; the only
  places where the code is ahead of the design text are recorded open items
  (finding 5), not silent deviations.
- **Tests honest.** `tests/run.sh` → `test-autonomous-pdd.sh: 767 tests, 0
  failures` (plus 31/33/87 in the other hermetic suites;
  `test-install.sh` fails only for the absent `make`), all hermetic — the
  suite passes in a container with no docker daemon and no network, using
  stub `docker`, fixture HOMEs and local git fixtures. Across my rounds I
  mutation-checked the important new assertions with throwaway probes under
  the gitignored `.local/`: 20 evaluations in step 1 (13 red, the two greens
  being the known gaps), 11 in step 2 (10 red, one expected), 6 in step 3
  (5 red, one expected). No assertion was deleted or weakened at any step —
  I diffed each round and the claims held. What remains only true by
  inspection: the **live e2e suite** (Docker, a real key, model tokens —
  verified by reading in rounds 2-3, never executed here; the plan already
  schedules it), and the known unpinned properties listed in findings 3 and
  7.
- **Prior reviews and rebuttals judged on their merits.** The two
  must-fixes of the basic loop were genuinely fixed and re-verified by me:
  the step-1 decode/NUL traceback (fixed with a widened read guard and a NUL
  check; my mutants for both regressions turn the suite red) and the step-2
  e2e key copy (replaced by a symlink; no key bytes under `$REPO_ROOT`, and
  the symlink-following property is pinned hermetically — a
  refuse-symlinks mutant goes red). The step-4 round-1 must-fix (the
  absolute "nothing to clean up / no secret at all" doc claims) is genuinely
  closed in the user-facing documents and pinned by honesty guards. Where a
  shipped verdict was optimistic, my rounds caught it and the items are
  consolidated below; nothing a prior round claimed as fixed turned out
  unfixed.
- **The tree swept one final time** (`git grep` for `env.txt`,
  `~/.mistral.env`, `--env-file`, `MISTRAL_API_KEY`): AGENTS.md,
  tests/README.md, SKILL.md, README.md and references.md contain **zero**
  hits; the only `env.txt` mentions in current-truth surfaces are the eight
  sentences that document the reviewed stale-file removal (both scripts'
  docstrings and code, `data_models.md:137`, `interfaces.md:42`) — true
  statements. `skills/mistral-vibe-cli/SKILL.md:280-282` is Vibe CLI's own
  key-resolution troubleshooting, accurate and untouched. The remaining
  old-flow prose lives in historical PDD records (the prior run's
  `.agents/planning/autonomous-pdd/**` design and this run's own rough idea
  and planning artifacts), which are records, not current truth.
- **PDD artifacts coherent.** `summary.md` walks every phase with its
  results, judgement calls and supersessions (the step-2 `install -m 600`
  bullet is explicitly superseded by the round-1 fix), the review/rebuttal
  chain is complete, and the open items are recorded rather than buried
  ("Open item for the Manager", "Open for the Manager"). Review budgets were
  respected (design 2/5, steps 3/5, 3/5, 2/5, 3/5, 2/5, final 1/3). A
  reviewer reading `summary.md` plus this file has the complete picture.
- Gates re-run for this review: hermetic suite as above;
  `validate-skill.py` 0 errors / 0 warnings; ruff/mypy clean (no Python
  changed since the step-5 verification); `uvx --from
  'reuse[charset-normalizer]' reuse lint` reports exactly one non-compliant
  file, the pre-existing foreign planning file from `2dbb978` (an ancestor
  commit, **not** on this branch — the branch's own 30 planning files are
  all covered by the new globs, which are minimal, sit in the right
  original-content annotation, and conflict with no in-file markers).

## Must fix

None. Nothing in the branch blocks a human merge: the hermetic suite is
green, the code is correct and safe on every input I could construct or
mutate, the documents are true, the one red gate predates the branch, and the
only unverifiable piece (the live e2e suite) is a prescribed operator run,
not a defect.

## Should fix

1. The code's own docstrings and one test comment still make the absolute
   run-directory claim that R7 excludes and that this run removed from every
   user-facing document.
   (`skills/autonomous-pdd/scripts/gen_container_config.py:11-14`,
   `skills/autonomous-pdd/scripts/launch_container.py:13-15`,
   `tests/skills/autonomous-pdd/test-autonomous-pdd.sh:1104`)
   - **What this is:** "the run directory holds no secret at all" / "the
     value never enters … the run directory" / "The run directory holds no
     secret" — carried from step-5 round 1, unfixed. The mounted `vibe/`
     subtree inside that directory is where Vibe's DEBUG logs may capture
     the request headers, which `review_notes.md:36` and `AGENTS.md:109`
     (both changed by this run) now state honestly.
   - **Why it matters:** the branch contradicts itself internally on a
     security claim; a maintainer reading only the scripts could archive a
     run directory the knowledge base says to treat as sensitive. Not a
     must-fix: maintainer-facing comments only — every operator-facing
     surface carries the scoped truth, and no behaviour or guard depends on
     them.
   - **Fix:** scope them exactly as Step 4 scoped the documents: "writes no
     key file", "passes the key by name and writes no key file; Vibe's
     DEBUG logs under the mounted `vibe/` home may capture the request
     headers", and "holds no key file" in the test comment.
2. SKILL.md's cleanup instruction says "delete it" without naming the run
   directory, and the planning records claim both documents name it.
   (`skills/autonomous-pdd/SKILL.md:246` vs `README.md:221-223`,
   `implementation/plan.md:596-597`, `summary.md:406`)
   - **What this is:** carried from step-4 round 2, unfixed. The one
     destructive instruction in the SOP is its most ambiguous sentence, and
     the records overstate SKILL.md's precision.
   - **Why it matters:** SKILL.md is the text the agent relays; the
     parenthetical ("or at least its `vibe/` session logs") largely saves
     it, so this is not a must-fix — but one word fixes it and makes the
     records true.
   - **Fix:** "delete `{checkout_root}.run/` (or at least its `vibe/`
     session logs)", as README already says.
3. Three pins are still missing from the test suite.
   (`tests/skills/autonomous-pdd/test-autonomous-pdd.sh:2083-2112` and the
   launcher groups)
   - **What this is:** (a) no guard asserts the single-raw-line rule that
     all three documents teach (`SKILL.md:60`, `README.md:242-243`,
     `references.md:22`) — a doc edit dropping it ships green, though the
     code still catches the bad key (K6/K7); (b) the `--env
     MISTRAL_API_KEY` passthrough is asserted only for SKILL.md and
     README.md (:2109-2112), not for references.md, which also states it;
     (c) the `launch_container.py:` stderr prefix is pinned by no
     assertion — a `die()` refactor that drops it passes all 767 tests
     (proven by mutation in my step-1 round 3; the one grep at :391 pins
     `create_project.py`'s message body, not the prefix).
   - **Why it matters:** these are the last promises of this change the
     suite cannot see; each is one assertion.
   - **Fix:** add `assert_file_grep 'single raw line|one line'` to the
     per-document loop, move the passthrough assertion into the loop, and
     add `assert_err_grep '^launch_container\.py: '` to one K case.
4. The launcher still crashes with a traceback and exit 1 when `HOME` is
   unset. (`skills/autonomous-pdd/scripts/launch_container.py:173`)
   - **What this is:** carried from step-1 round 3, unfixed:
     `path = Path.home() / KEY_FILE_NAME` raises
     `RuntimeError: Could not determine home directory` when `HOME` is
     unset with no usable passwd entry — reproduced under `.local/`: rc 1
     with a stack trace, no `launch_container.py:` message, before any
     docker call. The module docstring promises only 0/2/3.
   - **Why it matters:** it is the one input class outside the documented
     exit contract. Not a must-fix: it needs a deliberately broken
     environment, the pre-change launcher crashed in the same environment
     later, and nothing unsafe happens.
   - **Fix:** guard the resolution (`except RuntimeError: die(3,
     "MISTRAL_API_KEY is not set: HOME is not set; the launcher reads the
     raw key from $HOME/.mistral_key")`) plus one hermetic `env -u HOME`
     case.

## Nice to have

5. The design text is behind the shipped code in two recorded places.
   (`design/detailed-design.md:49-56`, `:251-254`, `:280-296` — no BOM/NUL
   rules; `:102-103`, `:373-374` — the `install -m 600` key copy the e2e
   suite no longer makes)
   - **What this is:** the loader strips one leading BOM and rejects NUL
     bytes, and the e2e suite links the key instead of copying it — neither
     rule is in the design, whose R9/Testing Strategy still prescribe the
     copy. Both are recorded as Manager-owned open items in `summary.md`.
   - **Why it matters:** the design is the contract future readers diff
     against; a one-paragraph touch-up closes the drift.
   - **Fix:** fold the BOM/NUL rules into R2, the Data Model content row and
     the K-matrix, and replace the two copy sentences with the symlink
     wording.
6. Three planning-record wordings are stale or missing a note.
   (`implementation/plan.md:466-467`, `summary.md:346-347`,
   `plan.md:349-350`, `plan.md:661-667`)
   - **What this is:** "the launcher's own stale-file removal (Step 2)
     remains the only `env.txt` code in the repository" is false since step
     3 (the generator owns `remove_stale_env_file`); the plan's "module
     docstring no longer mentions `env.txt`" guidance deviation is
     unrecorded; and the sweep note does not say that the old-flow prose
     under `.agents/planning/**` is historical record.
   - **Why it matters:** the record is what the next auditor greps; these
     sentences make an accurate change look sloppy.
   - **Fix:** reword the first, add one deviation line, add one
     "historical record, deliberately unchanged" sentence.
7. Test-suite hygiene leftovers, all verified, none load-bearing:
   the vacuous `fixture-key` check whose run exports no key
   (`test-autonomous-pdd.sh:1134-1136`), `assert_no_key_under`'s silent pass
   on a missing directory (:751), the stale stub comment "docker run --env
   FILE would forward it" (:1217), the stale comment above the narrowed
   work-tree guard (:2102-2103), the wording-brittle honesty guards
   (:2123, :2125, :2127 — `'holds no secret'` would block a legitimate
   "`params.json` holds no secret"), and the two unpinned orderings
   (removal-before-writes in the generator,
   `gen_container_config.py:321-323`, mutation-proven green in my step-3
   round; mode-before-read in the loader, distinguishable only by a
   wrong-mode *binary* key).
   **Fix:** one-line each; none blocks anything.
8. Edge behaviours still open, all probed: the launcher leaves a *dangling*
   `env.txt` symlink (the `exists()` guard at `launch_container.py:494`,
   unlike the generator's try/`unlink` shape, which removes dangling links);
   the e2e prerequisite checks existence/size/mode but not readability
   (`test-e2e-autonomous-pdd.sh:46-58` — a root-owned mode-600 key passes
   the prerequisite and fails later with a clean K4); SKILL.md's key-file
   troubleshooting entry says "the rest of the message says which" for six
   causes of which only missing/empty carry the heading substring
   (`SKILL.md:340-344`); and the "key is never a file inside the container"
   wording cousin sits next to the honest DEBUG caveat
   (`SKILL.md:236-237`, `README.md:211`), as does the compressed principle
   at `architecture.md:88`. **Fix:** adopt the generator's unlink shape,
   add an `[[ -r ]]` prerequisite line, reword the two sentences.
9. `uvx reuse lint` stays red on one pre-existing foreign file.
   (`.agents/planning/autonomous-pdd-prevent-ctx-window-exhaustion/rough-idea.md`,
   from `2dbb978` — not on this branch)
   - **What this is:** 279/280; the branch's own files are all covered by
     the two new, minimal, correctly-placed globs. The failure predates the
     branch, so merging neither causes nor worsens it.
   - **Why it matters:** the design's "gates must pass" is unmet only by
     this pre-existing file; the annotation block the step edited already
     covers the other two runs' planning trees, so one more entry follows
     the block's own precedent.
   - **Fix:** annotate that file (one line), or keep the waiver recorded in
     `plan.md`/`summary.md` and let the final gate note stand.

## Verdict

The rough idea is fully delivered, R1-R10 all hold in code and tests, the
key provably stays out of the argv and every generated artifact, the residual
exposure is stated honestly everywhere operators look, the hermetic suite and
gates are green (the one red gate predates the branch), and every finding
above is a carried, verified, non-blocking polish item — a human can merge
this branch and owes it only the live e2e run this container cannot provide.

Verdict: Ship
