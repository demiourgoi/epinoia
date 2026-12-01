# Rebuttal to summary-review-v1.md (final review round 1)

**Verdict answered:** `fix 1`. Nothing is rejected: the must-fix finding and
both optional findings are fixed.

**Direction chosen for must fix 1.** The review offered two ways to make the
loop and the reconstruction agree. I took (b), the artifact: every review
file's first line now names the reviewer config that wrote it, and the
Manager's rule 2 reads the counter off that line instead of off an index.
Reason: (a), pinning the advanced loop to `floor(N/2)+1 .. N`, leaves holes in
the numbering, and holes break rule 6's own handover ("at minimum
`<stem>-v{n-1}-rebuttal.md` before writing round n" — after a basic ship at
v1 the advanced round would be v3, whose `v2-rebuttal.md` never exists) and the
commit grammar's `round {n}`, so it would have needed a second correction to
rule 6 and to both loop texts. The author line keeps the numbering continuous
and makes the attribution a fact on disk rather than an arithmetic claim.

## Must fix 1 — reviewer respawn counter attributed by an index formula

**Fixed.** Attribution is now decidable from the review file itself.

**The contract.** Each review file (`*-review-v{n}.md`, in every loop) opens
with one line: `Reviewer: pdd-reviewer-basic` or
`Reviewer: pdd-reviewer-advanced`. Two homes, one each:

- Written: `skills/autonomous-pdd/harness/vibe/agents/pdd-reviewer.toml.tpl`,
  Step 5's first constraint — "You MUST make the file's first line exactly
  `Reviewer: {{reviewer_name}}`" — so each rendered variant demands its own
  identity (``Reviewer: pdd-reviewer-basic`` in the basic file,
  `pdd-reviewer-advanced` in the advanced one) and states why the round
  number cannot do the job.
- Read: rule 2's reviewer bullet in both manager files
  (`manager-prompt.md.tpl`, `agents/pdd-manager.toml.tpl`, same wording in
  both): reconstruct R by listing the review files and reading each one's
  first line, attribute each file to the config that line names, "in every
  loop and at every round number", and never derive the author from `n`,
  because the advanced loop continues the basic loop's numbering.

