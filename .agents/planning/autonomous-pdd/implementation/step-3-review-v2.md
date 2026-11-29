What this change does: Round 1 of the step 3 review, answered. Every
finding is fixed: git output now decodes with `errors="surrogateescape"`
(so non-UTF-8 paths work), `scaffold_pdd.py` verifies the checkout is the
root of a work tree on the requested branch, the strict `#+\s+` Must-fix
heading rule is back, the working agreements gained a grammar for
cross-cutting commits, and negative review budgets are rejected. A
supervisor directive also added Python quality gates — ruff and mypy via
`uvx` — to `make test` and `make test-e2e`.

## Round 1 confirmation, finding by finding

1. **Non-UTF-8 crash** — Fixed. `surrogateescape` sits on every decoded
   git call (`run_git`, `git_identity._config_value`,
   `scaffold_pdd.default_project_repo`, and the two new scaffold checks);
   the byte-mode paths (`git_z_paths`, `run_git_streaming`) were already
   safe. Verified end to end: my round-1 crashing probe (a repo path
   containing byte 0xFF) now clones and exits 0, and the suite gained the
   same scenario as a permanent fixture.
2. **Checkout validation in the scaffold** — Fixed, and the rebuttal is
   honest about how: the first attempt (`--is-inside-work-tree`) passed
   a fixture that should have failed it — a plain directory inside
   another repository — so the check compares
   `git rev-parse --show-toplevel` with the checkout path through
   `realpath`. That is the stronger, correct check; both new fixtures
   (wrong branch, non-repository) assert exit 2 and that nothing is
   created, and the validations all run before any side effect.
3. **`##Must fix` heading** — Fixed. `RE_MUST_FIX_HEADER` is `#+\s+`
   again; my probe and the new fixture both confirm exit 1 (no signal →
   judgment fallback), matching the reviewed bash.
4. **Commit grammar** — Adopted: the working agreements now name
   `PDD implementation correction {detail}` for cross-cutting changes,
   and the Step 3 notes record that step 3 landed inside the correction
   commit. But this round's own commit misses the grammar that already
   existed — see finding 1 below.
5. **Review budgets** — Adopted. `positive_int` rejects zero and
   negative values for all three `--max-*-review-rounds` options with
   exit 2; both cases are tested.

**Quality gates (the new directive)** — Implemented well and verified by
me: `make lint typecheck` passes (`ruff check`, `ruff format --check`,
`mypy` — all four source files clean). The rule set in `ruff.toml` is
pinned and sensible for this code (`E4/E7/E9/F/UP/FURB/SIM/EXE`, py311,
88 columns); `EXE` enforces executable bits on the scripts, which fits
the port; `MYPYPATH` makes the sibling-module import type-check;
caches live under gitignored `.local/`; CI installs uv;
`ruff.toml` carries a REUSE annotation; `git_identity.py`'s shebang was
correctly removed now that it is an import-only module; and the
developer docs were updated. The gates run before the suites in both
`make test` and `make test-e2e`, so a regression cannot pass silently.

## Findings

**Must fix:** none.

**Should fix:**

1. **The round's own commit name breaks the review grammar**
   (`.agents/planning/autonomous-pdd/implementation/plan.md:L41-45`)
   - **What this is:** The working agreements have always named review
     commits `PDD code review step {m} round {n}` — step 2 actually used
     it (`PDD code review step 2 round 1`).
   - **Problem:** This round's commit — the one that finally writes the
     missing cross-cutting grammar into the agreements — is named
     `autonomous-pdd: attend step 3 review 1`. The review grammar needed
     no correction; it covered this commit. This is the third ad-hoc
     name in a row, and the first with no gap to blame: the step-3
     fixes could not amend the pushed correction commit, so landing
     fixes plus review artifacts under the round-1 name was exactly the
     available option.
   - **Fix:** Do not rewrite the pushed commit. Add one line to the
     step 3 notes recording that the round-1 fixes landed in the
     ad-hoc-named `attend` commit, and name this round's commit
     `PDD code review step 3 round 2` — and the step 3 closure commit
     per the step grammar.
   - **If we skip it:** The greppable history the grammar exists for
     loses its review trail for step 3, and the "from now on" pattern
     keeps not arriving.

**Nice to have:**

2. **Three near-identical git calls in `scaffold_pdd.py`**
   (`skills/autonomous-pdd/scripts/scaffold_pdd.py:L59-70,L136-165`)
   - **What this is:** `default_project_repo`, the toplevel check, and
     the branch check each repeat the same eight-line
     `subprocess.run(..., capture_output=True, text=True,
     errors="surrogateescape")` block.
   - **Problem:** The decode policy now lives at four sites across the
     skill; a future change (say, a different error handler) must find
     them all. `create_project.py` already shows the shape: one small
     `run_git` helper.
   - **Fix:** A local `run_git` helper in `scaffold_pdd.py` mirroring
     `create_project.py`'s; three call sites collapse onto it.
   - **If we skip it:** Nothing breaks; the next reader just copies the
     block a fourth time.

## Verification

- Ran the suite myself: 176 checks, 0 failures (matches the rebuttal).
- Ran the new gates myself: `make lint typecheck` — ruff check,
  ruff format --check, and mypy all pass.
- Hand probes: the non-UTF-8 repo path (clones, exit 0 — was a
  traceback); the `##Must fix` heading (exit 1 — matches the bash).
- `make test` (full) and `uvx reuse lint` (200/200) are reported green
  in the rebuttal; the full `make test` was not re-run in this review
  (its two new gates and the suite were, which is the changed surface).

Verdict: fix 1 first.
Not checked: the full `make test` sequence and `uvx reuse lint` were not
re-run here; both are reported passing in the rebuttal.
