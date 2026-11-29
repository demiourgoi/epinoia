What this change does: Round 2 of the step 3 review, answered. The
`scaffold_pdd.py` duplication is gone — one local `run_git` helper with
the same decode policy as `create_project.py`, and all four git calls in
the script use it. The commit grammar is honored: the implementation
closure is `PDD implementation step 3` and the review artifacts are
`PDD code review step 3 round 2`, with the plan recording that the
round-1 fixes and the quality gates landed in the pushed, ad-hoc-named
`attend` commit, which was not rewritten.

## Round 2 confirmation, finding by finding

1. **Commit grammar** — Fixed. The Step 3 notes now state where the
   round-1 fixes landed and that the pushed commit is not rewritten, and
   both new commits use the agreed grammar exactly
   (`PDD implementation step 3`,
   `PDD code review step 3 round 2`).
2. **The duplicated git calls** — Fixed. The refactor collapses
   `default_project_repo`, the branch-name check, the work-tree check,
   and the branch check onto the helper. I checked the one call that
   changed mode — `check-ref-format` went from byte capture to
   `text=True, errors="surrogateescape"` — and it only reads the return
   code, so there is no behavioral drift. The `cwd=` switch replacing
   `git -C` is equivalent for these read-only queries.

## Findings

None. The refactor is behavior-preserving, the grammar commitments are
met, and the plan records the history honestly. The Step 3 checkbox in
the plan is still open — correct, per the working agreement it awaits
the supervisor's confirmation, which this round unblocks.

## Verification

- Ran the suite myself: 176 checks, 0 failures.
- Ran the quality gates myself: `make lint typecheck` — ruff check,
  ruff format --check, and mypy all pass on the refactored script.
- The wrong-branch, non-repository, and non-UTF-8 fixtures from earlier
  rounds all run in the suite and pass against the refactored code.
- `make test` (full) and `uvx reuse lint` are reported green in the
  rebuttal; not re-run in this review.

Verdict: Ship.
Not checked: the full `make test` sequence and `uvx reuse lint` were not
re-run here; both are reported passing in the rebuttal.
