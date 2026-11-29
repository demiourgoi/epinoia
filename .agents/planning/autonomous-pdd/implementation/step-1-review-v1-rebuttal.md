# Rebuttal — step 1 review v1

Finding-by-finding response to `step-1-review-v1.md`. Findings 1 and 2 (the
review's verdict) are fixed; finding 3 is adopted. Changes are in
`skills/autonomous-pdd/scripts/verdict.sh`,
`tests/skills/autonomous-pdd/test-autonomous-pdd.sh`, and the plan.

1. **The precedence rules are not tested** — Accepted. Added three fixtures
   that pin the order: a contradictory review (`Verdict: Ship.` plus
   `Verdict: fix 1 first.`) prints `fix`; `Verdict: Ship.` with numbered
   Must fix findings prints `ship` (the fallback only decides when no
   verdict line exists, per R8); Must fix findings plus `Looks good. Ship.`
   prints `fix`.

2. **Speculative prefix tolerance widens approval** — Accepted, with the
   suggested edit tightened. Removing the bullet/blockquote fragments alone
   leaves the leading `[[:space:]]*`, so the indented example cited in the
   finding would still count as a verdict. The verdict and no-findings
   patterns now require column zero (`^verdict…`, `^looks…`), which closes
   the indented case and the bullet and blockquote forms; the `Must fix`
   group label keeps its bullet and indent tolerance because the reviewer
   really writes it that way. `BASH_REMATCH[1]` now carries the value.
   Off-format reviews exit 1 into the Manager's judgment fallback. New
   fixtures cover indented, bulleted, and blockquoted verdict lines, and an
   indented-only file.

3. **Pin the exit-code contract for the Manager before Step 4** — Accepted.
   Step 4's `manager-prompt.md.tpl` guidance now requires the prompt to
   state: exit 0 carries the verdict, exit 1 triggers the judgment fallback,
   and exit 2 is a caller bug — stop cleanly and record it; never treat it
   as approval or as fallback input.

Validation after the fixes: the suite passes (39 checks), `make test`
passes (5 suites), and `uvx reuse lint` reports 189/189 files compliant.

All findings addressed; a confirmation round (`step-1-review-v2.md`) is
requested.
