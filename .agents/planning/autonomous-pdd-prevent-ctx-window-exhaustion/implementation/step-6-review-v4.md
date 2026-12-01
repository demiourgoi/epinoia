# Step 6 review (round 4): end-to-end wiring demo with the real scripts

**Reviewed change:** implementation step 6 (`06eb41f`, "PDD implementation step 6")
plus its three fix rounds (`3e3ebc7`, `fc1b8f6`, `2947a7f`). All four commits touch
only project_dir files — `implementation/plan.md`, `summary.md`, and the step-5/6
review and rebuttal files; `git status --porcelain` is empty, so the plan's
contract for this step ("Files touched: None", scratch tree) holds. The
deliverable is the Step 6 Implementation notes; the evidence and demo tooling
live under the gitignored `/workspace/.local/step6-demo/`. The demo is one-shot
host scripts in a scratch tree (one person, no concurrency), so I judged it at
that load.

**What this change does:** It records one end-to-end run of the real host
scripts — `scaffold_pdd.py` → the printed setup commit →
`gen_container_config.py` → `launch_container.py` with a stubbed `docker` → a
drifted launcher — on a scratch clone with the non-default pair `4`/`2`, plus
machine-checked evidence for every Demo bullet. Rounds 1-3 fixed an unsupported
hash, unverifiable counts, whole-file searches, incomplete provenance and a
false "no API key" limitation. This round verifies those fixes instead of
trusting them and asks whether the step is done.

## The round-3 fix, verified independently (not from the recorded reports)

- **Every recorded limitation is now true of this container.** `command -v
  docker` returns nothing; `/var/run/docker.sock` does not exist;
  `MISTRAL_API_KEY` is present (45 characters, `mstrl_…`); `make` is absent.
  The corrected Limitations bullet reproduces fact by fact: Docker alone is
  the blocker; the driver scrubs the real key (`run_demo.py`'s `base_env()`
  pops `MISTRAL_API_KEY` and passes `fixture-key`); the scratch `env.txt`
  holds exactly `MISTRAL_API_KEY=fixture-key`; and the e2e suite's key guard
  (`test-e2e-autonomous-pdd.sh:42`, `-z "${MISTRAL_API_KEY:-}"`) would pass,
  not fail, in this session.
- **The sweep is consistent across the planning tree.** Every coder-owned
  instance carries the `(corrected in step 6 review round 3 …)` marker:
  plan.md's step-4 notes, step-5 notes and Step 6 Limitations; summary.md's
  step-4, step-5 round-2, step-6 and step-6 round-1/2 sections; the step-6
  round-1/2 rebuttals and `step-5-review-v2-rebuttal.md`. The only remaining
  "no API key" sentences are in Reviewer-owned files (step-4-review-v1/v2,
  step-5-review-v1/v2/v3, step-6-review-v1/v3), which quote the notes as they
  stood — the recorded immutable-record convention, which I do not reopen.
  `idea-honing.md`, `research/parameter-plumbing.md` and the design files
  mention the key only neutrally (what the e2e suite needs; the `env.txt`
  diagram), never as a claim about this sandbox.
- **The evidence is genuine output of the committed templates.** I ran the
  real `gen_container_config.py` with the demo's exact arguments into my own
  scratch directory: all six rendered files, `params.json` and `env.txt` are
  byte-identical to the demo's `checkout.run` tree, so the scratch render was
  never hand-edited. The evidence copies of `summary.md` and `params.json`
  equal their sources; both mermaid blocks are byte-identical and carry the
  four respawn points; the prompt carries capital `Re-read the latest` and the
  agent file `You MUST re-read …`, so the notes' new case-flexible
  `[Rr]e-read` quote is right; the drift capture holds the exact exit-2
  message (`2 != 3`, generated-vs-given) and an `image inspect`-only stub log.
- **The recorded counts are honest and complete.** `report.txt` has 87 PASS
  lines, no FAIL lines, ends "87 checks, 0 failures", and 87 re-derives from
  the driver's check sites (2 clone/branch + 6 scaffold + 11 generate + 4
  launch + 4 drift + 24 rendered content + 36 manager). The mutation report
  ends "60 checks, 3 failures" with exactly the three named FAILs, all three
  "it applied" guards armed. `verify_notes.py` has 59 static claim sites that
  expand to exactly its reported 110 executed claims ("110 claims, 0
  failures"), and every round-3 claim it promises (absence patterns, "Docker
  alone" in both files, the live environment facts, the fixture-only
  `env.txt`, the scrub line, the four-command header, the case-flexible quote)
  is in the code and true.
