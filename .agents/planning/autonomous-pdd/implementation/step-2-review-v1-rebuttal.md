# Rebuttal — step 2 review v1

Finding-by-finding response to `step-2-review-v1.md`. Findings 1–3 (the
review's verdict) are fixed; the Nice-to-have is adopted. The step commit was
amended to the agreed message (`PDD implementation step 2`).

1. **The untracked copy overwrites files tracked in the checkout** — Accepted.
   `copy_untracked_files` now checks the destination index
   (`git -C "$dest" ls-files --error-unmatch -- "$rel"`) before each copy and
   skips the path with a stderr warning when the branch tracks it; a failed
   destination-directory creation also exits 2 instead of leaking a bare
   coreutils status. New fixture: an untracked `notes.txt` on the source
   `main`, tracked with different content on `feature/collision`; the
   checkout keeps the committed content, the warning names the path, stdout
   stays only the checkout path, and the working tree stays clean.

2. **The commit message ignores the grammar** — Accepted. The local step
   commit (not pushed) is amended to `PDD implementation step 2`; this
   round's review and rebuttal are committed as
   `PDD code review step 2 round 1`.

3. **Three risky branches have no test** — Accepted.
   a. Remote URL: a `file://` source test covers the required
      `--checkout-root`, the skipped dirty check (the source is modified and
      the clone still succeeds from the committed content), and the skipped
      untracked copy.
   b. Identity mix: both directions (clone name plus email parameter, clone
      email plus name parameter) succeed; the exit-3 messages name only the
      actually missing field.
   c. Submodules: a two-repo fixture with a second submodule commit and a
      parent branch pointing at it; the clone plus the post-switch
      `submodule update` lands the submodule at the target branch's commit.
      The fixture allows the file protocol explicitly for the hermetic clone.

4. **A rerun after a successful copy trips the script's own dirt** — Adopted.
   The dirty hint now says that copied untracked files count and that the PDD
   setup commit (the next SOP step) clears them; the suite asserts both
   clauses.

Validation after the fixes: the suite passes (117 checks), `make test`
passes (5 suites), and `uvx reuse lint` passes with the planning glob
covering this rebuttal.

All findings addressed; a confirmation round (`step-2-review-v2.md`) is
requested.