**The fallback, and why it is only a fallback.** A review file without the
line predates the rule (this run's files do). Such a file is counted by the
numbering split and *recorded* — the rule says to record the attribution plus
the missing line in `summary.md` as a judgement call, because the split cannot
separate a basic round from an advanced round that continued the numbering.
That is the honest reading the review's option (b) asked for: the split is
demoted from "the rule" to a labeled legacy path, so no live Manager can
believe it is authoritative.

**Every place that stated the old attribution now agrees:**

| Place | Change |
| --- | --- |
| `design/detailed-design.md` C5 rule 2 (the source of the wrong rule) | rewritten: author line, why arithmetic fails (with this run's own case as the example: `max_impl_step_review_rounds = 5`, basic ships at round 1, round 2 is the advanced reviewer's while `floor(5/2) = 2` would say basic), fallback + judgement call |
| same file, C3 reviewer bullet | Step 5's author-line requirement recorded |
| same file, Testing Strategy | says what pins the attribution from both sides |
| same file, Error Handling resume row | "reviewer: the author line of each review file" |
| `manager-prompt.md.tpl` rule 2 | author-line attribution, continuation argument, fallback |
| `agents/pdd-manager.toml.tpl` Step 1 Counters | the same wording |
| `agents/pdd-reviewer.toml.tpl` Step 5 | requires the line |
| `gen_container_config.py` `REVIEWER_VARIANTS` | the two `reviewer_scope` strings said "the first floor(n/2) rounds of each step" for basic and "late code-review rounds" for advanced; they now say "at most floor(n/2) rounds, stopping as soon as a review ships" and "the rounds after its basic loop ships or runs out" |
| `tests/skills/autonomous-pdd/test-autonomous-pdd.sh` | 14 manager-file assertions + 4 reviewer assertions + 2 scope assertions (below) |
| `fixtures/golden-run/{manager-prompt.md, agents/pdd-manager.toml, agents/pdd-reviewer-basic.toml, agents/pdd-reviewer-advanced.toml}` | regenerated with the "golden files" argument set; a fresh render is byte-identical |

This is the one design edit this branch makes outside its design-review trail,
and I am saying so explicitly: the canonical file
`design/detailed-design.md` was revised in place for the counter definition
only, as the delegation allows. The archived revisions (`-r1..-r3.md`) and the
four review rounds are untouched.

Nothing else in the repo states the attribution: `rg 'n at most|larger n|
applying that split'` over the tree now matches only the test's own assertions
and comments, and `SKILL.md`, `README.md` and `.agents/summary/*.md` never said
how a round is attributed (they describe the loops and the per-config
counters, which are unchanged). No doc edit was needed, so none was made.

**Assertions (hermetic).** In the `manager respawn protocol` group, per manager
file: attribution by the author line; the basic identity; the advanced
identity; "never derive the author from n"; and three absence checks —
`with n at most`, `step reviews with`, `applying that split` — which are what
fails if the old index formula is restored in either file. In the `respawn
protocol` group, per reviewer variant: its own identity as the first line, and
the reason. Two more pin the corrected scope sentences. A new verdict group
(`approval: reviewer author line does not change the verdict`) proves the new
mandatory first line changes no verdict in either direction (`ship` stays
`ship`, `fix` stays `fix`) — checked by hand against the real files first
(`step-2-review-v1.md` → `ship`, `-v2.md` → `fix`, identical with the line
prepended) and now pinned in the suite.

**Proof that the old rule misattributes and the new one does not.** This
branch's step 2 is the review's own failing case: the basic loop shipped at
`implementation/step-2-review-v1.md` (`Verdict: Ship.`), and `plan.md` records
round 2 and round 3 as "(advanced Reviewer, …)", so v2, v3 and v4 are the
advanced reviewer's. Applying both rules to those four rounds
(`max_impl_step_review_rounds = 5`, allocation `floor(5/2) = 2`):

```
old rule (round number only):
  v1 -> pdd-reviewer-basic      (ok;      real author pdd-reviewer-basic)
  v2 -> pdd-reviewer-basic      (WRONG;   real author pdd-reviewer-advanced)
  v3 -> pdd-reviewer-advanced   (ok)
  v4 -> pdd-reviewer-advanced   (ok)
new rule (each file's first line): all four correct
counter after step 2:  real basic 1 / advanced 3
                       old  basic 2 / advanced 2
retirement at limit 3: real advanced instance retires after 3 rounds
                       old rule: no retirement at all
retirement at limit 2: real basic: no retirement
                       old rule: basic "retires after 2 round(s)" (it served 1)
```

So both harms the review names are reproduced: the basic counter is inflated
by one step review and the advanced counter deflated by one, which is one
missed retirement per early-ship step at the default limit and a false
retirement plus a false `## Respawn log` count when the limit is below the
basic allocation.

**The assertions catch a regression.** Seven mutations, each applied to the
shipped file, suite run, file restored byte-identically
(`.local/final-review-r1/mutate_and_check.py`, gitignored):

| Mutation | Failures |
| --- | --- |
| old rule-2 bullet restored in `manager-prompt.md.tpl` | 8: the 7 attribution assertions + the `manager-prompt.md` golden comparison; no agent-file assertion failed |
| the same in `pdd-manager.toml.tpl` | 8: the 7 + its golden comparison; no prompt assertion failed |
| the reviewer identity hard-coded to `pdd-reviewer-advanced` | 2: the basic variant's author-line assertion + its golden comparison (the advanced variant still passes, so the pair is what pins per-variant identity) |
| basic scope reverted to "the first floor(n/2) rounds" | 2: the scope assertion + the basic golden comparison |
| handover item 9 reworded (the nine-item count still reads 9) | 2: the item-9 assertion + the golden comparison (optional 2) |
| fresh-instance sentence loses ", never from conversation." | 2: the tail assertion + the golden comparison (optional 3) |
| … loses "; reconstruct your state from" | 6: both reviewer variants' sentence and count assertions + both golden comparisons (the reviewer template feeds two files) |

## Optional 2 — the nine-item count is not scoped to the reading list

**Fixed** with the reviewer's cheaper alternative, in the existing
per-rendered-file loop: `assert_file_grep '^  9\. The codebase summaries'` for
each of the six rendered files, which bounds the list at its last item, so a
truncated list or a replaced item fails even while the count still reads 9.
Mutation evidence in the table above.

## Optional 3 — the fresh-instance sentence is pinned only up to "mid-run"

**Fixed** wider than proposed, because the tail sits on the template's second
line: the sentence assertion and the once-only count now run to
`…; reconstruct your state from` (the review's suggestion), and a third
assertion per rendered file pins the second line itself,
`these files and \`git log\`, never from conversation`. Mutation evidence in
the table above.

## Gates run in this round

| Command | Outcome |
| --- | --- |
| `tests/skills/autonomous-pdd/test-autonomous-pdd.sh` (via the executable suite wrapper) | 836 → **872 tests, 0 failures** |
| `/workspace/tests/run.sh` (the `make test` recipe; `make` is not installed here) | validate-skill 31/0, autonomous-pdd **872/0**, compute-diff 33/0, run-review 87/0; `test-install.sh` 42/54 on the missing `make` (the pre-existing sandbox gap) |
| `uvx --cache-dir /workspace/.local/uv-cache ruff check skills/autonomous-pdd/scripts` | exit 0, "All checks passed!" |
| `uvx --cache-dir … ruff format --check skills/autonomous-pdd/scripts` | exit 0, "10 files already formatted" |
| `uvx --cache-dir … mypy --python-version 3.11 skills/autonomous-pdd/scripts` | exit 0, "no issues found in 10 source files" |
| `python3 .agents/skills/agent-sop-author/validate-skill.py skills/autonomous-pdd` | exit 0, 0 errors / 0 warnings |
| `uvx --cache-dir … --from 'reuse[charset-normalizer]' reuse lint` | exit 0, REUSE 3.3, `<n> / <n>` files compliant (the count grows with every artifact; read from `.local/step6-demo/evidence/gates.txt`) |
| golden fixtures | regenerated from a fresh render with the "golden files" argument set; only the four files whose templates changed differ |
| step-6 wiring demo (`run_demo.py`, `negative_control.py`, `verify_notes.py`) re-run against the fixed templates | 87 checks / 0 failures; control 60 checks / 3 expected failures; verifier 121 claims / 0 failures |

The live `--e2e` suite was not run: Docker is missing in this container (no
`docker` binary, no socket), the standing limitation. Nothing about the new
author line changes what the e2e suite asserts, and its step-review rounds —
at both limits 1, where the basic reviewer is never spawned — would now have to
carry the line, which the reviewer template requires of every round.

**Files changed:** `skills/autonomous-pdd/harness/vibe/{manager-prompt.md.tpl,
agents/pdd-manager.toml.tpl, agents/pdd-reviewer.toml.tpl}`,
`skills/autonomous-pdd/scripts/gen_container_config.py`,
`tests/skills/autonomous-pdd/test-autonomous-pdd.sh`, the four regenerated
fixtures, `design/detailed-design.md`, `implementation/plan.md`, `summary.md`
and this file. `git status --porcelain` shows nothing else (plus the Reviewer's
own untracked `summary-review-v1.md`, which I did not touch).
