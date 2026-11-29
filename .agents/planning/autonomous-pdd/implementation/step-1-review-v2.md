What this change does: Round 1 of the step 1 review, answered. The
precedence rules of `verdict.sh` are now pinned by three fixtures, the
verdict and no-findings patterns require column zero (a quoted or indented
"Verdict: Ship." no longer counts as an approval), and the plan's Step 4
guidance now tells the Manager prompt how to treat exit codes 0, 1, and 2.
The rebuttal is accurate: every claim it makes checks out.

## Findings

**Must fix:** none.

**Should fix:** none.

**Nice to have:**

1. **Commit messages drift from the agreed grammar**
   (`.agents/planning/autonomous-pdd/implementation/plan.md:L39-43`)
   - **What this is:** The working agreements say one commit per step with
     the grammar `PDD implementation step {m}`, and review commits named
     `PDD code review step {m} round {n}`.
   - **Problem:** The actual commits are `autonomous-pdd:  Skill scaffold
     and `verdict.sh`` (step) and `autonomous-pdd: step 1 review round 1`
     (review). Neither matches. Nothing breaks today; the grammar exists
     so the future Manager can reconstruct phases from `git log`.
   - **Fix:** Follow the agreed grammar from Step 2 onward. Do not rewrite
     the two commits already pushed to `origin/main` — the churn is worse
     than the drift.
   - **If we skip it:** Cosmetic; history stays greppable only by the
     current ad-hoc prefix.

## Round 1 confirmation, finding by finding

1. **Precedence rules untested** — Fixed. The three new fixtures pin the
   exact order of the final decision chain: contradictory review → `fix`;
   `Verdict: Ship.` with Must fix findings → `ship` (the fallback only
   decides without a verdict line, per R8); Must fix findings with
   `Looks good. Ship.` → `fix`. I checked that each reorder of the chain
   now fails at least one fixture.
2. **Speculative prefix tolerance** — Fixed, tighter than suggested, and
   the rebuttal is right that my edit was insufficient: dropping only the
   bullet/quote fragments would have left the leading-space tolerance, so
   the indented example would still have parsed as approval. Column-zero
   anchoring closes it. `BASH_REMATCH[1]` correctly carries the value now,
   and the `Must fix` label keeps its bullet and indent because the
   reviewer really writes it that way. Fixtures cover the indented,
   bulleted, and blockquoted verdict lines plus the indented-only file.
3. **Exit-code contract** — Adopted. Step 4's `manager-prompt.md.tpl`
   guidance now defines exit 0 (verdict), exit 1 (judgment fallback), and
   exit 2 (caller bug: stop cleanly, record, never approval or fallback).

## Verification

- Ran the suite myself after the changes: 39 checks, 0 failures.
- Hand probes: bold `**Looks good. Ship.**` → `ship` and bold
  `**Verdict: fix …**` → `fix` (bold tolerance still works at column zero);
  bulleted `- Looks good. Ship.` → exit 1; a UTF-8 BOM before a verdict
  line → exit 1 (safe direction, unchanged by this round).
- `make test` (5 suites) and `uvx reuse lint` (189/189) are reported green
  in the rebuttal; not re-run in this review.
- No new files without REUSE annotations: the review and rebuttal files
  fall under the planning glob added in the step commit.

Verdict: Ship.
Not checked: live `make test` and `uvx reuse lint` were not re-run here;
both are reported passing in the rebuttal.
