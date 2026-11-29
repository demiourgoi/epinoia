# Rebuttal — detailed-design review v1 (GLM)

Finding-by-finding response to `detailed-design-review-glm-v1.md`. All
twelve findings are **accepted** and applied in the revised
`detailed-design.md`; the reviewed version is preserved unchanged as
`design/detailed-design-r1.md`. References below are to the revised design.

1. **A clean review stops the whole run** — Accepted; verified against
   `skills/ponytail-review/SKILL.md`: a findings-free review ends with
   `Looks good. Ship.` and **no** `Verdict:` line. The verdict grammar (R8 +
   Data Models) now accepts both forms as approvals (markdown bold
   tolerated, case-insensitive), plus the whole-review fallback you
   suggested: any numbered finding under a `Must fix` heading counts as a
   fix even without a parseable verdict line. `verdict.sh` tests cover both
   approval forms.
2. **R3 contradicts the appendix on `--local`** — Accepted: R3 step 1 now
   uses `git clone --no-local` (plain `git clone` would still hardlink by
   default for a local source path); Appendix C is aligned and names the
   flag.
3. **`git add -f` of every new or modified file commits build junk** —
   Accepted: R9 now scopes the rule — `git add -f` only inside
   `{project_dir}`; everywhere else a normal `git add` that respects
   `.gitignore`.
4. **A branch name with a slash makes the docker run fail** — Accepted:
   `launch-container.sh` sanitizes the branch for the container name only
   (invalid characters → `-`); the branch parameter itself is untouched, so
   the PDD project dir and artifact paths keep their slash-tolerant naming.
5. **Commits can fail mid-run on missing git identity** — Accepted: R3
   step 1 now resolves identity during the supervised host step by running
   `git config user.name`/`user.email` **in the clone**; when either is
   empty, the `GIT_AUTHOR_*`/`GIT_COMMITTER_*` env vars are passed from the
   parameters **regardless of whether a `~/.gitconfig` exists**; when
   neither source yields an identity the SOP fails fast (exit 3) before
   `docker run`.
6. **"Manual resume" is promised but not designed** — Accepted: the resume
   contract is now designed. R8 "Resume": the Manager prompt carries a
   resume clause (reconstruct the phase from `git log` — commit messages
   map 1:1 to phases — plus `summary.md`, never redo completed phases);
   the baked entrypoint starts the session automatically, so resume =
   re-run `launch-container.sh` with the same parameters (fresh container,
   same checkout). The error-handling row and the README deliverable (R1)
   point at it.
7. **Where the human pushes from is unspecified** — Accepted: SOP step 4
   prints the exact host-side publish commands — push **from
   `{worktree_root}`**, including `git remote set-url origin <url>` (URL
   taken from the source repo's `origin`) when the clone was made from a
   local path. R9 and the architecture diagram say "human pushes the branch
   from `{worktree_root}`". The revision also makes the access story
   explicit: `/workspace` is a live read-write bind mount of the host
   directory `{worktree_root}`, so the operator can read all agent work
   from the host at any time — no container shell or `docker cp` needed.
8. **The default tool-mount list is still vague** — Accepted: the defaults
   are enumerated exactly — `~/.npmrc`, `~/.gitconfig`, `~/.cargo/`,
   `~/.gradle/` read-only (missing paths silently skipped); `~/.m2`
   read-write (hardcoded exception). "As applicable" and the `~/.sdkmanrc`
   oddity are deleted — sdkman is baked into the image, so no host config
   mount is needed for it.
9. **The design review prompt must scope `ponytail-review` to a document** —
   Accepted: R7 adds the mapping to the Reviewer template requirements —
   the design (delta vs the previous `-r{J}` revision, or the whole
   document in round 1) is the change; the rough idea and clarification
   record are the callers; repo conventions are the environment.
10. **`MISTRAL_API_KEY` via `-e` is visible in `docker inspect`** —
    Accepted: the launch passes `--env-file {run_dir}/env.txt`, a mode-600
    file in the generated per-run run directory. That run directory
    (`{worktree_root}.run/`) is a **sibling of the checkout**, so the env
    file can never leak into the agents' commits (a placement rule added
    with this revision).
11. **Design revisions share the `v{n}` number space with review rounds** —
    Accepted: artifact revisions now use a distinct `-r{J}` suffix
    (`design/detailed-design-r1.md`), review rounds keep `-v{n}`. Applied
    to this project immediately: the reviewed design is preserved as
    `design/detailed-design-r1.md`.
12. **`max_subagents` "sized for the topology" is not a number** —
    Accepted: `max_subagents = 4` (one per subagent role file),
    `max_concurrent_subagents = 1` (the workflow is strictly sequential).

**Additional fix applied while attending (not raised by the review):** the
design referenced local project files throughout — clarification-question
number annotations and `research/*.md` citations — which the base PDD skill
forbids for a detailed design (it must be readable standalone, outside the
project). The revised design drops those references and inlines the content.

**Rename applied while attending (please use it in the confirmation
round):** the SOP parameter `worktree_root` — a leftover from the
worktree-based draft made misleading by the clone decision — is renamed
to **`checkout_root`**, with the default directory
`../{repo}-worktrees/{branch}` → `../{repo}-checkouts/{branch}` and the
env var `PDD_WORKTREE` → `PDD_CHECKOUT`. The deviation from the rough
idea's parameter name is recorded in Appendix C of the revised design;
historical artifacts (rough idea, clarification record,
`detailed-design-r1.md`) keep the old name.

All findings addressed; a confirmation round on the revised
`detailed-design.md` is requested.
