What this change does: Round 1 of the step 5 review, answered. The
launcher now passes all four resolved `GIT_AUTHOR_*`/`GIT_COMMITTER_*`
values unconditionally (closing the config-scope hole), checks for a
missing `git` beside the missing-docker check, and refuses to launch
with parameters the run directory was not generated for: the generator
writes a host-only `params.json` beside `env.txt` and the launcher
compares the branch, the three budgets, and the read-only paths. The
suite grew to 588 checks.

## Round 1 confirmation, finding by finding

1. **Identity scope hole** — Fixed and verified end to end.
   `identity_env` drops the `!= "clone"` conditions and passes both
   resolved fields always, with the comment explaining exactly why (the
   clone may have resolved them from a scope the container cannot see).
   I re-ran my round-1 XDG probe: with the identity only in
   `$XDG_CONFIG_HOME/git/config`, the docker argv now carries
   `GIT_AUTHOR_NAME=XDG User` and the other three values, so the
   Manager's first commit survives even though `~/.config` is not
   mounted. The suite adds the same scenario as a fixture, the per-field
   mix is now a positive assertion for both fields, and the main
   construction case asserts the four `GIT_*` argv values — the
   previously pinned risky behavior is gone.
2. **Missing `git`** — Fixed: `shutil.which("git")` → exit 3 with
   `git is required`, beside the docker check, with a test that has
   docker present and git absent.
3. **Parameter drift** — Fixed with the suggested shape: the generator
   writes `params.json` (branch, three budgets, read-only paths) as an
   unmounted sibling of `vibe/` — the suite asserts it exists and is
   NOT inside the mounted subtree — and the launcher exits 2 naming the
   field and both values. I verified the drift case by hand (launching
   with `--max-design-review-rounds 9` against a default-generated run
   directory refuses with a precise message); the suite covers drifted
   budget, branch, read-only paths, and a removed record. The plan
   records the `params.json` addition to the R6 run-directory layout
   and the round; the comparison is order-strict on the read-only
   paths, which is correct because the rendered mount list is
   order-sensitive.

## Findings

None. A run directory generated before this change lacks `params.json`;
the launcher handles that loudly (exit 2 with the re-run hint), so the
upgrade path is safe.

## Verification

- Ran the suite myself: 588 checks, 0 failures.
- Ran the quality gates myself: ruff check, ruff format --check, and
  mypy — clean on all seven source files.
- Hand probes: the XDG-identity launch passes the four `GIT_*` env vars
  to `docker run`; a drifted budget is refused with the field named.
- `make test` (full) and `uvx reuse lint` (224 files) are reported green
  in the rebuttal; not re-run in this review.

Verdict: Ship.
Not checked: a real `docker run` against the Step 6 image (no image
exists yet; Step 8 verifies it); `uvx reuse lint` was not re-run.
