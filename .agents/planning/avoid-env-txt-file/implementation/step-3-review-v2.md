# Step 3 review — round 2: advanced (late) review of the generator's env.txt deletion

Reviewed change: commit 8a65299 ("PDD implementation step 3") — the deletion of
`write_env_file`, `write_private_file`, `check_env_placement` and the private
`run_git` (plus `import subprocess`) from
`skills/autonomous-pdd/scripts/gen_container_config.py`, the new
warn-and-continue `remove_stale_env_file()` (:191-216, called at :323 before
the first write), the rewritten generator groups of
`tests/skills/autonomous-pdd/test-autonomous-pdd.sh` (layout :758-796,
"the generator never touches the key" :1046-1091, "a wrapper git work tree is
not special" :1093-1136) and the e2e bookkeeping
(`test-e2e-autonomous-pdd.sh`). Round 1 (72c3539) added only its review file.

## Summary of what I verified, and how

- Read the plan's Step 3 section and Implementation notes, the design's
  R3/R6/R7/R9, Data Models, Error Handling and Testing Strategy, round 1, the
  two commits' file lists, the **whole** `gen_container_config.py` (not only
  the diff), the three rewritten groups, and the e2e diff end to end.
- **Deletion completeness inside the script:** no `write_env_file`,
  `write_private_file`, `check_env_placement`, private `run_git`,
  `import subprocess`, `os.environ`, `os.open` or key-related message
  remains; the surviving imports (`os`, `re`, `json`, `Callable`,
  `NoReturn`) all have live users (ruff and mypy confirm); the module
  docstring (:11-16) states the generator never reads `MISTRAL_API_KEY` and
  writes no key file, and keeps exactly one truthful `env.txt` sentence
  documenting the new removal (round-1 finding 2 is about the plan text, not
  the docstring — the docstring is right). The old false "launch_container.py
  will refuse to start the container" warning is gone with the writer, which
  also closes the round-2 step-2 leftover.
- **Nothing else depended on the deleted code:** no script imports
  `gen_container_config` (only `lib.sh` path wiring and the launcher's
  hint messages name it); every script that needs git has its own
  `run_git` (`launch_container.py:123`, `scaffold_pdd.py:35`,
  `create_project.py:48`); `setup.py` only mentions the generator in a
  docstring; the golden fixtures contain only `agents/`, `config.toml` and
  `manager-prompt.md` (no `env.txt`, no `params.json`), so nothing golden
  moved; `SKILL.md`/`README.md`/`AGENTS.md` still describe the old
  `env.txt`/wrapper-guard flow — that is Step 4's and Step 5's assigned
  scope, the doc-guard assertions still match the current documents, and no
  code depends on those claims; the launcher is fully independent of the
  generator's writer. The wrapper-work-tree exit 2 is gone entirely, matching
  the design's Error Handling ("it now exits 0 inside wrapper work trees").
