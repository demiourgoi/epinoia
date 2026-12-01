# Step 6 review (round 5, last round of the step's budget): end-to-end wiring demo with the real scripts

**Reviewed change:** implementation step 6 (`06eb41f`, "PDD implementation step 6") plus its four fix
rounds (`3e3ebc7`, `fc1b8f6`, `2947a7f`, `680ee35`). All five commits touch only project_dir
files — `implementation/plan.md`, `summary.md`, and the step-5/6 review and rebuttal files — and
`git status --porcelain` is empty at HEAD, so the plan's contract for this step ("Files touched:
None", gitignored scratch tree) holds for the step and for every round. The deliverable is the
Step 6 Implementation notes; the evidence and demo tooling live under the gitignored
`/workspace/.local/step6-demo/`. The demo is one-shot host scripts in a scratch tree (one person,
no concurrency), so I judged it at that load.

Method note: like rounds 2-4, I did not re-run `run_demo.py`, `negative_control.py` or
`verify_notes.py` — they rewrite the demo's evidence tree and this review writes only its own
file. I re-derived their outputs read-only: byte comparisons against the surviving scratch tree,
a fresh render I made myself with the shipped `gen_container_config.py` into my own scratch
copy, and my own runs of every gate.

**What this change does:** It records one end-to-end run of the real host scripts —
`scaffold_pdd.py` → the printed setup commit → `gen_container_config.py` →
`launch_container.py` with a stubbed `docker` → a drifted launcher — on a scratch clone with
the non-default pair `4`/`2`, plus machine-checked evidence for every Demo bullet. Rounds 1-4
fixed an unsupported hash, unverifiable counts, whole-file searches, incomplete provenance, a
false "no API key" limitation, and mutation residue in the two evidence copies. This final round
verifies the round-4 fixes independently and decides whether the step is done.

## The round-4 fix, verified independently (not from the recorded reports)

- **The mutation residue is gone, and the mechanism that produced it is closed.** `cmp` shows
  `evidence/manager-prompt.md` and `evidence/pdd-manager.toml` byte-identical to
  `checkout.run`'s render. The cause is fixed in code, not by ordering:
  `run_demo.py`'s `write_evidence()` returns early in `STEP6_CHECK_ONLY` mode and `report()`
  skips the `PROVENANCE.md` rewrite there, so a check-only run writes only its own report;
  `negative_control.py` additionally snapshots and restores the four evidence copies it could
  ever touch in its `finally`. The four commands' order therefore no longer matters, and the
  surviving tree is the product of exactly the documented sequence (driver 03:03 → control
  03:03 → gates 03:04 → verifier 03:06, the control before the verifier as the rebuttal
  records).
- **The evidence is genuine output of the committed templates.** I ran the real
  `gen_container_config.py` with the demo's exact arguments into my own scratch copy: all six
  rendered files, `config.toml`, `params.json` and `env.txt` are byte-identical to the demo's
  `checkout.run` tree, and both evidence manager copies equal that fresh render. So the
  scratch render was never hand-edited and the negative control's restore left no residue.
  `evidence/summary.md` equals the scratch `summary.md`; `evidence/params.json` equals the run
  directory's; the two extracted mermaid blocks are byte-identical to each other and carry all
  four respawn points; every manager fact the notes quote (the prompt-only
  `### Instance respawn protocol (rules 1-7)` heading, the seven rule names, the log-line
  format, `## Respawn log`, the retirement rule's `2 review round(s) for each reviewer` /
  `4 coding round(s) for \`pdd-coder\``, both phase-6 re-read halves with the case difference
  the notes explain) holds in the render.
- **The verifier's new guard is real and armed.** `verify_notes.py` re-renders the six rendered
  files with the shipped generator into its own scratch copy (`verify-checkout`, absent from
  the tree now, removed after the claims run), asserts the fresh render reproduces
  `checkout.run`, byte-compares the two evidence copies against it, and claims the tree holds
  exactly two rendered-file copies — which it does. Its recorded `121 claims, 0 failures`
  (`evidence/verify-report.txt`) re-derives from its claim sites: I counted them and got 121.
- **The recorded counts are honest.** `report.txt` has 87 `PASS` lines, zero `FAIL` lines, ends
  "87 checks, 0 failures", and 87 re-derives from the driver's check sites
  (2 clone/branch + 6 scaffold + 11 generate + 4 launch + 4 drift + 24 rendered content +
  36 manager). `mutation-report.txt` has 57 `PASS` and exactly the three named `FAIL`s —
  the three mutations the control applies, each with an "it applied" guard — ending "60
  checks, 3 failures". The gates bullet's numbers match `evidence/gates.txt` line for line.
- **`setup-commit.txt` is current, not stale.** It records `8e50ef5 PDD project setup for
  feature/demo6` plus `(clean tree)`, and the scratch checkout's live HEAD is exactly that
  commit, clean, on `feature/demo6`. No bare literal hash appears anywhere in `plan.md` or
  `summary.md`.
- **Provenance is complete and true.** `PROVENANCE.md` opens "one of four commands" and its
  table covers all 28 files in `evidence/` with no orphan; each aggregate names its own
  producer in its first line; the notes' "the two rendered manager files — the only rendered
  files the driver copies; the other four are checked in the scratch run dir, not copied"
  matches the tree, the table and the driver's code. The recorded commands carry the exact
  flags (`4`/`2` everywhere, `4`/`3` on the drifted invocation).
