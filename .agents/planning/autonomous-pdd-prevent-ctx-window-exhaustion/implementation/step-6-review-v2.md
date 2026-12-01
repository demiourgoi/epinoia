# Step 6 review (round 2): end-to-end wiring demo with the real scripts

**Reviewed change:** implementation step 6 (`06eb41f`, "PDD implementation step
6") plus its round-1 fix (`3e3ebc7`, "PDD code review step 6 round 1").
`git show --stat 3e3ebc7` is four project_dir files —
`implementation/plan.md`, `summary.md`, `step-6-review-v1.md`,
`step-6-review-v1-rebuttal.md` — and no script, template, test, fixture or doc,
so "no repository change" holds for the step and for the fix. The deliverable
is the Step 6 Implementation notes; the evidence is the gitignored
`/workspace/.local/step6-demo/` tree. The demo is one-shot host scripts in a
scratch tree (one person, no concurrency), so I judged it at that load.

**What this change does:** It records that the whole feature was driven end to
end once with the real scripts — the two new parameters through
`scaffold_pdd.py`, `gen_container_config.py` and `launch_container.py` into the
six rendered Vibe files and both manager files' respawn protocol, plus the
launcher's drift refusal — using the non-default pair `4`/`2` and a stub
`docker`. The round-1 fix drops the unsupported commit hash for a recorded,
asserted `%h %s` plus clean-tree line, and replaces the two whole-file manager
searches with four line-bound checks and a negative control.

## Round-1 fix: what I re-checked, and what matched

- **The old hash problem is gone at both ends.** `evidence/setup-commit.txt` is
  `32086b7 PDD project setup for feature/demo6` followed by `(clean tree)`; the
  scratch checkout's own HEAD is that same commit and its tree is clean
  (`git --git-dir=… log/status`). The driver writes the file from
  `git log -1 --format='%h %s'` and `git status --porcelain` and asserts both
  (report lines 7-8). No literal hash appears anywhere in the Step 6 notes
  (`rg '\b[0-9a-f]{7,40}\b' plan.md` finds none), so "No other hash appears in
  these notes" is true and the run-specific value is marked as such.
- **The narrowed manager claims describe real rendered text, once each, in the
  rule they name.** `manager-prompt.md:147-149` is C5 rule 3 with
  "2 review round(s) for each reviewer config, 4 coding round(s) for
  `pdd-coder`"; `:296-297` is the closing summary with both re-read halves;
  `agents/pdd-manager.toml:262-265` and `:389-390` carry the same. `rg` for each
  of the four patterns returns exactly one hit per file, so a template that
  drops a half fails its own check even without the control, and the old
  over-match is gone (the `Respawn limits:` bullet at prompt 42-44 matches
  neither new pattern).
- **The negative control is real and matches its evidence.**
  `evidence/mutation-report.txt` has 57 PASS lines and exactly the three named
  FAILs, footer `60 checks, 3 failures`; 60 is right because the driver's
  `STEP6_CHECK_ONLY` path runs only `rendered_content()` + `managers()`
  (24 + 36). The three mutations cover each class of narrowed claim (one
  retirement-limit check in the prompt, one re-read half per file), the
  originals are restored in a `finally`, and `report.txt` (87/0) is newer than
  the mutation report. Under the patterns round 1 quotes, all three mutations
  would have passed, so the demonstration is meaningful.
- **The 87 is the current driver's own inventory.** I counted the check sites:
  27 outside the two content loops, 24 rendered-content, 36 manager = 87, and
  every report line names a check string the driver still contains. The
  `reuse lint` 290/290 grows by exactly the two `.agents/planning/...` files the
  note names (the `REUSE.toml:17` glob covers them), and every gate number
  quoted matches `evidence/gates.txt`, including `1 of 5 suite(s) FAILED` and
  the 42/54 install suite.
- **`verify_notes.py` passes as claimed.** I re-ran it (read-only):
  `85 claims, 0 failures`. It has 85 `claim()` sites, so it is honest about
  what it checks.
- **The standing limitation is stated without overstating.** It names the stub
  container, the real flag `tests/run.sh --e2e-only` (`tests/run.sh:24-27`),
  says no live result is claimed, and bounds the proof to the `docker run` argv
  plus `params.json`/env table rather than `docker inspect`. That is the same
  boundary the design's Testing Strategy draws (live respawn proof lives in the
  e2e suite).

## Findings

