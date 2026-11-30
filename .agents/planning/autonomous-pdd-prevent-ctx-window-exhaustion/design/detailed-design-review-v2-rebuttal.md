# Rebuttal to design review round 2

Rebuttal to `design/detailed-design-review-v2.md` (`Verdict: fix 1, 2, 3,
4, and 5`). The revision under review is archived verbatim as
`design/detailed-design-r2.md`; the canonical `design/detailed-design.md`
has been revised in place. All five must-fix findings are fixed, and both
optional wording items (6, 7) are fixed as well. No finding is rejected.

## Must fix

1. **Coder counter's fix-round event not closed under exhaustion / judgment
   fallback — FIXED.** C5 rule 2 now defines the fix-round event by the
   delegation's artifact, which is 1:1 with coder fix delegations and
   reconstructable from disk: C = +1 per `PDD implementation step {m}`
   commit **plus +1 per existing `implementation/step-{m}-review-v{n}-rebuttal.md`
   or `summary-review-v{n}-rebuttal.md`** (committed or merely dirty in the
   working tree). Every fix+rebuttal delegation writes exactly one such
   rebuttal — the Manager prompt's phases 4-5 and the coder template's
   step 2 require it also for rejected findings — so the event set is now
   closed: a budget-exhausted final round writes no rebuttal (not counted,
   matching the delegation reading), a `verdict.py` exit-1 round that the
   judgment fallback decides as fix *does* write one (counted, closing the
   fallback hole), and a failed/empty delegation writes none (not counted).
   `verdict.py` is no longer part of C's reconstruction at all. The Error
   Handling row's "counter unaffected on exhaustion" is now true under the
   single remaining reading, and the reviewer's concrete case (5 fix rounds
   at budget 5, limit 2 → 5 delegations, not 6) reconstructs exactly.

2. **No stated subtraction between run totals and the reset counter —
   FIXED.** One sentence added to C5 rule 2: rule 2's counts are per-run
   totals; the since-last-respawn value that rule 3 compares against the
   limit is `run_total − (sum of rounds recorded for retired instances of
   that config in the `## Respawn log`, C5 rule 7)`, so the respawn log is
   part of the counter state on resume. Rule 7's cross-check now composes
   correctly, and the reviewer's concrete case (limit 2, interruption after
   step 2's implement: run_total = 3, logged retired rounds = 2, since-last =
   1, ordinal = 1 + floor(3/2) = 2 continuing the sequence) gives the same
   retirement decision as the uninterrupted session. The Error Handling
   resume row states the same formula.

3. **Architect 1a→1b split unauditable — FIXED.** C5 rule 7 now covers the
   architect explicitly: one architect round = one delegation, and at the
   1a→1b boundary the Manager appends
   `- pdd-architect instance 1 retired after 1 round(s)` to the
   `## Respawn log` (the line is appended when 1a returns, so it is visible
   as a dirty change on resume, and it rides the `PDD design for {branch}`
   commit). The e2e respawn-trace assertion now requires the `pdd-architect`
   line in every live run — the split is unconditional, so the line is
   deterministic — in addition to the final-review `pdd-coder` /
   `pdd-reviewer-advanced` pair. A run that collapses 1a+1b into one
   delegation now fails the e2e assertion instead of passing green.

4. **Hermetic assertion stronger than the architect component — FIXED.**
   C3's architect bullet now puts the key in the template: the two-instance
   note in `pdd-architect.toml.tpl` states that instance 2 may assume
   preparation is complete once the `PDD design for {branch}` commit (or
   the `pdd-architect` respawn-log line) exists. The Testing Strategy's
   assertion ("the architect file contains the two-instance note keyed on
   the `PDD design for {branch}` commit") now matches the component
   description exactly.

5. **Interrupted-mid-1a misrouting — FIXED.** The architect split no longer
   keys on file presence. C5 rule 2's architect bullet now reads: no
   `PDD design for {branch}` commit → if the `## Respawn log` contains no
   `pdd-architect instance 1 retired` line (committed **or** dirty), spawn
   instance 1 (1a incomplete or never started — re-delegating 1a is safe
   because honing appends Q/A pairs and research appends one file per
   topic); if the line is present but the commit is not, spawn instance 2
   (1a done, 1b interrupted; phase 0 finishes and commits 1b's work as the
   design commit). The reviewer's concrete case (dirty `idea-honing.md`
   with Q1-Q3, one research file, no log line, no design commit) now routes
   to instance 1 and the missing questions get asked. The Error Handling
   resume row references the same marker.

## Nice to have (both fixed)

6. **Prompt-file anchor and double home for the D4 list — FIXED.** C3 now
   names the real anchors: in the four agent templates the list goes after
   the existing "Read `{project_dir}`/summary.md first" line; in
   `manager-prompt.md.tpl` (whose Basic context has no such line) it goes
   after the "Project parameters: {{project_dir}}/summary.md" line. The
   list has a single home per file (Basic context); the previous
   "Phase details carry the same list" sentence is removed.

7. **Rule 7 had no commit vehicle for the final-review fresh pair — FIXED.**
   Rule 7 now states: the final-review fresh pair's two lines are appended
   at loop start and ride the first `PDD final review round {n}` commit.

## Not changed

- The reviewer's "checked and found sound" list stands, including the
  reviewer counter R's closure, the threading table, the grammar-only
  respawn log, and the e2e env-dump assertions.
- The harness-contract caveat (`agents_spawn` fresh-context semantics) is
  unchanged: treated as contract in Appendix A, exercised only by `--e2e`.