- **No secret leaked into the evidence.** I searched the whole demo tree for the real 45-character
  `MISTRAL_API_KEY` value: zero files contain it. The only `mstrl_` hits are the documented
  `mstrl_…` prefix mentions in the round-3 append scripts; `checkout.run/env.txt` holds exactly
  `MISTRAL_API_KEY=fixture-key`, and the driver really scrubs the key (`env.pop`).
- **Every gate reproduces when re-run now.** I ran them myself: `tests/run.sh` →
  `test-autonomous-pdd.sh` 836/0 (the golden byte comparison and the byte-identical mermaid
  assertion included), `test-validate-skill.sh` 31/0, `test-compute-diff.sh` 33/0,
  `test-run-review.sh` 87/0, `test-install.sh` 54/42 on the recorded missing `make` ("1 of 5
  suite(s) FAILED" on that gap alone); `ruff check` "All checks passed!",
  `ruff format --check` "10 files already formatted", `mypy --python-version 3.11` clean;
  `validate-skill.py` exit 0 (0 errors, 0 warnings); `reuse lint` REUSE 3.3 compliant at
  296/296 — grown from the captured 295 exactly the way the notes predict ("the count grows
  with every review and rebuttal file", which is why they quote no fixed number). The tree was
  still clean afterwards.
- **The "reverse direction" sentence is accurate.** The hermetic suite's explicit `4`/`1` fixture
  exists (`test-autonomous-pdd.sh:1041-1051` writes it, `:1102-1105` and `:1262` assert the
  rendered values), and it passed in my `tests/run.sh` run, so a template hard-coding the
  defaults cannot pass the suite the way the demo alone could not catch it.
- **The Limitations bullet is fact-for-fact true of this container.** `docker` is not on
  `PATH`, `/var/run/docker.sock` does not exist, `MISTRAL_API_KEY` is present (45 characters) —
  so "Docker alone is the blocker" is right, the e2e suite's key guard would pass, and the
  container-side parameters are bounded to the `docker run` argv plus `params.json`/env table,
  as stated. The absence sweep over `plan.md` and `summary.md` finds no remaining "no API key"
  claim in coder-owned text (the single `no Docker daemon and no` hit is the corrected step-4
  sentence, "…no Docker **socket**", with its round-3 marker).

## Judging the step's purpose (the questions for this round)

- **Is the evidence tree now self-consistent and reproducible in the documented order from the
  branch?** Yes. Genuine renders, true provenance over all 28 files, true counts, current
  setup record, and the documented order (driver → control → gates → verifier) both ran and no
  longer matters. From a cloned branch a maintainer cannot re-run the gitignored driver, but
  can reproduce every fact it checked with the committed scripts (the exact commands are in the
  `*.command` captures and the notes) and with the committed hermetic suite, which I re-ran
  green; round 3's judgment that the driver is a session aid and the committed suite is the
  durable proof still holds, and nothing since weakened it.
- **Does any remaining statement in the notes or summary overstate what was verified, or leave
  a maintainer a surprise?** No. Every count, quote and gate verdict traces to a captured
  artifact, and the verifier pins them mechanically. The one loose sentence — "Every artifact
  below is real output of the shipped scripts" — is qualified by the provenance bullet beside
  it and by each aggregate's own producer line, so the loose reading cannot survive the same
  page; the claim it underwrites (the captured artifacts are genuine renders, not hand-made)
  is byte-verified. Round 3's "110 claims" sits under its round heading as a record of that
  round's verifier state and is superseded by round 4's count-free statement, the same
  immutable-record convention every round has used. The growing REUSE count is not a surprise
  because the notes state the growth and point at `evidence/gates.txt`.
- **Is the untouched-live-suite limitation the only unverified piece, and is it stated where a
  PR reviewer will see it?** Yes, within this step's scope: the live `--e2e` run is the one
  thing this container could not exercise, and it is stated plainly in the plan's Step 6
  Limitations bullet (with the Docker-alone correction and the evidence boundary), in
  `summary.md`'s step-6 sections, in the design's standing caveat the notes cite, and even in
  the gate capture itself ("Skipped (needs --e2e)"). The one other gap — `make` missing so
  `tests/test-install.sh` fails 42/54 — is a pre-existing sandbox gap recorded since step 1,
  not a piece of this step's deliverable, and it is recorded beside the limitation it belongs
  to.
- **Would I ship this branch on the strength of this step?** Yes. The step changed no repository
  file; every runnable gate is green (I re-ran all of them); the evidence tree is genuine,
  self-describing, and machine-checked; rounds 1-4 each removed a real defect and round 4's
  fix is verified here at the code and byte level; and the two environment-bounded pieces (the
  live e2e suite, the make-driven install suite) are recorded, not hidden. The plan's six
  steps are complete, and the final review can regenerate or re-derive this evidence from the
  four documented commands or from the committed suite.

Not checked: the live `--e2e` suite — Docker is missing in this container (the step's recorded
limitation; the harness API key is present), so live respawn behaviour stays with the e2e suite
on a Docker host, per the design's standing caveat.

Looks good. Ship.
