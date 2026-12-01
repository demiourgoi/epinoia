Reviewer: pdd-reviewer-advanced

# Final review (round 2): the whole branch after round 1's fix

**Reviewed change.** Branch `autonomous-pdd-prevent-ctx-window-exhaustion`
from the baseline `b1a66d9` ("PDD project setup for
autonomous-pdd-prevent-ctx-window-exhaustion") to HEAD (`34856e5`, "PDD final
review round 1"): the PDD artifacts under
`.agents/planning/autonomous-pdd-prevent-ctx-window-exhaustion/` plus the
delivered change — the two run parameters (`max_coding_rounds_per_coder` 2,
`max_review_rounds_per_reviewer` 3) threaded through `scaffold_pdd.py`,
`gen_container_config.py`, `launch_container.py`, `run_config.py`; the reading
list, respawn limits and instance-respawn protocol in
`harness/vibe/manager-prompt.md.tpl` and the five agent templates; the
`## Respawn log` trace; the hermetic suite (872 assertions), the e2e suite,
the regenerated `fixtures/golden-run/` tree; `SKILL.md`, `README.md`,
`.agents/summary/*.md`, and the `REUSE.toml` annotation. This round's delta
is `34856e5` itself — round 1's fix (attribution by each review file's
`Reviewer:` first line) in the two manager templates, the reviewer template,
`gen_container_config.py`'s two scope strings, the design's disclosed
correction, 36 new hermetic assertions, and the four regenerated fixtures.
`git status` is clean.

**What this change does:** It bounds every subagent's context by retiring and
respawning instances at the two new limits, makes every respawn
reconstructable from disk (counters rebuilt from the review files plus
`git log`, retirements logged in summary.md), and — round 1's fix —
attributes each review file to the reviewer config named on its own first
line, instead of by arithmetic on the round number.

**Round 1's fix verified, not trusted.** I read the corrected rule 2 in both
manager templates against the design's C5 rule 2, the reviewer template's new
first-line MUST (rendered per variant — both golden fixtures carry their own
name), the corrected scope strings, and the design's C3, Testing-Strategy and
Error-Handling edits; they agree. The four shipping shapes come out right:
basic ships at round 1 (v1 basic, v2 advanced), basic ships at round 2
(v1-v2 basic, v3+ advanced), both loops exhaust (v1..floor(N/2) basic, the
rest advanced), and a resumed run (every file written under the fixed
templates carries the line; this run's own pre-rule files go to the labeled
split fallback with a mandatory judgement-call record — the residual risk
summary.md discloses). The identity line conflicts with nothing: `verdict.py`
keys on `verdict:` lines only (I read the parser and hand-ran it on
`step-2-review-v1.md` / `-v2.md` with and without the line prepended —
`ship`/`fix` unchanged; the new test group pins it), no other tool consumes
review files, and the e2e suite asserts nothing about a review file's first
line. The old formula is gone from the delivered files: my sweep for
`n at most`, `larger n`, `applying that split`, `the first floor(n/2) rounds`
matches only the test's own assertions and this branch's review trail. Gates
at HEAD: hermetic suite 872/0 (byte-for-byte golden comparison and the
byte-identical manager mermaid included), ruff/format/mypy clean,
validate-skill 0/0, reuse lint 299/299 REUSE 3.3; `test-install.sh` 42/54 is
this sandbox's missing `make` (verified absent), not a regression. A
regression fails real tests, not the golden comparison only: I restored the
old attribution bullet in `manager-prompt.md.tpl` myself and the suite failed
exactly the seven new attribution assertions against the fresh render plus
that file's golden comparison (8 failures, no agent-file assertion tripped);
the template was restored byte-identically and the tree is clean again.

## Findings

### Should fix

1. **No test sees the author line a live review actually produces**
   (`tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh:232-241`)
   - **What this is:** Round 1's fix rests on one marker: every review file's
     first line names the reviewer config that wrote it. The hermetic suite
     proves the rendered templates *demand* that line, and the golden
     fixtures prove the rendered text. The e2e suite is the only test that
     sees review files a real model wrote, and it runs `verdict.py` over each
     one without ever looking at the first line.
   - **Problem:** Nothing fails if a live reviewer ignores the MUST and
     writes a markerless review. Concrete case: a live run at the documented
     budgets (`max_impl_step_review_rounds` 5, limit 3) where the basic review
     ships at v1 and the advanced reviewer writes v2 without the line — the
     Manager's reconstruction falls back to the numbering split, counts v2 as
     basic, and advanced's counter misses its limit, so one advanced instance
     serves 4+ review rounds. That is the exact harm round 1 documented
     (wrong retirement times, false `## Respawn log` counts), returning
     through the live path with every gate green. A template regression is
     caught hermetically; model non-compliance with a correct template is
     caught by nothing.
   - **Fix:** One assertion inside the existing review-files loop:
     `assert_file_grep '^Reviewer: pdd-reviewer-(basic|advanced)$' "$REVIEW"
     "the live review names the reviewer config that wrote it"`. At the
     suite's budgets (1/1/1, floor(1/2)=0) every produced review is the
     advanced config's, so pinning `pdd-reviewer-advanced` is also correct;
     the shape check is the minimal guarantee.
   - **If we skip it:** The branch's central guarantee — counters exactly
     reconstructable from the review files — is witnessed only as
     instruction text. A live run can break it silently, and the first signal
     is a wrong retirement read out of summary.md after the fact.

### Nice to have (optional — excluded from the fix list)

2. **Optional — the budgets bullet still states the split without the
   early-ship qualifier** (`skills/autonomous-pdd/harness/vibe/manager-prompt.md.tpl:38-41`;
   `skills/autonomous-pdd/harness/vibe/agents/pdd-manager.toml.tpl:50-53`)
   - **What this is:** Both manager files summarize the per-step budget as
     "the first floor(n/2) with the basic reviewer, the rest with the
     advanced reviewer". The same fix taught the reviewer scopes the precise
     form — "at most floor(n/2) rounds, stopping as soon as a review ships" —
     so this is now the only delivered sentence that names round ranges by
     config without that qualifier.
   - **Problem:** It is a budget summary, not an attribution rule, and
     Phase 4 / Step 5 plus rule 2 override it in the same file. But a fresh
     Manager instance reading the bullet alone would expect exactly floor(n/2)
     basic rounds and could route a post-ship round 2 back to the basic
     reviewer when floor(N/2) >= 2 — the same misreading round 1's finding
     was about.
   - **Fix:** One word — "at most the first floor(n/2) with the basic
     reviewer" (or drop the parenthetical) — and regenerate the two manager
     golden fixtures in the same change.
   - **If we skip it:** The imprecision stays in the most-read line of both
     manager files, and a future edit can widen the gap between the summary
     and the operative rules.

Not checked: the live `--e2e` suite itself — Docker is missing in this
container (no `docker` binary, no socket), the standing limitation recorded
in every round. Its assertions were verified against the launcher's rendered
values, rule 7's line format, and the suite's own helper patterns; the
assertion proposed in finding 1 is the one that would run there.

Verdict: fix 1.
