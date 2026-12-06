Reviewer: implementing agent (post-hoc ponytail review; not an independent
reviewer instance — see the summary's process note)

What this change does: step 2 ships the workflow definition
(`workflow/workflow.yml`) and the three persona files.

Findings: one, from design review round 1, in this step's files — a verdict
token quoted in prose could satisfy `contains('VERDICT: READY')` and ship
unreviewed code, and the same for `DONE` ending the implementation phase
early (round 1 finding 5). Fixed: every verdict prompt and the reviewer
persona's reply discipline now require the token to appear exactly once,
only as the final line, and the implementation-step prompt does the same
for `DONE`. The residual risk (prompt-level, not parser-level enforcement)
is recorded in design review round 2.

Checked after the fix: the loop conditions still guard `exit_code`,
`stdout_truncated`, and `timed_out` before honoring the token; the round
counters still derive from the artifacts on disk; the caps still compare
against the budget inputs; the gate wiring is unchanged; spec-kit's
`validate_workflow` still accepts the definition; and the hermetic suite's
workflow group is green (95/95).

Verdict: Ship.
