# Step 5 review — round 2: advanced review, last line of defence before the final review

Reviewed change: commits f26c9e0 ("PDD implementation step 5") and 90f22a1
(the round-1 review file). Step 5 rewrote the repo-truth surfaces — `AGENTS.md`
conventions 7 (:101) and 15 (:109), `tests/README.md:49-56`, and the seven
knowledge-base pages (`interfaces.md:42/217/252/264`,
`data_models.md:134-137`, `architecture.md:88/109/121`, `components.md:40`,
`review_notes.md:36`, `workflows.md:117`, `dependencies.md:78`) — and added two
globs to `REUSE.toml` (:15, :20). Ground truth: the committed code under
`skills/autonomous-pdd/`.

## Summary of what I verified, and how

- Read the plan's Step 5 section and Implementation notes, round 1, the
  design's R7/R8/R10, then the **diffs of all twelve files** and the whole
  current text of every edited section (not only the diff hunks).
- **Swept the whole tracked tree** with `git grep` for `env.txt`,
  `~/.mistral.env`, `--env-file`, `MISTRAL_API_KEY`, work-tree/wrapper
  refusal wording, and exit-code claims, and classified every hit against
  the code: the current-truth surfaces (`AGENTS.md`, `tests/README.md`,
  `.agents/summary/*`, the three skill documents) contain **no** stale
  prerequisite, layout, key-handling, refusal or exit-code claim — every
  remaining hit is (a) the reviewed stale-`env.txt` cleanup the suite pins
  (`gen_container_config.py:192/:200`, `launch_container.py:490-493`,
  `data_models.md:137`, `interfaces.md:42`), (b) the two guard/not-grep
  assertions that forbid the old flow, (c) historical records (the prior
  run's `.agents/planning/autonomous-pdd/**` design and this run's own
  planning artifacts and rough idea `avoid_env.txt_file.md`, which describes
  the old flow in the present tense because it *is* the problem statement
  that started this run), or (d) the `skills/mistral-vibe-cli/SKILL.md:280-282`
  troubleshooting of Vibe CLI's own key resolution — correctly left alone and
  accurate for the container's Vibe, which reads `MISTRAL_API_KEY` from its
  environment. No current doc promises an exit 2 where the launcher exits 3
  or vice versa; the knowledge base's only exit-code claims
  (`compute-diff.sh`, `verdict.py`, `create_project.py`) match their
  scripts.
- **Checked end-to-end consistency**: `launch_container.py` (key from
  `Path.home()/.mistral_key`, mode 0600, `"--env", "MISTRAL_API_KEY"` name
  only at :547-548, only `run_dir/vibe` mounted) and `gen_container_config.py`
  (never reads the key, unlinks a stale `env.txt` on regeneration) ↔ their
  767-assertion suite ↔ `SKILL.md`/`README.md`/`references.md` (guarded by
  the Step-4 doc guards) ↔ `AGENTS.md` 7/15 ↔ `tests/README.md` ↔ the seven
  knowledge-base pages ↔ `REUSE.toml`: every surface tells the same story —
  raw key in `~/.mistral_key` mode 600, name-only passthrough, no key value
  in the argv, run directory = mounted `vibe/` + host-only `params.json`,
  no key file, both scripts unlink a stale `env.txt`, the wrapper-work-tree
  refusal gone, and the `docker inspect`/`/proc`/DEBUG-log residual stated
  honestly (AGENTS.md:109 and `review_notes.md:36` even give the action:
  treat an archived run directory as sensitive). The knowledge-base edits
  stay within each page's purpose and none contradicts the code or the other
  pages, with one wording-level exception (finding 2).
