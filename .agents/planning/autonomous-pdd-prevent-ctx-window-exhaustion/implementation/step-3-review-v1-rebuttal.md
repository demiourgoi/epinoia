# Step 3, review round 1: rebuttal

Review: `implementation/step-3-review-v1.md` (`Verdict: fix 1`). All three
findings were accepted and fixed in the same commit as this rebuttal; none is
rejected.

## Must fix 1: a partial 1a could be committed as the design commit

Accepted, and fixed where the general rule lives rather than only in the
design-phase text — the review's own diagnosis: the exception existed only in
Phase 1 / Step 2, so Phase 0 / Step 1 still permitted the partial-1a commit and
in the agent file two MUSTs contradicted each other.

- `skills/autonomous-pdd/harness/vibe/manager-prompt.md.tpl`, Phase 0 step 3:
  after "then commit with that phase's message. Never discard them." the step
  now reads: "The design phase is the exception: delegations 1a and 1b share
  the single `PDD design for {{branch}}` commit, made only after 1b returns
  (Phase 1), so a dirty tree from an interrupted 1a stays uncommitted —
  re-delegate 1a, which appends, and never treat a partial 1a as a finished
  design."
- The same file, Phase 1: the sentence that restated the mid-1a case ("A dirty
  tree from an interrupted 1a is that instance's partial work: … the phase
  still commits once, after 1b") is gone, because the normative exception now
  lives in Phase 0 and the routing sentence that precedes it already says 1a
  is re-delegated ("1a is incomplete or never started, and re-delegating it is
  safe because honing appends Q/A pairs and research appends one file per
  topic"). One home for the exception per file, no restatement to drift.
- `skills/autonomous-pdd/harness/vibe/agents/pdd-manager.toml.tpl`, Step 1:
  the MUST now carries the carve-out in the same constraint: "… because the
  review budgets count rounds, not attempts. The design phase is the
  exception: delegations 1a and 1b share the single `PDD design for {{branch}}`
  commit, made only after 1b returns (Step 2), so a dirty tree from an
  interrupted 1a stays uncommitted — re-delegate 1a, which appends, and never
  treat a partial 1a as a finished design."
- The same file, Step 2: the equivalent restatement is deleted; Step 2 keeps
  the routing plus the existing MUST NOT ("You MUST NOT commit between 1a and
  1b, because the commit is the 'preparation complete' signal"), which now
  agrees with Step 1 instead of contradicting it.
- The review asked to keep the phrase "once, after 1b returns" intact so the
  existing assertion and the fixtures stay meaningful: it is untouched in both
  files and its assertion still passes.
- Tests (`tests/skills/autonomous-pdd/test-autonomous-pdd.sh`): two new
  assertions per manager file inside the `manager respawn protocol` group,
  line-bound as the rest of the group is:
  `is the exception: delegations 1a and 1b share the single` and
  `a dirty tree from an interrupted 1a stays uncommitted`, described as
  "$MANAGER_NAME excepts the design phase from the resume commit" and
  "$MANAGER_NAME leaves an interrupted 1a uncommitted". The group grows from
  45 to 49 assertions and the suite from 806 to 810.
- Golden fixtures: both manager fixtures regenerated with the documented
  "golden files" argument set and the `vibe/` subtree copied over
  `fixtures/golden-run/`; only `manager-prompt.md` and
  `agents/pdd-manager.toml` changed, and the two mermaid blocks are still
  byte-identical.
- The failing case from the review (session dies mid-1a, resume commits
  `PDD design for {branch}` with honing and research, Phase 1's first key then
  says both instances are done) is now impossible from the text: the resume
  rule itself forbids the commit, Phase 0's step still says to finish the work
  (1a is re-delegated onto the dirty tree, which appends), and only 1b's
  return produces the design commit.

Resulting precedence, stated once per file: the general resume rule commits an
interrupted round with that phase's message, except the design phase, whose two
delegations share one commit made after 1b. The mid-1a case (no design commit,
no `## Respawn log` line) routes to instance 1 exactly as C5 rule 2 says, and
the dirty tree is that instance's input, not a finished phase.

## Nice to have 2: the diagram ties the retirement check to single edges

Accepted and fixed: the two limit labels are now edge-agnostic, in both files
and byte-identical between them.

- `ST1 -- before each coder delegation: retire at
  {{max_coding_rounds_per_coder}} rounds --> C1[...]` (was "coder count at N:
  retire, spawn a fresh coder", which named the step-start edge only).
- `BAV -- yes: before each review, retire at
  {{max_review_rounds_per_reviewer}} rounds --> AR2[...]` (was "retire the basic
  instance at N", which named the basic-budget edge only).
- The four `marks a respawn point` patterns were updated in the same commit and
  their comment now records why the labels are edge-agnostic.
- No third annotation was added for `AR2`/`AAV`: "before each review" already
  covers every review delegation, including the advanced rounds and the final
  loop, and repeating the same rule on another edge would give it two homes in
  one picture — the failure mode the review's own fix warns about.

## Nice to have 3: `## Open findings` still showed the design-review-4 item as pending

Accepted and fixed in `summary.md` (planning file only): the
`design/detailed-design-review-v4.md` nice-to-have 1 entry now records its
resolution — closed in implementation step 3 by placement (the 1a/1b split in
the agent file's Step 2, the fresh final pair in Step 6), pinned by the
`manager respawn protocol` assertions — instead of ending "To be resolved
during implementation step 3".

## Verification

- `tests/run.sh`: `test-autonomous-pdd.sh` 810 tests / 0 failures (was 806;
  +4), `test-validate-skill.sh` 31/0, `test-compute-diff.sh` 33/0,
  `test-run-review.sh` 87/0; `tests/test-install.sh` 42/54, the recorded
  missing-`make` sandbox gap (unchanged).
- `uvx --cache-dir /workspace/.local/uv-cache ruff check`, `ruff format
  --check`, `mypy --python-version 3.11` over `skills/autonomous-pdd/scripts`:
  clean (no Python changed).
- Each changed assertion was proved able to fail for its own reason (mutate,
  run, restore; fixture comparison afterwards reports no drift):
  1. removing the design-phase exception from **both** files failed exactly the
     four new assertions plus the two manager golden comparisons (6 failures);
  2. the crossed mutation — prompt loses "is the exception", agent file loses
     "stays uncommitted" — failed exactly one new assertion per file (the
     prompt's "excepts the design phase" and the agent's "leaves an interrupted
     1a uncommitted"), which proves the two new assertions per file are
     independent and that neither file's assertion is satisfied by the other's
     text;
  3. reverting the prompt's coder label to the old edge-bound wording failed
     exactly that one `marks a respawn point` assertion, the byte-identical
     mermaid comparison and the prompt golden comparison, while the other three
     diagram patterns and every agent-file assertion passed.
- `git status --porcelain` after the fix shows only the five step-3 files plus
  this rebuttal and the planning updates; no review file was edited.
