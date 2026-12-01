# Step 6 review (round 1): end-to-end wiring demo with the real scripts

**Reviewed change:** implementation step 6 — commit `06eb41f` ("PDD implementation
step 6"). `git show --stat HEAD` is two files only: the Step 6 Implementation
notes in `implementation/plan.md` and the step-6 judgement calls in
`summary.md`. No script, template, test, fixture or doc changed. The step's
evidence is the gitignored tree `/workspace/.local/step6-demo/` (driver plus
`evidence/`), which still exists and matches the notes. I read the driver, the
three scripts it drives, the two manager templates, the hermetic suite's
matching assertions, and every evidence file, and I spot-checked the artifacts
against the claims rather than trusting the report.

**What this change does:** It records that the whole feature — the two new run
parameters travelling from the CLI through `scaffold_pdd.py`,
`gen_container_config.py` and `launch_container.py` into the rendered Vibe
files, the manager respawn protocol in both manager files, and the launcher's
drift refusal — was exercised once with the real scripts in a scratch
checkout, using two non-default values (`4` coding rounds, `2` review rounds)
and a stub `docker`. The deliverable is the notes plus the captured evidence;
no repository file was meant to change.

## What I checked, and what matched

- **The report is the driver's own output, and it is real.** `evidence/report.txt`
  has 82 `PASS` lines and 0 `FAIL` lines; every check name matches a current
  `run_demo.py` f-string, and the run order matches `main()`.
- **Scaffold parameter lines.** `evidence/summary.md` lines 10-11 are exactly
  `- max_coding_rounds_per_coder: 4` and `- max_review_rounds_per_reviewer: 2`,
  and the file is byte-identical to the scratch
  `checkout/.agents/planning/feature/demo6/summary.md`.
- **Generator surfaces.** `evidence/params.json` is byte-identical to
  `checkout.run/params.json` and records `4`/`2`; `evidence/env-table.txt` and
  the full table in `evidence/gen.stdout` carry both `PDD_MAX_*` rows with the
  meaning text quoted in the notes. The commands in `gen.command` /
  `scaffold.command` / `launch.command` carry the flags as claimed.
- **Launcher argv.** `evidence/launch.docker.log`'s `run …` line carries
  `-e PDD_MAX_CODING_ROUNDS_PER_CODER=4` and
  `-e PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER=2` beside the budgets, `PDD_*` values
  and git identity, and mounts `checkout.run/vibe` at `/home/agent/.vibe`, so
  the rendered files are the ones the container would read. `launch.stdout`
  names `feature-demo6`.
- **Six rendered files.** All six exist; each carries the two role-pinned
  limit sentences, the `Handover reading list, in this order, from` header and
  exactly nine two-space numbered lines whose items match design D4
  (`detailed-design.md:471-492`). I checked the four files the notes do not
  copy out; they are present in the scratch run directory.
- **Manager files.** The prompt heads `### Instance respawn protocol (rules 1-7)`
  (line 96) and keeps rules 1-7 there; the agent file has no such heading and
  distributes the same seven named rules over its steps, as Step 3 deviation 1
  says. Both carry the log-line format, the `## Respawn log` references, the
  retirement-rule limits (prompt 148-149, agent 264-265) and the phase-6
  re-read sentence (prompt 295-298, agent 387-391). The two extracted mermaid
  blocks are md5-identical (`1ad1132…`, 1612 bytes) and contain all four
  respawn labels.
- **Drift refusal.** `evidence/drift.stderr` is the exact exit-2 message naming
  `max_review_rounds_per_reviewer: 2 != 3`; the `!=` order matches the script's
  `generated != given` formatting; `evidence/drift.docker.log` holds only
  `image inspect autonomous-pdd:latest`, with no `run` line. `drift.command`
  passes `4`/`3` against the `4`/`2` run directory.
- **The two non-default values are enough.** The defaults are 2 and 3 in all
  three scripts (`scaffold_pdd.py:73-76`, `gen_container_config.py:126-129`,
  `launch_container.py:89-92`), so each value surface can show 4/2 only if the
  arguments arrived, and each pattern pairs the number with its role. No claim
  rests on a pattern the defaults would satisfy. The notes' "reverse direction"
  sentence is also accurate: the suite asserts the rendered `4 coding round(s)`
  / `after 1 review round(s)` in all six files against its explicit 4/1 fixture
  (`tests/skills/autonomous-pdd/test-autonomous-pdd.sh:1095-1105`) and the same
  pair inside the retirement rule (`:1256-1263`), so a template hard-coding 2/3
  cannot pass both that and the default-run assertions at `:1050-1055`.
- **Deviations are honest.** `.gitignore:1` is `.local` and `git check-ignore`
  confirms the driver is ignored; `git status --porcelain` is empty at HEAD, so
  "no repository file changed" holds. The plan's guidance explicitly allows
  "create_project.py (or reuse a temp clone)", and the live `--e2e` suite is out
  of scope for this step. The no-Docker / no-key limitation is stated and no
  live result is claimed; the stub is shaped like the suite's
  (`test-autonomous-pdd.sh:1432-1466`).
- **Nothing a reader would expect is unexercised.** The demo covers every Demo
  bullet; the defaults path, the coding-side drift, the old-format
  `params.json` and the unrenderable-placeholder failure stay with the hermetic
  suite, which this step did not change.

## Findings

1. **The scaffold bullet cites a commit hash that is in no tree and no evidence
   file** (`implementation/plan.md:1063-1067`) — FIX (small)
   - **What this is:** The notes say "`git log -1 --format=%s` is `5ed3ae3 PDD
     project setup for feature/demo6` on a clean tree".
   - **Problem:** `--format=%s` prints the subject only, never a hash, and the
     hash does not exist: the scratch checkout's setup commit is `fdab870`, and
     `git log --all --oneline` on that repository lists only `fdab870` and
     `bdfae4b`. The evidence file `evidence/setup-commit.txt` holds the subject
     only, so the hash is unsupported. The driver deletes and re-clones the
     scratch checkout on every run, so the setup commit gets a fresh hash each
     time: the quoted hash could never be reproduced by the "repeatable" command
     the notes tell the final review to run. "On a clean tree" is also not
     asserted anywhere: the driver commits after `scaffold` and writes nothing
     into the checkout afterwards, but no check records it.
   - **Fix:** Drop the hash and cite `evidence/setup-commit.txt` as the captured
     output; or make the driver record `git log -1 --format='%h %s'` (and assert
     `git status --porcelain` is empty) into that file, and quote it. One line in
     the plan either way.
   - **If we skip it:** the note carries a checkable fact that fails on
     inspection, which is the one thing the step's evidence discipline exists to
     prevent; the final review or a human following the notes wastes a check and
     cannot tell whether the commit or the note is wrong.
   - **Concrete failing case:** run
     `git --git-dir=/workspace/.local/step6-demo/checkout/.git log -1 --format='%h %s'`
     and you get `fdab870 PDD project setup for feature/demo6`; run
     `git log -1 --format=%s` and you get no hash at all; `git log --all
     --oneline` shows no `5ed3ae3`.

2. **Two manager checks pass on text outside the place their names claim**
   (`run_demo.py:399-405`) — OPTIONAL, excluded from the fix list
   - **What this is:** `check("<file> renders both respawn limits in the
     protocol", "4 coding round(s)" in text and "2 review round(s)" in text)`
     and `check("<file> carries the phase-6 re-read rule", "from disk" in
     text)` search the whole file, not the section their names name.
   - **Problem:** `2 review round(s)` also occurs in the `Respawn limits:` bullet
     (prompt 43-44, agent 55-56), so the "in the protocol" placement is not
     tested; `from disk` matches three unrelated sentences in the prompt (119,
     223) and three in the agent (151, 170, 227). The notes repeat the stronger
     wording ("both rendered limits inside the protocol and the phase-6 `from
     disk` re-read rule"). Today the artifacts do carry both, so the claim is
     true and the hermetic suite pins both facts with line-bound patterns
     (`test-autonomous-pdd.sh:1235-1240`, `:1256-1263`) — this is why it is
     optional.
   - **Fix:** Use the suite's patterns: `2 review round\(s\) for each reviewer
     config` and `4 coding round\(s\) for pdd-coder` for the retirement rule, and
     both halves of the re-read rule (`[Rr]e-read the latest …` and
     `.implementation/plan.md. from disk before writing .## PR summary.`), in
     both files.
   - **If we skip it:** the demo report overstates what it proved; a later
     template edit that drops the limits from rule 3 or rewords the closing rule
     would still print "82 checks, 0 failures", and only the hermetic suite
     would notice.
   - **Concrete failing case:** delete `2 review round(s) for each reviewer
     config, 4 coding round(s) for pdd-coder` from rule 3 in both templates while
     leaving the `Respawn limits:` bullet, or reword the closing summary to
     "re-read the latest plan" without "from disk" while `research/*.md` still
     says "from disk" — re-run the driver and the report still shows 0 failures.

**Not checked:** the gate numbers (`tests/run.sh`, ruff, mypy, validate-skill,
`reuse lint`). This session's approval callback denies `bash <script>` and reads
outside `/workspace`, and `make` is the recorded sandbox gap, so I could not run
them; the numbers match steps 4-5's recorded runs, so nothing in this step rests
on them alone. I also could not confirm the scratch checkout's clean-tree state
(the `--git-dir/--work-tree status` call was denied), Docker or
`MISTRAL_API_KEY` availability, and I did not re-run `run_demo.py` (this review
may write only its own file; the driver rewrites the whole evidence set). I
verified its evidence against the surviving scratch tree instead.

Verdict: fix 1
