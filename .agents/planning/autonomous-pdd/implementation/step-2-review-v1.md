What this change does: Step 2 of the autonomous-pdd skill. It adds
`scripts/create-project.sh` — SOP step 1: clone the source repo with
`git clone --no-local` into `{checkout_root}`, switch to the requested
branch (creating it when new), copy the source's untracked files
honoring include/exclude lists, and resolve the git identity from the
clone config or the parameters — plus the shared `git-identity.sh` helper
and 53 new checks in the existing suite (92 total). The script is the
foundation every later step builds on, so its safety checks matter.

## Design compliance (checked against `design/detailed-design.md`)

- **Clone** (R3 step 1): `--no-local` real file copy ✓; `checkout -b` for a
  new branch, tracking checkout for a branch that exists on the source ✓
  (a fresh clone only has remote-tracking refs, and the script handles
  that correctly); submodules via `--recurse-submodules` plus a
  post-switch `git submodule update --init --recursive` so the target
  branch's pointers win ✓.
- **Existing `{checkout_root}`** (R3): git working tree, on the requested
  branch, clean — else exit 2 with the three-way hint verbatim: wrong
  branch / not a repo → fix the parameter or remove; dirty with
  `{root}.run/` → interrupted run, resume via the launcher only; dirty
  otherwise → commit or stash ✓.
- **Source fail fast** (R3): tracked-only dirty check (`--untracked-files=no`)
  with the commit-or-stash hint, exit 2, before cloning ✓.
- **Untracked copy** (R3): `git ls-files --others --exclude-standard`,
  `untracked_include` adds gitignored paths, `untracked_exclude` removes
  them, exit 2 naming a missing include path ✓.
- **Identity** (R3, R2): read in the clone (local + global config), each
  missing field falls back to its parameter, neither source → exit 3
  before any copy, in a shared helper both this script and Step 5's
  launcher source ✓. The per-field `clone | parameter | missing` source
  tracking is what R3's env-var handoff needs.
- **Script contract**: stdout is only the absolute checkout path (verified:
  clone and checkout noise all go to stderr), hints on stderr, exit 2 for
  unsafe git/parameter states, exit 3 for missing git or identity ✓.
- **Recorded deviations** are sound: the untracked copy also running on an
  existing clean checkout makes the exit-3 path recoverable (tested); a
  remote-URL source skips the dirty check and copy and requires
  `--checkout-root` (it has no working copy to copy from); untracked
  files count as dirty on the existing checkout; branch names are
  validated with `check-ref-format` before any side effect.
- **Compliance**: both new scripts carry REUSE annotations; the planning
  glob covers this review file; the suite placement follows the Step 1
  convention.

## Findings

**Must fix:** none.

**Should fix:**

1. **The untracked copy overwrites files that are tracked in the checkout**
   (`skills/autonomous-pdd/scripts/create-project.sh:L197-210`)
   - **What this is:** `copy_untracked_files` copies every candidate with
     `cp -a` into the checkout, unconditionally.
   - **Problem:** A file that is untracked in the source working copy can
     be tracked on the target branch. The copy then silently replaces
     tracked content. Reproduced: source on `main` has untracked
     `notes.txt`; branch `feature/x` tracks `notes.txt`; after
     `create-project.sh --project-git-branch feature/x` the checkout shows
     ` M notes.txt` with the working copy's version, and design step 2
     commits everything — so the first commit carries the wrong content
     with nothing loud anywhere.
   - **Fix:** In the candidate loop, skip (with a stderr warning) any path
     that exists in the destination's index:
     `git -C "$dest" ls-files --error-unmatch -- "$rel" >/dev/null 2>&1`
     → tracked there → not an untracked file anymore → warn and
     `continue`. Right after a checkout (or the clean-checkout
     verification) the index equals HEAD, so the check is exact. Add a
     fixture for the collision.
   - **If we skip it:** A stray working-copy file whose name collides with
     a tracked path on the branch silently corrupts the setup commit.

2. **The commit message ignores the grammar adopted in the step 1 review**
   (`.agents/planning/autonomous-pdd/implementation/plan.md:L39-43`)
   - **What this is:** The working agreements require one commit per step
     named `PDD implementation step {m}`. The step 1 round-2 review asked
     for that grammar from Step 2 onward, and the plan records it as
     adopted.
   - **Problem:** This step's commit is `autonomous-pdd:
     `create-project.sh`` — the same ad-hoc prefix, on the first commit
     after the agreement.
   - **Fix:** The commit is still local (origin/main is at the review
     commit), so reword it before pushing:
     `git commit --amend -m "PDD implementation step 2"`. Use the same
     grammar for the review commits (`PDD code review step 2 round 1`).
   - **If we skip it:** The history stays greppable only by the ad-hoc
     prefix, and the recorded agreement is not worth its paper.

3. **Three risky branches have no test at all**
   (`tests/skills/autonomous-pdd/test-autonomous-pdd.sh`)
   - **What this is:** The suite covers the local flow well, but three
     code paths with real logic are never executed by any check.
   - **Problem:**
     a. The remote-URL branch (`create-project.sh:L267-283`): required
        `--checkout-root`, skipped dirty check, skipped untracked copy.
        A regression in `is_remote_url` or the skips fails no test.
     b. The per-field identity mix (`git-identity.sh:L33-49`): name from
        clone + email from parameter and the mirror case. Only the
        all-clone and all-missing cases are tested.
     c. The submodule path (`create-project.sh:L303-317`).
   - **Fix:** All three are hermetic: `--project-git-repo
     "file://$CP_SRC"` is a remote URL git serves from the local
     filesystem (verified: it clones, requires `--checkout-root`, and
     copies no untracked files); a gitconfig fixture with only `user.name`
     plus `--git-user-email` exercises the mix; a two-repo submodule
     fixture exercises the clone and the post-switch update. One test
     each; also assert the exit-3 message names only the actually
     missing field.
   - **If we skip it:** Any of these paths can break silently in a later
     step; the identity mix is the one Step 5 depends on.

**Nice to have:**

4. **A rerun after a successful copy trips the script's own dirt**
   (`skills/autonomous-pdd/scripts/create-project.sh:L113-118`)
   - **What this is:** The existing-checkout dirty check counts untracked
     files, and the script itself copies untracked files into the
     checkout.
   - **Problem:** After a successful run, restarting the SOP from step 1
     exits 2 with "commit or stash the changes" — for files the script
     copied. The hint is correct but puzzling; a failed copy mid-way has
     the same effect without any "remove the partial copy" hint (the
     clone failure has one).
   - **Fix:** One clause in the dirty hint: mention that copied untracked
     files count, and that committing the setup (the next SOP step)
     clears it.
   - **If we skip it:** An operator who re-runs step 1 after a later
     failure solves a small puzzle; no data is at risk.

## Verification

- Ran the suite myself: 92 checks, 0 failures (matches the
  implementation notes).
- Hand probes: the tracked-file collision above (reproduced); the
  `file://` remote flow (works, hermetic, no network); stdout cleanliness
  on all paths (the checkout path is the only stdout line).
- `make test` (other suites), `uvx reuse lint`: reported green in the
  implementation notes; not re-run in this review. Only
  `tests/skills/autonomous-pdd/` changed, so no other suite is affected.

Verdict: fix 1, 2 and 3 first.
Not checked: live `make test` and `uvx reuse lint` were not re-run here;
both are reported passing in the implementation notes.