1. **The new "82 → 87" count history does not add up, and the verifier does not
   cover it** (`implementation/plan.md:1044-1046`, `:1172-1174`, `:1196`)
   - **What this is:** The notes now say `evidence/report.txt` is "87 checks,
     0 failures; 82 at the step's first commit", and the round-1 bullet explains
     the growth: "the report grew 82 → 87 with the two new checks plus the two
     splits in the bullet below". The same bullet then says `verify_notes.py`
     "asserts every hash, count and quoted line above".
   - **Problem:** The named additions do not total +5. The two commit checks are
     +2, and "the two splits" are the two whole-file manager checks per file
     (quoted in `step-6-review-v1.md`) becoming four line-bound checks per file,
     i.e. +4 — so 82 + 6 = 88; reading "the two splits" as +2 gives 86. Neither
     is 87, and working backwards from the current driver (87 minus those six)
     gives 81, not 82, so part of the change is unnamed as well. The cited file
     also no longer holds 82: `evidence/report.txt` is the last full run and says
     87; the 82 survives only in the committed round-1 plan
     (`git show 06eb41f:…plan.md:1044`) and in `step-6-review-v1.md`.
     `verify_notes.py` asserts neither the 82 nor the "three times" below, so
     "every count" is broader than its 85 claims.
   - **Fix:** State only what the evidence holds — "87 checks, 0 failures
     (`evidence/report.txt`)" — and name the additions without the arithmetic
     ("the two new commit checks and the four line-bound manager checks that
     replace two whole-file checks per file"), citing `step-6-review-v1.md` for
     the old 82 if the baseline is kept. Narrow the `verify_notes.py` sentence
     to "every quoted line and the current report totals", or add the missing
     claims. Same edit in `summary.md:814` if the baseline is dropped.
   - **If we skip it:** The step's stated discipline is that every count traces
     to captured evidence; the history line defeats it, and the next reviewer
     has to redo this arithmetic to find out which number is wrong.
   - **Concrete failing case:** `rg -c '^PASS'
     .local/step6-demo/evidence/report.txt` = 87, not 82; and 82 + 2 + 4 = 88
     while the same file says 87, so the bullet cannot be reconciled with either
     artifact.

2. **"Reproduce this evidence with the single driver command" does not hold for
   two of the evidence files the notes cite** (`implementation/plan.md:1152-1155`,
   `:1211-1212`)
   - **What this is:** Implications says "the final review can reproduce this
     evidence with the single driver command above"; the gates bullet says "the
     driver re-run three times at 87/0 (the last full run rewrote the evidence
     this section cites)".
   - **Problem:** `run_demo.py` writes `report.txt`, `setup-commit.txt` and the
     captured script outputs only. `evidence/mutation-report.txt` is written by
     `negative_control.py` (via `STEP6_REPORT`) and `evidence/gates.txt` by
     `capture_gates.py`; neither is called by the driver, so one driver command
     leaves both untouched. The same run also gives `setup-commit.txt` a new
     hash (run-specific by the notes' own words), so "rewrote the evidence this
     section cites" is true only for the driver's own outputs. "three times" is a
     run count no artifact holds — only one report exists.
   - **Fix:** Name the four commands the notes actually use (`run_demo.py`,
     `negative_control.py`, `capture_gates.py`, `verify_notes.py`) in one line,
     and drop "three times" or record it.
   - **If we skip it:** A final reviewer following the notes regenerates part of
     the evidence, sees `mutation-report.txt` and `gates.txt` unchanged, and
     cannot tell whether they are stale or simply not reproduced — the one
     question the notes exist to answer.
   - **Concrete failing case:** Run only
     `python3 .local/step6-demo/run_demo.py`; `mutation-report.txt` and
     `gates.txt` keep their old timestamps and `setup-commit.txt` gets a new
     hash, while the notes said that one command reproduces "this evidence".

3. **OPTIONAL — the negative control's second mutation has no guard that it
   applied** (`.local/step6-demo/negative_control.py:36-41`)
   - **What this is:** Mutations 1 and 3 assert `mutated != original`; the
     phase-6 plan mutation between them does not.
   - **Problem:** If a template edit rewords "`implementation/plan.md` from disk
     before writing `## PR summary`", the `str.replace` silently does nothing,
     the control reports two failures instead of three, and the recorded claim
     "exactly those three checks failed" can no longer be reproduced — with no
     error saying the mutation did not apply.
   - **Fix:** Add the same one-line assert after that `replace`, as the other two
     mutations have.
   - **If we skip it:** The control can quietly weaken while still exiting
     without an error. The captured `mutation-report.txt` is unaffected, which is
     why this is optional.
   - **Concrete failing case:** Reword the template sentence to
     "`implementation/plan.md` from disk when writing `## PR summary`", re-run
     the control, and it prints "failures: 2" with no assertion failure.

Not checked: I did not re-run `run_demo.py`, `negative_control.py` or the gate
recipes — a full driver run rewrites the whole evidence set and this review may
write only its own file — so I verified the current evidence against the
surviving scratch tree instead and re-ran only the read-only
`verify_notes.py` (85/0).

Verdict: fix 1 and 2
