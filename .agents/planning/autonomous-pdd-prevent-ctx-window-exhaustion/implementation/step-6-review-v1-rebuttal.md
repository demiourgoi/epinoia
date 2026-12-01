# Step 6 review round 1 rebuttal

Rebuttal to `implementation/step-6-review-v1.md` (`Verdict: fix 1`). Both
findings were **accepted and fixed**; nothing is rejected. The fixes touched
these notes, the gitignored demo driver and its evidence — **no repository
file changed** in this round (`git status --porcelain` shows only project_dir
artifacts).

## Must fix 1 — the cited commit hash was unsupported and unreproducible

Accepted in full; the review is right on both counts.

- `git log -1 --format=%s` prints the subject only, so the old sentence
  (`… is `5ed3ae3 PDD project setup for feature/demo6` on a clean tree`)
  combined a hash that command cannot produce with a clean-tree claim no check
  recorded.
- The hash was the first full run's short hash; because `run_demo.py` deletes
  and re-clones the scratch checkout on every run, the setup commit gets a
  fresh hash each time (`fdab870` when the Reviewer looked, `edafdf4`,
  `32086b7` and others in subsequent runs). It could never be reproduced by
  the command the notes tell the final review to run, and it appeared in no
  evidence file.

Fixed at both ends, so the note is now backed by a check rather than by prose:

1. `run_demo.py` (gitignored scratch driver) now writes
   `evidence/setup-commit.txt` from `git log -1 --format='%h %s'` plus the
   result of `git status --porcelain`, rendering `(clean tree)` when the tree
   is clean and the raw status otherwise. It also asserts two things it did
   not assert before: the HEAD subject equals the printed commit message
   (`the printed setup commit is committed`) and the post-commit tree is clean
   (`the checkout tree is clean after the setup commit`). The report therefore
   grew 82 → 87 checks (two new checks plus the two splits from finding 2).
2. The plan's scaffold bullet now reads: the driver asserts the HEAD subject
   equals the printed message, `evidence/setup-commit.txt` records
   `<short-hash> PDD project setup for feature/demo6` — **the short hash is
   run-specific**, because the driver re-clones on every run — followed by
   `(clean tree)`, the checked `git status --porcelain` result.

The current drift-free citation is `evidence/setup-commit.txt`, whose stable
content is the subject `PDD project setup for feature/demo6` and the
`(clean tree)` line; the hash prefix changes on every driver run and is
labelled as such.

## Optional 2 — two manager checks passed on text outside the place their names claim

Accepted and fixed rather than justified: the finding is small, the fix makes
the demo report say what it actually proves, and the review's own concrete
failing cases are exactly the mutations a future template edit could cause.

`run_demo.py`'s manager loop now pins the facts the way the hermetic suite does
(line-bound, role-pinned) instead of searching the whole file:

- `applies the Reviewer limit in the retirement rule` —
  `"<n> review round(s) for each reviewer"` in both manager files. The bare
  `2 review round(s)` also matched the `Respawn limits:` bullet, which is why
  the old check could pass with the limits dropped from rule 3.
- `applies the Coder limit in the retirement rule` —
  `"<n> coding round(s) for `pdd-coder`"` in both files.
- `phase-6 rule re-reads the latest design` —
  `[Rr]e-read the latest `design/detailed-design.md` and` (regex, as in the
  suite).
- `phase-6 rule re-reads the plan from disk before the PR summary` —
  `` `implementation/plan.md` from disk before writing `## PR summary` ``.
  The old check matched any `from disk`, which occurs in several unrelated
  sentences of both files.

The two notes sentences that repeated the stronger wording were narrowed to
name these patterns, so the notes no longer claim a placement the checks do
not test.

**Negative control (the review's concrete failing cases).** A new scratch
script, `.local/step6-demo/negative_control.py`, mutates only the *rendered*
scratch files (never a template), re-runs the checks in the driver's
`STEP6_CHECK_ONLY=1` mode, and restores the originals:

- the reviewer limit replaced inside the prompt's retirement rule, while the
  `Respawn limits:` bullet keeps `2 review round(s)`;
- `from disk` dropped from the prompt's `implementation/plan.md … before
  writing ## PR summary` sentence, while three unrelated `from disk` sentences
  remain;
- `re-read the latest `design/detailed-design.md`` reworded to `consult the
  latest …` in the agent file.

Result (`evidence/mutation-report.txt`): exactly those three checks fail and
nothing else — `60 checks, 3 failures` — and the full run afterwards is
`87 checks, 0 failures`. Under the pre-fix checks all three mutations would
have left the report at 0 failures, which is the finding's point.

## Re-verification performed for this round

- `python3 .local/step6-demo/run_demo.py` → `87 checks, 0 failures` (re-run
  three times, identical; the last full run rewrote the evidence cited here);
  `evidence/setup-commit.txt` now holds the `%h %s` line plus `(clean tree)`.
- `python3 .local/step6-demo/verify_notes.py` — a mechanical cross-check of
  every hash, count and quoted line in the Step 6 notes against the evidence
  files (85 claims: the two `summary.md` lines, both `params.json` keys and its
  byte-equality with the run directory, both env-table rows with their meaning
  text, both `-e` flags, the six rendered files' two limit sentences plus the
  handover list and its nine items, the seven rule names, the log-line format,
  `## Respawn log`, the retirement-rule wording, both re-read halves, the
  protocol heading in the prompt only, the byte-identical mermaid blocks and
  their four respawn points, the exact drift message and the
  `image inspect`-only drift log, and the 87/0 and 60/3 report totals) →
  `85 claims, 0 failures`.
- Gates, all unchanged because no repository file changed: `tests/run.sh` → 4
  of 5 suites green (`test-autonomous-pdd.sh` 836/0, `test-validate-skill.sh`
  31/0, `test-compute-diff.sh` 33/0, `test-run-review.sh` 87/0), with
  `tests/test-install.sh` still 42/54 on the recorded missing `make`; `ruff
  check` clean; `ruff format --check` "10 files already formatted"; `mypy
  --python-version 3.11` clean; `validate-skill.py skills/autonomous-pdd`
  exit 0 (0/0); `reuse lint` (via `--from 'reuse[charset-normalizer]'`)
  290/290 files, REUSE 3.3, compliant (288/288 before this round's review and
  rebuttal files existed). Every gate verdict is captured in
  `evidence/gates.txt`.

## Not fixed, on purpose

- The review's "Not checked" list (gate numbers, the clean-tree state, Docker
  and `MISTRAL_API_KEY` availability) is now covered except for the live
  environment: the gate numbers above were re-run in this round, and the
  clean-tree state is now an asserted, recorded check. No live container run
  is possible here (no Docker daemon; corrected in step 6 review round 3 — the
  session does carry the harness API key), so `--e2e` still did not
  run and no live result is claimed.
- The `--e2e` limitation itself stands as recorded; it is the design reviews'
  standing caveat, not a defect of this step.
