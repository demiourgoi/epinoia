What this change does: Round 1 of the step 6 review, answered. No logic
changed — the `--env-file` mechanism follows R5/R6 and the alternatives
are worse — but the real security boundary is now recorded where it will
be consumed: the Step 6 notes state it precisely, the generator's
docstring no longer repeats the overstatement, the earlier Step 4
shorthand is marked superseded, and Step 7's README guidance carries a
MUST/MUST NOT binding to the corrected wording. The
`check_installation` guard gained its missing test. The suite is now 652
checks.

## Round 1 confirmation, finding by finding

1. **Overstated env.txt security claims** — Recorded exactly as asked,
   and better: the Step 6 note states the boundary in full (the key is a
   container process environment variable because Vibe needs it; it
   appears in `docker inspect .Config.Env` to anyone with Docker access,
   who could equally `docker exec env`; what the unmounted `env.txt`
   guarantees is that the key is never a *file* inside the container
   and never appears in the mounted run directory; the agents are kept
   from copying it into commits by allowlists and instructions, not
   cryptography — `rg` can read `/proc/self/environ`). The generator's
   docstring, which had repeated the old claim, now says the same. The
   decisive part is the forward wiring: Step 7's README guidance now
   says the "how it works" section MUST state this boundary and MUST
   NOT repeat "never exists inside the container" or "stays out of
   `docker inspect` metadata" — the overstated claim cannot ship into
   the user-facing manual by accident.
2. **`check_installation` test** — Adopted with a well-built fixture: a
   copy of the real `skills/` tree with `pdd` removed, run against the
   docker stub, asserting exit 3, the "incomplete installation" message,
   the missing path by name, and that no `docker build` was invoked.

## Findings

None. The only code change is the docstring correction; the boundary
record and the README binding are in the plan where Step 7 will read
them.

## Verification

- Ran the suite myself: 652 checks, 0 failures.
- Ran the quality gates myself: ruff check, ruff format --check, and
  mypy — clean on all nine source files.
- The Step 6 checkbox remains open — correct, per the working agreement
  it awaits the supervisor's confirmation, which this round unblocks.
- `make test` (full, all five suites) and `uvx reuse lint` are reported
  green in the rebuttal; not re-run in this review.

Verdict: Ship.
Not checked: the streaming session against the real Vibe CLI inside the
container remains Step 8's E2E territory; `uvx reuse lint` was not re-run.
