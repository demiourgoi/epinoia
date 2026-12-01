# Step 6 review round 3 rebuttal

Rebuttal to `implementation/step-6-review-v3.md` (`Verdict: fix 1`). The must-fix
finding and both optional findings were **accepted and fixed**; nothing is
rejected. No repository file changed (`git status --porcelain` shows only
project_dir artifacts) and no review file was edited.

## Must fix 1 — the recorded limitation claimed the API key was missing

Accepted, and the review's evidence reproduces exactly here: this session's
environment carries `MISTRAL_API_KEY` (45 characters, `mstrl_…`), `docker` is
**not** on `PATH`, and `/var/run/docker.sock` does not exist. So the key half of
the sentence was false and Docker is the whole blocker — a checkable fact that
failed on inspection, the same defect class as rounds 1 and 2.

Fixed in the deliverable, with the consequence for the evidence spelled out:

- `implementation/plan.md`, Step 6 Limitations: the bullet now reads "this
  sandbox has no `docker` binary on PATH and no Docker socket … Docker alone is
  the blocker: the session environment does carry the harness's own
  `MISTRAL_API_KEY`, which the demo driver scrubs from the scripts' env (it
  passes `MISTRAL_API_KEY=fixture-key` instead), so the scratch `env.txt` holds
  no real key and the suite's key precondition would pass." It then keeps the
  evidence boundary: "the container-side parameters are therefore proved as the
  `docker run` argv plus the generator's `params.json`/env table, not by a live
  container (`docker inspect`), so live respawn behaviour remains proved only by
  the e2e suite."
- `summary.md`, step-6 section: the same correction — "no Docker daemon and no
  socket, so Docker alone is the blocker; the session environment does carry the
  harness's own `MISTRAL_API_KEY`, which the demo driver scrubs from the
  scripts' env", with the evidence still bounded to the `docker run` argv and
  `params.json`/env table rather than `docker inspect`.

**Sweep beyond the four places the review named.** `rg -i
'mistral_api_key|no api key|api key'` over the planning tree found the same
false half in artifacts the review did not list. Every instance in an artifact I
own is corrected in place, each with a `(corrected in step 6 review round 3 …)`
marker so the record of what was written survives instead of being silently
rewritten:

- `implementation/plan.md` — Step 6 Limitations (the must fix), the step-4 notes
  limitation sentence, the step-5 notes `--e2e` sentence;
- `summary.md` — the step-6 section (the must fix), the step-4 judgement
  section, the step-5 round-2 section, the step-6 round-1 and round-2 sections;
- `implementation/step-6-review-v1-rebuttal.md`,
  `implementation/step-6-review-v2-rebuttal.md` and
  `implementation/step-5-review-v2-rebuttal.md` — their own limitation
  sentences.

Review files (`step-4-review-v*.md`, `step-5-review-v*.md`,
`step-6-review-v3.md`) still contain the words, because they are the Reviewer's
artifacts and I must not edit them; their sentences describe or quote the notes
as they stood in their round. That is the one remaining place the false half can
be read, it is recorded in the plan notes and `summary.md`, and the living notes
carry the correction. If the final review wants those files annotated, that is a
Reviewer action, not mine.

## Optional 2 — the provenance header counted three commands over four rows

Accepted: one word. `run_demo.py`'s `PROVENANCE` constant now opens "Every file
in this directory is written by one of four commands", the driver rewrote
`evidence/PROVENANCE.md`, and the verifier pins the phrase.

## Optional 3 — the re-read quote's casing

Accepted: the notes quoted `Re-read the latest …` as if both manager files
carried the capitalised form, while the agent file's line starts `You MUST
re-read …`. The two notes passages now quote the case-flexible pattern the
checks actually use — `[Rr]e-read the latest` `design/detailed-design.md`
`and` — and say why the pattern is case-flexible. No check changed; it already
matched both spellings.

## Verifier extension and its result

`verify_notes.py` gained the round's checks and reports **`0 failures` over 110
claims**. The new claims cover exactly this finding and its consequences:

- neither `plan.md` nor `summary.md` matches the absence pattern
  `no (MISTRAL_API_KEY | API key | Docker [daemon] or API key)`;
- both files state "Docker alone is the blocker" and that the session carries the
  harness key;
- this container's facts: no `docker` binary, no Docker socket,
  `MISTRAL_API_KEY` present;
- the scratch `env.txt` holds only `MISTRAL_API_KEY=fixture-key` and the driver
  contains the scrub (`env.pop("MISTRAL_API_KEY", None)`);
- `PROVENANCE.md` says "one of four commands";
- the notes quote the case-flexible `[Rr]e-read` pattern.

Judgement call: asserting the live environment ties the verifier to this
session. That is deliberate — the notes make a claim about this container, so a
later session without the key should fail the check and force a re-read instead
of letting the sentence age silently.

## Commands run after the corrections

1. `python3 .local/step6-demo/run_demo.py` → `87 checks, 0 failures`
   (`PROVENANCE.md` regenerated with the four-command header).
2. `python3 .local/step6-demo/negative_control.py` → `failures: 3`, tail
   `60 checks, 3 failures` (the three expected mutations, guards armed).
3. `python3 .local/step6-demo/capture_gates.py` → every gate verdict as before:
   ruff check / `ruff format --check` / mypy exit 0, `tests/run.sh` 1 on
   `test-install.sh` 54/42 alone (missing `make`), `validate-skill.py` 0 errors,
   `reuse lint` compliant.
4. `python3 .local/step6-demo/verify_notes.py` → `0 failures` over 110 claims,
   recorded in `evidence/verify-report.txt`.

## Not fixed, on purpose

- The Reviewer-owned review files keep their text (see the sweep above).
- The live `--e2e` suite still did not run: Docker is missing, and that is now
  the recorded reason. The API key is present, so it is not the blocker and no
  longer claimed as one.
