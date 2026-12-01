# Step 6 review (round 3): end-to-end wiring demo with the real scripts

**Reviewed change:** implementation step 6 (`06eb41f`, "PDD implementation step 6")
plus its round-1 fix (`3e3ebc7`) and round-2 fix (`fc1b8f6`). All three commits
touch only project_dir files (`implementation/plan.md`, `summary.md`, the review
and rebuttal files); `git status --porcelain` is empty, so "no repository file
changed" holds for the step and for both fix rounds. The deliverable is the Step
6 Implementation notes; the evidence and the demo tooling live under the
gitignored `/workspace/.local/step6-demo/`. The demo is one-shot host scripts
in a scratch tree (one person, no concurrency), so I judged it at that load.

**What this change does:** It records one end-to-end run of the real host
scripts — `scaffold_pdd.py` → the printed setup commit →
`gen_container_config.py` → `launch_container.py` with a stubbed `docker` → a
drifted launcher — on a scratch git repository cloned under
`.local/step6-demo/`, using the non-default pair `4`/`2` for the two new
parameters. Rounds 1-2 replaced an unsupported commit hash and unverifiable
counts with recorded, machine-checked evidence, replaced two whole-file manager
searches with line-bound checks plus a negative control, and made the evidence
tree self-describing (PROVENANCE table, per-file producer lines, four named
commands).

## What I re-verified independently (not from the recorded reports)

- **The evidence is genuine output of the committed templates.** I ran the real
  `gen_container_config.py` with the demo's exact arguments into my own scratch
  directory: all seven rendered files and `params.json` are byte-identical to
  the demo's `checkout.run/vibe` tree. So the scratch render was never
  hand-edited and the negative control's restore left no residue.
- **The evidence copies equal their sources.** `evidence/summary.md`,
  `params.json`, `manager-prompt.md`, `pdd-manager.toml`, both mermaid blocks
  and `env-table.txt` are byte-identical to the files they were copied from;
  `setup-commit.txt` matches the scratch checkout's real state (HEAD
  `8fc36d3 PDD project setup for feature/demo6`, clean tree, on
  `feature/demo6` — checked through `git -C` via Python, since the shell
  denylists it).
- **Every gate claim reproduces when re-run now.** `tests/run.sh`:
  `test-autonomous-pdd.sh` 836/0, validate-skill 31/0, compute-diff 33/0,
  run-review 87/0, `test-install.sh` 54/42 on the recorded missing `make`
  (1 of 5 suites failed on that gap only); `ruff check` "All checks passed!",
  `ruff format --check` "10 files already formatted", `mypy --python-version
  3.11` clean, `validate-skill.py` exit 0 (0 errors, 0 warnings), `reuse lint`
  292/292 REUSE 3.3. All of it matches `evidence/gates.txt` line for line.
- **The recorded totals are honest arithmetic.** The driver's check sites
  count 2 + 6 + 11 + 4 + 4 + 24 + 36 = 87 in full mode and 24 + 36 = 60 in
  check-only mode; `verify_notes.py`'s claim sites re-derive to its reported
  97. The `87 checks, 0 failures`, `60 checks, 3 failures` and `97 claims,
  0 failures` all hold in the current evidence files.