- **Proved the run directory can no longer hold the key**, by driving both
  the shipped generator and the pre-step-3 generator (extracted from
  1d36590 into `.local/advanced-review-s3`, with a symlinked harness so the
  template layout resolves) side by side with identical arguments and
  `MISTRAL_API_KEY` exported: the old one writes `env.txt` containing the
  key, the new one writes nothing — and `params.json` is **byte-identical**
  (174 B in the probe), the whole `vibe/` subtree is byte-identical (7
  files), and the stdout env-var table is byte-identical, so the drift
  guard and the golden group hold. With a planted stale `env.txt`
  (a second, different marker value) the new generator exits 0, removes the
  file with the prefixed `gen_container_config.py: removed stale …; the API
  key now comes from ~/.mistral_key only` note, leaves exactly
  `params.json` and `vibe/` (dotfiles included in the check), writes
  `params.json` byte-for-byte as `json.dumps(indent=2, sort_keys=True)` plus
  a newline, and a full marker scan finds **neither** value in any file,
  stdout line or stderr line. A directory in place of the file only warns
  (`warning: cannot remove the stale … [Errno 21] Is a directory …`) and
  still writes `params.json`; a *dangling* `env.txt` symlink is unlinked too
  (the try/`unlink` shape has no `exists()` guard — a better shape than the
  launcher's Step-2 block, which leaves dangling links). 23 checks, all
  pass; the probes are fully hermetic (fixture trees under the gitignored
  `.local/`, no network, `git status` clean).
- **Removal-before-writes holds and is pinned only by code order:** with the
  generated files made read-only, a regeneration dies at the first write
  (exit 3, `failed to write …`) *after* already removing the planted
  `env.txt` — the notes' "no copy of the key survives a regeneration that
  fails later" claim is true (probe-verified). See finding 5 for the
  missing pin.
- **Mutation-checked the rewritten assertions** with four mutated generator
  copies under `.local` (tracked files untouched), each driven with the
  suite's exact fixture input and scored against the suite's own assertions:
  a regained writer (writing `env.txt` from `os.environ` at the end of
  `main`) turns the layout, "never touches the key" and wrapper cases RED
  (missing-file, key-value-scan *and* the exact-entry assertions all fail);
  losing `remove_stale_env_file` turns the stale case RED on all four
  assertions; making the unlink failure fatal (exit 3 instead of warn)
  turns the unremovable case RED. 5 of 6 evaluations red; the one green is
  finding 5 below. The first run of this probe had the mutants in a
  directory without the `harness/` layout, so every mutant died at the
  template check — those vacuous results were discarded and re-run with a
  symlinked harness; the numbers above are from the fixed probe.
- **Exact-entry assertion, brittleness:** `ls -A` at
  `test-autonomous-pdd.sh:794-796` pins the design's Data Models layout
  ("only `vibe/` (mounted) and `params.json` (host-only)") and includes
  dotfiles, so any stray file — including a hidden one — fails it; the
  writer-regained mutant demonstrated it firing. It is not brittle for the
  remaining plan: **Step 4 edits documents only and Step 5 edits repo-truth
  documents and runs gates — neither adds any run-directory file** — and a
  future design change that legitimately adds one must update the design
  and this assertion together, which is the pin working, not brittleness.
  The per-path `assert_missing` checks and the recursive key scans remain
  the named-path pins; `ls -A` is the backstop for paths nobody thought of.
- Re-ran the hermetic suite: `test-autonomous-pdd.sh: 723 tests, 0 failures`
  (708 before this step); the other hermetic suites green;
  `test-install.sh` fails only for the absent `make` (42 × rc=127,
  pre-existing). Gates re-run (uv cache under `.local/uv-cache`):
  `ruff check`, `ruff format --check`, `mypy --python-version 3.11` clean.
- Read the e2e edit for coherence (it cannot run here): `cleanup()` no longer
  references `E2E_RUN` at all, `E2E_RUN` is assigned at :75 before its two
  uses (:159, :175), so `set -u` is safe; with the writer gone, the two
  `assert_missing "$E2E_RUN/env.txt"` checks are the plain contract rather
  than a race with the generator.

## Must fix

None. The deletion is complete and nothing outside the script depended on
it; the run directory provably cannot hold the key; every byte the design
promises to keep (`params.json`, `vibe/`, the stdout table) is byte-identical
to the pre-step-3 output; and every rewritten assertion fails on the
regression it names.

## Should fix

None.

## Nice to have

1. (Round 1, finding 1 — still open, re-verified, **not** a must-fix: it is
   planning-record wording, Manager-owned, with no code or test impact.)
   `implementation/plan.md:466-467` and `summary.md:346-347` say the
   launcher's Step-2 removal "remains the only `env.txt` code in the
   repository"; since this step the generator owns `remove_stale_env_file`
   (`gen_container_config.py:191-216`). The sentence is false now, and
   Steps 4/5 build on this record — someone could delete the new guard or
   write a contradicting repo-truth sentence. Fix: reword to "the only code
   that still mentions `env.txt` is the two stale-file removals (generator
   and launcher), both warn-and-continue".
2. (Round 1, finding 2 — still open, not a must-fix: the docstring itself is
   truthful and helpful.) `implementation/plan.md:349-350` instructs "module
   docstring no longer mentions `env.txt`", but the docstring at
   `gen_container_config.py:14-16` deliberately keeps one sentence about the
   stale-file removal, and the Implementation notes do not record that
   deviation. Keeping the sentence is the better choice (it documents the
   new behaviour); what is missing is one line in the notes. Fix: record the
   deviation, as Step 2's notes did for its own.
3. (Round 1, finding 3 — confirmed by reading and by the writer-regained
   mutant, not a must-fix: the same group's real pins are non-vacuous.)
   `tests/skills/autonomous-pdd/test-autonomous-pdd.sh:1134-1136` asserts
   `fixture-key` appears nowhere under `$GC_WRAPPER_RUN`, but the run it
   checks (:1130-1133) exports no `MISTRAL_API_KEY`, so no code path could
   place that string there — the assertion cannot fail for its stated
   reason. The group's real value pins are :1112-1114 (exports
   `fixture-key-123`, catches the writer-regained mutant) and :1125 (the
   planted file is removed). Fix: export `fixture-key-123` in that run and
   scan for it, or assert the planted `stale` value is gone.
4. (Round 1, finding 4 — still open, not a must-fix: all callers pass
   existing directories, and a missing directory would also fail sibling
   assertions such as `params.json` exists and the `ls -A` check.)
   `tests/skills/autonomous-pdd/test-autonomous-pdd.sh:751`:
   `assert_no_key_under` runs `grep -rlF … 2>/dev/null`, so a missing or
   unreadable directory yields a silent pass. Fix: `[[ -d "$dir" ]] || fail
   "$desc (missing $dir)"` before the grep, or drop the redirect.
5. (New, found by mutation: the one thing the suite does not pin.)
   The removal-before-writes ordering is unpinned.
   (`skills/autonomous-pdd/scripts/gen_container_config.py:321-323`)
   - **What this is:** `remove_stale_env_file(run_dir)` runs after the
     `mkdir`s and before the first `write_text`, so a regeneration that
     fails later still removes a planted stale file (probe-verified: with
     the generated files read-only the regen exits 3 at the first write and
     the stale file is already gone). No suite case pins that order: a
     mutant with the removal moved after all writes (MG4) passes every
     rewritten assertion on successful regens — 5 of my 6 mutation
     evaluations were red, this one stayed green.
   - **Problem:** a refactor that reorders `main()` keeps the suite green
     while a failed regeneration leaves a pre-existing stale `env.txt`
     beside the checkout. The harm is small — the file predates the run, no
     new secret is created, and the next successful regeneration or launch
     removes it — which is why this is not a should-fix.
   - **Fix:** one case in the "never touches the key" group: plant
     `env.txt`, make the generated files read-only (`chmod 400` on the
     existing tree; the directory write bit is not enough because the files
     already exist), regenerate, and assert exit 3 *and*
     `assert_missing "$GC_NOKEY_RUN/env.txt"`.
   - **If we skip it:** the ordering stays correct but unprotected; a future
     reorder ships silently with a slightly wider cleanup window.

## Verdict

The four round-1 nice-to-haves are all correctly graded (none is a must-fix:
two are Manager-owned record wording, two are test hygiene whose real pins
exist elsewhere), the deletion is complete with no dependents, the
old-vs-new byte proof and the marker scans show the run directory can no
longer hold the key with nothing else changed, and 5 of 6 mutation checks
confirm the rewritten assertions fail on the regressions they name — the one
unpinned property is a low-harm ordering detail recorded above.

Verdict: Ship
