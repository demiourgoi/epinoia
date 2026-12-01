# Step 6 review round 4 rebuttal

Rebuttal to `implementation/step-6-review-v4.md` (`Verdict: fix 1 and 2`). Both
findings were **accepted and fixed**. No repository file changed
(`git status --porcelain` shows only project_dir artifacts) and no review file
was edited.

## Must fix 1 — the evidence tree held the negative control's mutations

Accepted, and reproduced before touching anything: `cmp
evidence/manager-prompt.md checkout.run/vibe/manager-prompt.md` differed, `rg
'2 review round(s) for each reviewer' evidence/manager-prompt.md` found nothing,
and `rg 're-read the latest' evidence/pdd-manager.toml` likewise. The mechanism
is exactly the review's: `run_demo.py`'s `STEP6_CHECK_ONLY=1` path runs
`managers()`, which wrote both evidence copies from the mutated scratch files,
and `negative_control.py` restored only the scratch originals — so the round-3
sequence (driver then control) left the mutations as the last writers.

**Fixed at the cause, not by ordering the commands:**

- `run_demo.py` computes `CHECK_ONLY` once at import and `write_evidence()`
  returns early in that mode, so a check-only run copies nothing into
  `evidence/` and writes only `mutation-report.txt` (`PROVENANCE.md` is no
  longer rewritten either). `negative_control.py` therefore cannot put mutated
  bytes into the tree in any order.
- `negative_control.py` also snapshots the four evidence copies it could ever
  touch (`manager-prompt.md`, `pdd-manager.toml`, `mermaid-prompt.txt`,
  `mermaid-agent.txt`) and restores them in its `finally`, so even an older
  driver could not leave residue.
- `verify_notes.py` grew the guard the review asked for: it re-renders the six
  rendered files with the shipped `gen_container_config.py` into its own
  scratch copy of the checkout (`…/verify-checkout`, removed after the claims
  run), asserts the fresh render reproduces `checkout.run` for all six, and
  byte-compares `evidence/manager-prompt.md` and `evidence/pdd-manager.toml`
  against that render. It also claims the evidence tree holds exactly two
  rendered-file copies. The guard is proved armed, not assumed: with one
  evidence copy mutated by hand the verifier printed
  `FAIL  evidence/manager-prompt.md is the fresh render, byte for byte` and
  exited 1; with the copy restored it is green again.

**Order proof.** The final sequence ran driver → control → gate capture →
verifier, i.e. **the control before the verifier**, and afterwards `cmp` shows
both evidence copies byte-identical to `checkout.run`'s render and the verifier
reports them equal to the fresh render. The notes now record that order and
that it no longer matters.

## Must fix 2 — the provenance bullet counted six rendered files

Accepted, one phrase: the bullet now names "the two rendered manager files — the
only rendered files the driver copies; the other four are checked in the scratch
run dir, not copied", matching `PROVENANCE.md`'s row and the tree (that row was
already accurate, so only the bullet changed). The verifier pins both sides: one
claim that `evidence/` holds exactly two rendered-file copies, one that the
notes say "the two rendered manager files".

## Commands run after the fixes

1. `python3 .local/step6-demo/run_demo.py` → `87 checks, 0 failures`
   (`evidence/report.txt`).
2. `python3 .local/step6-demo/negative_control.py` → `60 checks, 3 failures`,
   exactly the three named FAILs, all mutation guards armed
   (`evidence/mutation-report.txt`).
3. `python3 .local/step6-demo/capture_gates.py` → unchanged verdicts: ruff
   check, `ruff format --check` and mypy clean on 10 files;
   `test-autonomous-pdd.sh` 836/0, validate-skill 31/0, compute-diff 33/0,
   run-review 87/0, `test-install.sh` 54/42 on the missing `make` (1 of 5
   suites); `validate-skill.py` 0 errors; REUSE 3.3 compliant with n / n files
   (`evidence/gates.txt`).
4. `python3 .local/step6-demo/verify_notes.py` → `0 failures` over the claim
   total recorded in `evidence/verify-report.txt` (121 at this run; it grows
   with new claims, so the notes do not pin it).
5. Guard-armed experiment and the `cmp` checks above.

## Not fixed, on purpose

- The Reviewer's files keep their text; that is the recorded convention.
- The live `--e2e` suite still did not run: Docker is missing in this container
  and Docker alone is the blocker; `MISTRAL_API_KEY` is present.
- Judgement call, recorded in the notes and `summary.md`: the verifier is no
  longer strictly read-only. It renders into a throwaway scratch copy it removes
  afterwards, because the claim must be against the shipped templates' output,
  not against a tree the demo itself wrote. It still writes only
  `evidence/verify-report.txt`.
