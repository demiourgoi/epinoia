What this change does: One commit with two jobs. It ports the step 1–2
scripts from bash to Python 3 — `verdict.py`, `create_project.py`, and the
`git_identity.py` module — following the `agent-sop-author` rule that
deterministic scripts whose bash would exceed 4 lines must be python3, as
the rough idea requires for this skill. And it implements step 3,
`scaffold_pdd.py`, directly in the new language. The plan records the
correction as a supervisor directive with the full name mapping, and the
suite grew to 163 checks. This review covers the whole commit, so it also
serves as step 3's round 1.

## `agent-sop-author` compliance (the point of the port)

- **Python 3, standard library only**: every script uses only the stdlib
  (argparse, pathlib, subprocess, shutil, re, os, sys, dataclasses). No
  bash script remains in `scripts/`, so nothing violates the 4-line rule.
- **Executable, shebangs**: the four scripts are mode 755 with
  `#!/usr/bin/env python3`; `git_identity.py` is correctly 644 — it is an
  imported module, not a run script.
- **Self-contained / documented dependency**: `create_project.py` imports
  the sibling `git_identity` module, and `sys.dont_write_bytecode = True`
  is set before the import so no `__pycache__` appears in an installed
  skill tree; the skill also ships its own `.gitignore` for bytecode, and
  the root `.gitignore` gained the same entries.
- **Tests stay bash**: recorded in the plan as repository test
  infrastructure, not shipped skill scripts — a reasonable reading of the
  rule, which governs `scripts/`.
- **Port fidelity**: the verdict grammar, precedence, exit codes, and the
  stdout-only contract survive the port; the whole 117-check step 1–2
  suite passes unchanged against the Python scripts (I ran it). The
  collision fix from step 2 round 1 also survives: my original probe
  still keeps the branch's tracked content, warns on stderr, and leaves
  stdout clean.
- **Design**: the design's "All scripts: bash" contract is superseded by
  the recorded directive; the plan carries the name mapping and the
  Step 6 image guidance now installs `python3`. Transparent and
  consistent; no finding.

## Findings

**Must fix:** none.

**Should fix:**

1. **A non-UTF-8 path crashes with a raw traceback**
   (`skills/autonomous-pdd/scripts/create_project.py:L49-65`,
   `skills/autonomous-pdd/scripts/git_identity.py:L33-42`,
   `skills/autonomous-pdd/scripts/scaffold_pdd.py:L59-70`)
   - **What this is:** The Python helpers run git with `text=True`, which
     decodes git's output as strict UTF-8. Bash handled bytes natively.
   - **Problem:** Any git output containing a non-UTF-8 byte raises an
     uncaught `UnicodeDecodeError`. Reproduced: a source repo in a
     directory whose name contains byte 0xFF makes `git rev-parse
     --show-toplevel` fail decoding — the script dies with a Python
     traceback and exit 1, not the contract's exit 2 with a message. The
     same decoding sits in the identity helper (`user.name` values) and
     `scaffold_pdd.py`'s `default_project_repo`. Note the port got the
     dangerous spot right elsewhere: `git_z_paths` reads bytes, and
     `verdict.py` opens with `errors="replace"`.
   - **Fix:** Add `errors="surrogateescape"` to the three `text=True`
     subprocess call sites (`run_git`, `_config_value`,
     `default_project_repo`). One argument each; output keeps its bytes,
     comparisons still work, and failures fall back to the normal
     `die(2)` paths.
   - **If we skip it:** On legacy Latin-1 paths or identities the host
     agent sees a traceback instead of a hint, and the exit code lies
     about what failed.