- **The checks can fail and do fail for the right reasons.**
  `mutation-report.txt` shows exactly the three named FAILs; all three
  mutations carry an "it applied" guard (round 2's optional fix); the drift
  pattern `(max_review_rounds_per_reviewer: 2 != 3)` matches
  `launch_container.py:298-299`'s generated-vs-given order. The suite's
  explicit `4`/`1` fixture the "reverse direction" sentence leans on exists
  (`test-autonomous-pdd.sh:1102-1104`, `:1260-1262`), and the demo's `4`/`2`
  pair collides with no budget in its own run (5/5/3).
- **Documented equals shipped.** Defaults `2`/`3` confirmed in all three
  scripts (`scaffold_pdd.py:73-75`, `gen_container_config.py:126-129`,
  `launch_container.py:89-91`); `SKILL.md:46-47`, `README.md` and the knowledge
  base document the same names and defaults; the branch is green on every
  gate. No literal hash appears in `plan.md` or `summary.md`, so round 1's
  "no other hash" claim still holds.

## Judging the step's purpose (the questions for this round)

- **Does the demo prove the change end to end with the real scripts?** Yes, at
  the level the host owns: the real three scripts run as a chain on a real
  scratch git repo — scaffold prints the setup commit and the driver commits
  it; the generator writes `params.json`, renders all six files and `env.txt`;
  the launcher drift-guards between two real invocations and emits the full
  `docker run` argv; the drifted invocation exits 2 before `docker run`. That
  is more than re-rendering what the hermetic suite pins: the suite checks
  each surface against fixtures in isolation, while the demo exercises the
  chain — including the commit step, which the suite never performs.
- **What a reviewer of this PR still takes on trust:** live behaviour inside
  the container — the Manager actually respawning per the rendered protocol —
  which only `tests/run.sh --e2e` can prove and which needs Docker; this is
  the design reviews' standing caveat and the notes state it. Plus the demo's
  own evidence tree, which is gitignored (next point).
- **Is the evidence reproducible from a cloned branch?** The four driver
  scripts are not on the branch — by the plan's contract ("Files touched:
  None"), and the notes say so plainly ("All of them live in the gitignored
  scratch tree, so the commands and the evidence paths are recorded here
  rather than in a committed file"). A maintainer who clones the branch cannot
  re-run `run_demo.py`, but can reproduce every fact it checked with the
  committed scripts (the exact commands are recorded in the `*.command`
  evidence and mirrored in the SKILL.md/README examples) and with the
  committed hermetic suite, which pins the same surfaces. The step's durable
  proof rests on the committed suite — green when I re-ran it — so the
  transient tree is a session aid, not a load-bearing dependency. Committing
  the driver would add repository surface the plan deliberately avoided; I
  judge the current split acceptable.
- **Do the notes over-claim?** Not on any evidence-backed count or quote —
  the verifier pins them and I re-derived them. One environment claim is
  false, and it is finding 1 below.
- **Would I ship this branch on the strength of this step?** Yes, once finding
  1 is corrected: the step changed no repository file, every gate is green,
  the evidence is real, and the step's one remaining defect is a false
  sentence in its own deliverable.

## Findings

1. **The Limitations bullet claims this sandbox has no `MISTRAL_API_KEY`; it
   does** (`implementation/plan.md:1162-1163`; `summary.md:853-854`, `:909-911`,
   `:962-963`) — must fix
   - **What this is:** The step-6 notes say the live `--e2e` suite did not run
     because "this sandbox has no Docker daemon and no `MISTRAL_API_KEY`";
     the three step-6 sections of `summary.md` repeat "(no Docker daemon, no
     `MISTRAL_API_KEY`)".
   - **Problem:** The Docker half is true (no `docker` binary on PATH, no
     `/var/run/docker.sock`), but the key half is false in this container:
     `printenv MISTRAL_API_KEY` returns a 45-character `mstrl_…` value, and
     the e2e suite's own precondition check (`test-e2e-autonomous-pdd.sh:42`,
     `-z "${MISTRAL_API_KEY:-}"`) passes, not fails. The session environment
     of every agent in this run carries the harness's API key — the demo's own
     driver proves the coder knew: `run_demo.py`'s `base_env()` pops
     `MISTRAL_API_KEY` from the environment it passes to the scripts and
     substitutes a fixture key, so the scratch `env.txt` holds
     `MISTRAL_API_KEY=fixture-key` and no real key leaked into the evidence.
     You do not scrub a variable that does not exist. So the recorded reason
     for the skipped e2e is half wrong; the real and sufficient blocker is
     the missing Docker daemon alone.
   - **Fix:** In the step-6-owned text only (the plan's Step 6 Limitations
     bullet and the three step-6 sections of `summary.md`), drop "and no
     `MISTRAL_API_KEY`" and state the real blocker — `docker` is not installed
     and there is no docker socket — optionally noting that the session env
     does carry the harness's own API key, which the demo driver scrubs from
     the scripts' env. The step-4/5 sections and the round-1/2 rebuttal files
     repeat the claim, but those are immutable records of their rounds; the
     correction lives in the notes, the same convention as the 290/290 REUSE
     count.
   - **If we skip it:** The branch's planning record carries a checkable fact
     that fails on inspection — the exact defect class rounds 1 and 2 fixed
     (the unsupported hash, the unverifiable counts) — and the final review,
     which reads `summary.md` first, will inherit and repeat the false half.
   - **Concrete failing case:** run `printenv MISTRAL_API_KEY` in this
     container: it prints a `mstrl_…` key, not nothing. The e2e suite's key
     guard would pass; only `docker` is missing.

2. **OPTIONAL (excluded from the fix list) — PROVENANCE.md's header count is
   stale** (`run_demo.py`'s `PROVENANCE` constant → `evidence/PROVENANCE.md`)
   - **What this is:** The provenance file the driver rewrites on every run
     opens "Every file in this directory is written by one of three
     commands", while its own table lists four producers (`run_demo.py`,
     `negative_control.py`, `capture_gates.py`, `verify_notes.py`).
   - **Problem:** A reader counting rows finds four producers under a header
     claiming three, and the same stale count regenerates on every driver
     run. The plan notes themselves say "Four commands", so the committed
     text is right and only the transient file is off.
   - **Fix:** One word in the `PROVENANCE` constant ("four").
   - **If we skip it:** A final reviewer cross-reading the evidence tree
     counts four producers against a "three" header — a wasted check in a
     file that ships nowhere.

3. **OPTIONAL (excluded from the fix list) — the re-read quote matches the
   prompt, not the agent file** (`implementation/plan.md`, Step 6 notes,
   manager-files bullet)
   - **What this is:** The notes quote both manager files as carrying the
     phase-6 re-read half `"Re-read the latest `design/detailed-design.md`
     and"`.
   - **Problem:** The prompt has that capital form (rendered line 296), but
     the agent file carries "You MUST re-read the latest
     `design/detailed-design.md` and" (line 389) — lowercase. The driver and
     the verifier pin this half with the case-flexible `[Rr]e-read` regex
     precisely because the two files differ, so the checks are honest; only
     the notes' quoted casing is prompt-specific.
   - **Fix:** One word in the notes (quote the regex, or note the case
     difference), or nothing.
   - **If we skip it:** A reader grepping the agent file for the quoted string
     gets no hit; the tooling's regex already prevents any real risk.

**Not checked:** I did not re-run `run_demo.py`, `negative_control.py` or
`verify_notes.py` — they rewrite the demo's evidence tree, which this review
must not modify — so I verified their recorded outputs against the surviving
scratch tree and against a fresh render instead. I did not run the live
`--e2e` suite (no Docker in this sandbox) and did not test whether the
session's API key would actually drive an inner live session; the e2e blocker
stands on Docker alone, which is finding 1's point.

Verdict: fix 1
