Reviewer: implementing agent (post-hoc ponytail review; not an independent
reviewer instance — see the summary's process note)

What this change does: step 1 ships the shared helpers (`run_config.py`,
`git_identity.py`) and the scaffold that creates the PDD tree, `summary.md`,
and the `run-context.md` step contract.

Findings: two, both from design review round 1, in this step's files — the
scaffold's hardcoded `/workspace` duplicating `CONTAINER_CHECKOUT`
(round 1 finding 6) and the unused `CONTAINER_SKILLS` constant; the odd
`"spec-kit workflow " + "autonomous-pdd-spec-kit"` string concatenation in
`render_summary` was also flagged in the same pass. All three are fixed and
verified: the constant is imported from `run_config.py`, the dead constant
is gone, and the concatenation is a single literal.

Checked after the fixes: the scaffold's guard order (persona presence
before any git or filesystem work), the validation-before-side-effect
property, the run-context content against the shipped workflow (artifact
names, commit grammar, verdict contract), and the hermetic suite's scaffold
group (95/95 green).

Verdict: Ship.