- **Judged the REUSE.toml change on its merits**: the diff is exactly two
  added globs (`avoid_env.txt_file.md`,
  `.agents/planning/avoid-env-txt-file/**`) inside the existing
  original-content annotation (MIT, `Copyright (c) 2026 demiourgoi`) — the
  right block, since these are this run's own planning artifacts and the
  block already carries the same treatment for the other runs' planning
  trees (`.agents/planning/2026-11-26-mistral-vibe-cli/**`,
  `.agents/planning/autonomous-pdd/**`) and for the aletheia planning
  records; minimal (no broad planning-tree wildcard, no other path touched,
  no existing annotation modified); and clean (no newly covered file carries
  an in-file `SPDX`/`Copyright` marker, so REUSE's in-file-detection
  precedence cannot conflict). I ran `uvx --from 'reuse[charset-normalizer]'
  reuse lint` myself: exactly one file remains non-compliant,
  `.agents/planning/autonomous-pdd-prevent-ctx-window-exhaustion/rough-idea.md`
  (279/280, matching the notes' "250/280 → 279/280"); that file's last
  touching commit is `2dbb978`, which is **not** on this branch — the failure
  predates the branch and nothing this branch added or touched is
  uncovered (the two globs cover all 30 tracked files of this run, verified
  by `git ls-files`). No file's compliance status was silently changed.
- **Ran the gates**: `/workspace/tests/run.sh` → `test-autonomous-pdd.sh:
  767 tests, 0 failures`, `test-validate-skill.sh` 31/0,
  `test-compute-diff.sh` 33/0, `test-run-review.sh` 87/0;
  `test-install.sh` fails only for the absent `make` (42 × rc=127,
  pre-existing); the Python gates were green at round 1 and step 5 changed
  no Python.
- **Judged round 1's findings on their merits** — none is really a
  must-fix; the grading survives my independent check:
  - Should-fix 1 (the two script docstrings and one test comment still make
    the absolute run-directory claim) — still open, still a should-fix (see
    below).
  - Nice-to-have 2 (`architecture.md:88`) — still open, still nice-to-have.
  - Nice-to-have 3 (the sweep note does not record the historical planning
    records) — still open, still nice-to-have.
  - Nice-to-have 4 (`reuse lint` stays red on the foreign file) — still open,
    still nice-to-have, with a precedent observation below.

## Must fix

None. And, plainly: **nothing on this branch would block a human merging it**
(beyond the live e2e suite, which no container here can run and which the
plan already schedules for `tests/run.sh --e2e-only` with Docker and a real
key). The hermetic suite, the skill validator and the Python gates are
green; every current-truth surface agrees with the code and with each other;
the REUSE change is correct, minimal and non-regressing; and the one red
gate, `reuse lint`, is red on the base branch too — the single non-compliant
file comes from `2dbb978`, an ancestor commit outside this branch's diff, so
merging this branch neither causes nor worsens it. The remaining findings
below are wording and record-keeping items a human reviewer might well ask
to have tidied, but none is a merge blocker.

## Should fix

1. (Carried from round 1, still open, still a should-fix and not a
   must-fix.) The code's own docstrings and one test comment still make the
   absolute run-directory claim that R7 excludes and that this very step
   removed from every user-facing surface.
   (`skills/autonomous-pdd/scripts/gen_container_config.py:11-14`,
   `skills/autonomous-pdd/scripts/launch_container.py:13-15`,
   `tests/skills/autonomous-pdd/test-autonomous-pdd.sh:1104`)
   - **What this is:** the generator docstring says "the run directory holds
     no secret at all"; the launcher docstring says "the value never enters
     the docker argv or the run directory"; the wrapper-group comment says
     "The run directory holds no secret".
   - **Problem:** the mounted `vibe/` subtree sits inside that directory and
     Vibe's DEBUG logs there may capture the request headers — the residual
     R7 excludes from the absolute claim. The branch is now internally
     inconsistent about it: `review_notes.md:36`, changed by this step, says
     the key file is "not provably the only on-disk copy during a run", and
     `AGENTS.md:109` says to treat an archived run directory as sensitive,
     while the scripts' own docstrings assert the opposite absolute. It is
     not a must-fix because these are internal maintainer-facing comments:
     every operator-facing surface (SKILL.md, README.md, AGENTS.md, the
     knowledge base) carries the scoped truth, no behaviour and no guard
     depends on the docstrings, and the launcher half of the sentence (the
     argv) is true.
   - **Fix:** scope them as the documents were scoped in Step 4: "the
     generator writes no key file; a stale `env.txt` from an older version
     is unlinked" / "the launcher passes the key by name and writes no key
     file; Vibe's DEBUG logs under the mounted `vibe/` home may capture the
     request headers", and change the test comment to "holds no key file".
   - **If we skip it:** the next maintainer reads the code's own docs and
     archives a run directory the knowledge base says to treat as sensitive.

## Nice to have

2. (Carried from round 1, still open.) `architecture.md:88` compresses the
   principle into an imprecision.
   (`.agents/summary/architecture.md:88`)
   - **What this is:** "it holds no key file, because the key stays in the
     host's `~/.mistral_key` and travels by name" — which reads as if the
     value never leaves the host, while the same page (:109, :121) and
     `review_notes.md:36` state that the launcher's and the container's
     environments hold it.
   - **Why it matters:** a principle page should not need its own page to
     correct it; R8's honesty requirement is met by the precise lines, so
     this is wording, not a false claim.
   - **Fix:** "on disk the key lives only in `~/.mistral_key`; the launcher
     holds the value in its environment and only the variable name enters
     the `docker run` argv".
   - **If we skip it:** one summary line stays blurrier than its neighbours.

3. (Carried from round 1, still open.) The sweep records do not say that the
   historical planning records still contain the old flow.
   (`implementation/plan.md:661-667`, `summary.md:457-462`)
   - **What this is:** the note says every `rg` hit "was classified", but it
     does not record that `.agents/planning/autonomous-pdd/**` (the prior
     run's design) and this run's own design/plan still describe
     `env.txt`/`--env-file` as history, so a later `git grep` for `env.txt`
     finds prose asserting the old flow with no note that it is a record.
   - **Why it matters:** the omission makes a future audit look like an
     oversight; one sentence in the Manager-owned records closes it.
   - **Fix:** add "the remaining `env.txt`/`--env-file` prose under
     `.agents/planning/**` is historical PDD record, deliberately
     unchanged" to the sweep note and the summary's judgement call.
   - **If we skip it:** the next reviewer re-performs this same
     classification.

4. (Carried from round 1, still open, with a precedent observation.) `uvx
   reuse lint` still exits 1 on the pre-existing foreign file, so the
   design's "must pass" is not met literally.
   (`REUSE.toml:14-21`; the file
   `.agents/planning/autonomous-pdd-prevent-ctx-window-exhaustion/rough-idea.md`)
   - **What this is:** 279/280; the one uncovered file is another run's
     record added by `2dbb978`, an ancestor of the branch point — I verified
     it is not on this branch, so the branch neither caused nor can be
     required to fix it. The implementer left it alone "because this step
     was not asked to touch" it.
   - **Why it matters, and the precedent:** the block the step edited
     already annotates two *other* runs' planning trees
     (`.agents/planning/2026-11-26-mistral-vibe-cli/**` and
     `.agents/planning/autonomous-pdd/**`), so one more entry for the
     prevent-ctx-window run follows the annotation's own established
     pattern rather than expanding scope — that is the one-line path to a
     green gate for the operator. If the repo owner prefers to keep it
     unannotated, the waiver is already documented in the plan and
     `summary.md`, and the final review should treat it as accepted rather
     than re-litigating it.
   - **Fix:** either add
     `".agents/planning/autonomous-pdd-prevent-ctx-window-exhaustion/**"`
     (or the single file) to the original-content annotation, or record the
     waiver as accepted for the final review.
   - **If we skip it:** the gate stays red on a file this branch never
     touched, and every future gate run re-prints the same single finding.

## Verdict

No blocker: the whole tracked tree agrees end to end about the key flow and
the run directory, every current-truth edit checks out against the code, the
REUSE.toml change is correct, minimal and non-regressing, the only red gate
is red on the base branch too, and the one should-fix is internal wording
whose operator-facing counterparts this step already fixed — a human can
merge this branch and owes it only a live `tests/run.sh --e2e-only` run.

Verdict: Ship