- **The gates reproduce when re-run now.** I ran `tests/run.sh` myself:
  autonomous-pdd 836/0, validate-skill 31/0, compute-diff 33/0, run-review
  87/0, `test-install.sh` 54/42 on the recorded missing `make` ("1 of 5
  suite(s) FAILED" on that gap only). Every gate claim in the notes matches
  `evidence/gates.txt` line for line, including the ruff/format/mypy strings
  and the n/n reuse counts (294/294 at capture time; the notes quote no fixed
  number, correctly, since the count grows with every review file).
- **`setup-commit.txt` is current, not stale.** It records `43f29a5 PDD
  project setup for feature/demo6` plus `(clean tree)`, and the scratch
  checkout's live HEAD is exactly that commit, on `feature/demo6`, with a
  clean tree. No bare literal hash appears in `plan.md` or `summary.md`.
- **Provenance coverage is complete.** PROVENANCE.md's "one of four commands"
  header matches its four-row table, and the table covers all 27 files in
  `evidence/` — no orphan artifact.
- **Step compliance against the plan.** Every Demo bullet has a check behind
  it (the two `summary.md` lines, both `params.json` keys, both env-table
  rows, both `-e` flags in the stub log, the six rendered files' limits and
  D4 list, the two manager files' protocol and `## Respawn log` rule with
  byte-identical mermaid, the exit-2 drift, and the gate run); "make test
  green" is met to the extent this sandbox allows — the exact recipes ran,
  green, except the `make`-dependent install suite, the recorded pre-existing
  sandbox gap. The checklist shows all six steps complete, matching the
  Implications bullet.

## Judging the step's purpose (the questions for this round)

- **Is every recorded limitation true of this container, and does the notes
  text over- or understate?** The environment claims are all true and neither
  over- nor understated. Two other notes claims do overstate what the evidence
  tree holds — findings 1 and 2 below. Neither touches the environment story;
  both are about the captured artifacts and their enumeration.
- **Are the corrections consistent across the planning tree?** Yes: coder-owned
  text is corrected everywhere, reviewer-owned files keep their text by the
  recorded convention, and no coder-owned artifact still contradicts the
  corrections.
- **Is the demo reproducible from the branch alone, and is the provenance
  complete?** I uphold round 3's judgment rather than reopening it: the driver
  is a session aid by the step's own contract, and every fact it checked is
  pinned by the committed scripts and the committed hermetic suite — green
  when I re-ran it — so a maintainer who clones the branch can reproduce the
  substance. The provenance table is complete (all 27 files), but for two of
  those files it is not accurate in the current state — that is finding 1.
- **Does the evidence support the PR-level claim?** Yes at the level the host
  owns: the chain runs as a chain, the parameters reach every surface, the
  drift guard refuses before `docker run`, and all of it matches a fresh
  render from the committed templates. The two explicitly unverified pieces
  are stated, not hidden: the live e2e suite (Docker missing; the standing
  caveat) and the `make`-driven install suite (the pre-existing sandbox gap,
  recorded since step 1, not a regression). With finding 1 fixed, the
  recorded evidence tree becomes as trustworthy as the run behind it.
- **Would I ship this branch on the strength of this step?** The repository
  change is green on every runnable gate, this step changed no repository
  file, and the round-3 fix is real. I would ship after findings 1 and 2 are
  corrected — both are cheap and neither is in shipped code.

## Findings

### Must fix

1. **The surviving evidence tree holds the negative control's mutations in
   the two manager-file copies** (`evidence/manager-prompt.md` and
   `evidence/pdd-manager.toml`, written by `run_demo.py`'s check-only path
   under `negative_control.py`)
   - **What this is:** The notes call these files "real output of the shipped
     scripts" and "verbatim copies", and `evidence/PROVENANCE.md` attributes
     both to `python3 .local/step6-demo/run_demo.py`.
   - **Problem:** In the surviving tree they hold the control's three
     mutations, not the render. `diff evidence/manager-prompt.md
     checkout.run/vibe/manager-prompt.md` shows line 148 `the reviewer limit`
     where the render reads `2 review round(s) for each reviewer`, and line
     297 missing `from disk`; `diff evidence/pdd-manager.toml
     checkout.run/vibe/agents/pdd-manager.toml` shows line 389 `consult`
     where the render reads `re-read`. Cause: the control runs the driver in
     `STEP6_CHECK_ONLY=1` mode, and the driver's `managers()` rewrites the two
     evidence copies from whatever the scratch files hold — the mutated text;
     the control's `finally` restores only the scratch files, not the evidence
     copies. The round-3 re-verification sequence (driver 02:50:44 → control
     02:50:46 → gates 02:51:21 → verifier 02:52:30, exactly as the rebuttal
     records it) ends with the control as the last writer of those two files,
     so the residue survives. `verify_notes.py` misses it because it reads the
     scratch run dir for the manager claims and byte-compares only
     `summary.md` and `params.json`, never the two manager copies. So the
     committed sentence "Every artifact below is real output of the shipped
     scripts" is false for two artifacts, and the notes' quoted retirement
     wording fails on inspection against the evidence copy named as its
     source.
   - **Fix:** Re-run `python3 .local/step6-demo/run_demo.py` after the control
     so a full run is the last writer (as round 1's sequence did), record that
     order where the notes list the four commands, and add the two
     byte-equality claims to `verify_notes.py` — the same claim it already
     makes for `summary.md` and `params.json` — so the residue cannot return
     silently. Better still, have `negative_control.py` restore the two
     evidence copies in its `finally`, exactly as it restores the scratch
     originals, so the four-command order stops mattering. All changes stay in
     the gitignored scratch tree and these notes; no repository file.
   - **If we skip it:** The final review, regenerating the evidence per
     PROVENANCE.md, watches the two manager files change under it and cannot
     tell whether the render or the evidence is wrong — or worse, it quotes
     the mutated copy as the shipped render. That is the same defect class
     (a checkable claim that fails on inspection) that rounds 1-3 eliminated
     from this step.
   - **Concrete failing case:** the two diffs above; and
     `rg -c "2 review round\(s\) for each reviewer" evidence/manager-prompt.md`
     returns no match while the notes' manager-files bullet quotes that exact
     string as present in both manager files; likewise
     `rg -c "re-read the latest" evidence/pdd-manager.toml` returns no match.

2. **The provenance bullet enumerates "the six rendered files" among the
   verbatim copies; the tree holds two** (`implementation/plan.md`, Step 6
   notes, Evidence provenance bullet) — small
   - **What this is:** The bullet lists the header-less verbatim copies as
     "(`summary.md`, `params.json`, the six rendered files, `env-table.txt`,
     the `*.command` / `*.stdout` / `*.stderr` / `*.docker.log` captures, the
     mermaid blocks)".
   - **Problem:** The evidence directory holds exactly two rendered-file
     copies — `manager-prompt.md` and `pdd-manager.toml` — and
     PROVENANCE.md's own table row names exactly those two; the driver copies
     no other rendered file (the other four are checked in the scratch run
     dir, not copied). The phrase was introduced by round 2's rewrite of this
     bullet (`fc1b8f6`) and survived round 3.
   - **Fix:** One word — "the two rendered manager files" — matching the
     PROVENANCE table the bullet points at.
   - **If we skip it:** A reader counting the copies in the tree finds four of
     the promised six missing, in the very bullet that exists to make the
     evidence self-describing — a wasted check and an enumeration that
     contradicts the mapping beside it.
   - **Concrete failing case:** `ls .local/step6-demo/evidence/` lists
     `manager-prompt.md` and `pdd-manager.toml` as the only rendered-file
     copies; PROVENANCE.md's first table row names those two and no others.

**Not checked:** the live `--e2e` suite — Docker is missing in this container
and Docker alone is the blocker, per the round-3 correction I verified. I did
not re-run `run_demo.py`, `negative_control.py` or `verify_notes.py`, because
they rewrite the demo's evidence tree and this review may write only its own
file; I re-derived their outputs read-only against the surviving scratch tree,
a fresh render from the committed templates, and my own `tests/run.sh` run. I
also did not re-run `reuse lint` at its exact count — the count grows with
every review file (my own included) and the notes deliberately quote no fixed
number; I verified its recorded n/n pattern and the rest of `gates.txt`
against my re-run.

Verdict: fix 1 and 2