2. **`scaffold_pdd.py` accepts a checkout that is not on the requested
   branch** (`skills/autonomous-pdd/scripts/scaffold_pdd.py:L100-134`)
   - **What this is:** The script validates its paths and the branch
     name, but never checks that the checkout is a git work tree on
     `--project-git-branch`.
   - **Problem:** `create_project.py` enforces "on the requested branch"
     loudly to keep parameter drift from silently committing to the
     wrong branch. The scaffold has no such check: passing a checkout on
     `main` with `--project-git-branch feature/x` (a copy-paste slip
     between SOP steps) creates `.agents/planning/feature/x/` inside the
     wrong checkout, prints `PDD project setup for feature/x`, and the
     host commits it to `main`.
   - **Fix:** One check before any side effect:
     `git -C <checkout_root> symbolic-ref --short HEAD` must equal the
     branch (a missing work tree or a mismatch exits 2 with the same
     fix-the-parameter style hint). Add a fixture: wrong-branch checkout
     → exit 2, nothing created.
   - **If we skip it:** The one script-validated path into the unattended
     pipeline can start from a mis-scaffolded tree, and every agent
     trusts `summary.md`'s parameters from then on.

3. **The port loosened one verdict-grammar edge**
   (`skills/autonomous-pdd/scripts/verdict.py:L28`)
   - **What this is:** The bash must-fix header pattern required a space
     after the `#` marks (`#+[[:space:]]+`); the Python port has
     `#+\s*`, which also accepts zero spaces.
   - **Problem:** `##Must fix` (invalid markdown) now opens a must-fix
     section: reproduced, a review with `##Must fix` and a numbered
     finding prints `fix` where the reviewed bash exited 1 (no signal →
     judgment fallback). The direction is safe — a false fix, never a
     false ship — but the plan's correction contract says "behavior ...
     unchanged", and the step 1 rounds deliberately tightened this
     parser; the port should not give back slack.
   - **Fix:** `RE_MUST_FIX_HEADER`: `#+\s+` instead of `#+\s*`. One
     character; add the fixture line.
   - **If we skip it:** An off-format review that the reviewed bash
     routed to the Manager's judgment fallback is now auto-answered by
     the parser — exactly the class of decision the design reserves for
     the fallback.

4. **The commit breaks the per-step discipline with no grammar to cover
   it** (`.agents/planning/autonomous-pdd/implementation/plan.md:L39-43`)
   - **What this is:** The working agreements define commit messages for
     steps (`PDD implementation step {m}`) and reviews (`PDD code review
     step {m} round {n}`) — both adopted in earlier rounds — but nothing
     for cross-cutting changes.
   - **Problem:** This commit reverts to the ad-hoc `autonomous-pdd:`
     prefix, and it bundles two changes: the language correction
     (rework of steps 1–2) and the step 3 implementation. Step 3's
     checkbox is still open, but when it closes there will never be a
     `PDD implementation step 3` commit — its work lives in a commit
     named for the port.
   - **Fix:** Nothing for the pushed commit. Going forward: add one line
     to the working agreements naming the cross-cutting grammar (for
     example `PDD implementation correction {detail}`), note in Step 3's
     implementation notes that step 3 landed inside the correction
     commit, and return to one commit per step from Step 4 on.
   - **If we skip it:** The greppable history the grammar was adopted for
     erodes each time a change does not fit the two known shapes.

**Nice to have:**

5. **Nonsense review budgets are accepted silently**
   (`skills/autonomous-pdd/scripts/scaffold_pdd.py:L44-46`)
   - **What this is:** `--max-*-review-rounds` are parsed as bare `int`.
   - **Problem:** `--max-final-review-rounds -1` is accepted and recorded
     in `summary.md` as-is; the run then proceeds with its review loops
     effectively disabled, silently.
   - **Fix:** A `positive_int` argparse `type=` helper (rejecting
     anything below 1 with exit 2) on the three round options.
   - **If we skip it:** A typo in one parameter quietly removes the
     safety reviews from an unattended run.

## Verification

- Ran the suite myself: 163 checks, 0 failures (matches the step 3
  notes' claim).
- Hand probes: the step 2 collision case against the Python port
  (branch content kept, warning on stderr, stdout clean); the non-UTF-8
  path crash (reproduced, traceback above); the `##Must fix` delta
  (reproduced, `fix` vs the bash's exit 1).
- `make test` (other suites) and `uvx reuse lint`: reported green in the
  plan notes; not re-run in this review. The port touches only this
  skill's scripts and its suite.

Verdict: fix 1, 2, 3 and 4 first.
Not checked: live `make test` and `uvx reuse lint` were not re-run here;
both are reported passing in the plan's implementation notes.
