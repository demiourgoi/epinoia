# Rebuttal — step 3 review v1

Finding-by-finding response to `step-3-review-v1.md`. All four Should-fix
findings are fixed and the Nice-to-have is adopted; the supervisor also
directed the Python quality gates into the testing targets.

1. **A non-UTF-8 path crashes with a raw traceback** — Accepted.
   `errors="surrogateescape"` is set on every decoded git call (`run_git`,
   `git_identity._config_value`, `scaffold_pdd.default_project_repo`, and the
   new scaffold branch check). A fixture creates a source repo whose
   directory name contains byte `0xFF` and clones it; it passes on the fixed
   code.

2. **`scaffold_pdd.py` accepts a checkout that is not on the requested
   branch** — Accepted. Before any side effect, the script now requires the
   checkout to be the root of its own git work tree and to be on
   `--project-git-branch`, with the same fix-the-parameter hint. The first
   attempt using `--is-inside-work-tree` was not enough: a plain directory
   inside another repository passes that check, as the fixture showed, so
   the script compares `git rev-parse --show-toplevel` with the checkout path
   (both through `realpath`). Fixtures cover the wrong branch and a
   non-repository checkout; both create nothing.

3. **The port loosened the `##Must fix` heading** — Accepted.
   `RE_MUST_FIX_HEADER` is back to `#+\s+`; a fixture with `##Must fix` and a
   numbered finding exits 1 (no signal), as the reviewed bash did.

4. **The commit breaks the per-step discipline** — Accepted. The pushed
   correction commit is not rewritten. The working agreements now name
   `PDD implementation correction {detail}` for cross-cutting changes, the
   Step 3 notes record that Step 3 landed inside the correction commit, and
   Step 4 onward returns to `PDD implementation step {m}`.

5. **Nonsense review budgets are accepted silently** — Adopted.
   `positive_int` rejects zero and negative values for all three
   `--max-*-review-rounds` options with exit 2; both cases are tested.

**Supervisor directive (quality gates):** `make test` and `make test-e2e`
now run `uvx ruff check`, `uvx ruff format --check`, and `uvx mypy` over
`skills/autonomous-pdd/scripts` before the suites. A repo-level `ruff.toml`
pins the rule set; `make format` applies the formatter; the uvx caches live
under the gitignored `.local/`; `.venv/`, `.ruff_cache/`, and
`.mypy_cache/` are gitignored for manual runs. No virtualenv was needed —
`uvx` runs the tools directly. CI installs uv before `make test`.

Validation after the fixes: the suite passes (176 checks), `make test`
(ruff + mypy + 5 suites) passes, and `uvx reuse lint` reports 200/200 files
compliant.

All findings addressed; a confirmation round (`step-3-review-v2.md`) is
requested.
