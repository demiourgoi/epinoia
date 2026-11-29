# Rebuttal — detailed-design review v3 (Mistral Large 4)

Finding-by-finding response to `detailed-design-review-ml4-v3.md`. The
round-3-reviewed design is preserved unchanged as
`design/detailed-design-r3.md`; the fix lands in `detailed-design.md`.
This round's verdict was Ship with a single nice-to-have; the parallel
GLM round 3 returned Ship with zero findings (nothing to rebut there).

1. **One stale hint in the error table** — Accepted. The row for an
   existing `{checkout_root}` still carried the round-2-era parenthetical
   "(same-parameter rerun = resume…)", contradicting the corrected resume
   contract elsewhere in the design. The row now mirrors R3 step 1's hint
   exactly: not a repo or wrong branch → fix the parameter or remove the
   directory; dirty with `{checkout_root}.run/` present → interrupted
   run, resume via the launcher only (R8 "Resume"); dirty otherwise →
   commit or stash first.

Both round-3 verdicts are Ship with no must/should findings. The design
loop is closed; the next phase is the implementation plan.
