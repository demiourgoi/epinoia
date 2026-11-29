**What this change does:** A PDD project that designs a new agent skill, `autonomous-pdd`. The skill runs the existing PDD process fully unattended: a supervised host agent clones a repo, scaffolds the PDD project, and launches a Docker container; inside, a Manager agent on the Mistral Vibe CLI orchestrates Architect, Reviewer, and Coder subagents through design, bounded review loops, implementation, and a PR summary. This is a document review of the design and the surrounding planning artifacts, not a code review.

I assumed the load of a solo developer running one container at a time on a local machine. At that scale I did not look for multi-user races.

## Must fix

1. **A clean review stops the whole run** (`design/detailed-design.md` R8 "Verdict grammar", `scripts/ verdict.sh` contract; `skills/ponytail-review/SKILL.md`)
   - **What this is:** `verdict.sh` decides whether a review round approved the work. It exits 1 on a "missing/unparseable verdict".
   - **Problem:** The `ponytail-review` skill says a review with no findings ends with `Looks good. Ship.` — there is **no `Verdict:` line at all** in that case. So the best possible outcome (a clean review) makes `verdict.sh` exit 1. Per the error-handling table the Manager retries once, then "stops cleanly" — the design phase does not allow proceeding without an approval, so the run halts on the happy path.
   - **Fix:** Extend the verdict grammar in `verdict.sh` to also accept `Looks good. Ship.` (or the whole-review fallback: exit 0 + `ship` when the text contains `Ship.` and no `Must fix`/`Should fix` findings). The skill is baked read-only, so the parser must adapt to it, not the reverse.

2. **R3 contradicts Q8 on `--local` clones** (`design/detailed-design.md` R3 step 1 vs Appendix C)
   - **What this is:** The design picks a plain local clone (Q8) because git worktrees don't survive fixed container paths.
   - **Problem:** R3 says `git clone --local <repo> <root>`, but Appendix C explicitly rejects `--local`: "hardlinks don't cross the mount boundary sanely; a full clone is the robust choice". The implementation will follow whichever line the Coder reads first.
   - **Fix:** Use `git clone --no-local` (or plain `git clone`) in R3. One word.

3. **`git add -f` of "every new or modified file" commits build junk** (`design/detailed-design.md` R9 "Commits")
   - **What this is:** R9 says the Manager commits every new or modified file at each step, "irrespective of repo `.gitignore` files (e.g. with `git add -f`)".
   - **Problem:** That rule came from the rough idea, but only for PDD artifacts. As written it also covers code the Coder generates. Concrete case: the Coder runs a build during step 2, producing a gitignored `dist/` or `.venv/`; the Manager then runs `git add -f -A` and commits hundreds of build files to the project branch.
   - **Fix:** Split the rule: `git add -f` only inside `{project_dir}` (artifacts, reviews, rebuttals); everywhere else use a normal `git add` that respects `.gitignore`.

4. **A branch name with a slash makes the docker run fail** (`design/detailed-design.md` R5 "Container launch")
   - **What this is:** The container is named `{project_git_branch}`, with `-1`, `-2` suffixes if taken.
   - **Problem:** Docker container names allow `[a-zA-Z0-9][a-zA-Z0-9_.-]`. A branch like `feature/login` — the most common branch naming style — produces an invalid container name and `docker run` errors.
   - **Fix:** Sanitize in `launch-container.sh` (`tr -c 'a-zA-Z0-9_.-' '-'`). Note the same name is also used as the PDD `project_dir` and artifact paths, which do allow slashes — so sanitize only the container name, not the branch parameter.

5. **Commits can fail deep inside the unattended run on missing git identity** (`design/detailed-design.md` R5 last bullet, R2)
   - **What this is:** `~/.gitconfig` is mounted read-only when present; the `git_user_name`/`git_user_email` env fallback is used only "when `~/.gitconfig` is absent".
   - **Problem:** A present `.gitconfig` can still lack `user.name`/`user.email` (common on a new machine, or a machine that commits via a repo-local identity). Nobody is inside the container to answer the resulting error, so the Manager's first `git commit` dies mid-run.
   - **Fix:** During the supervised host step, run `git config user.name`/`user.email` in the clone; if either is empty, pass `GIT_AUTHOR_*`/`GIT_COMMITTER_*` env regardless of whether the file exists.

## Should fix

6. **"Manual resume" is promised but not designed** (`design/detailed-design.md` Error Handling table, Appendix D)
   - **What this is:** On Manager exit code 2/3 the README "documents manual resume".
   - **Problem:** The Manager is one `vibe --prompt` run; there is no described way to restart it mid-workflow (which prompt, from which phase, with what state). As written the README will have to promise something the design doesn't deliver.
   - **Fix:** Define the resume contract: the Manager prompt instructs it to reconstruct its phase from `git log` (commit messages map 1:1 to phases, which is nice and already designed) plus `summary.md`, and the README documents re-running `launch-container.sh` with the same parameters. Or drop the claim and say "inspect and re-run from scratch".

7. **Where the human pushes from is unspecified** (`design/detailed-design.md` R3 step 4, R9)
   - **What this is:** Q1 ends the flow with "a human pushes the branch and opens the PR".
   - **Problem:** After the clone decision (Q8), the branch exists only in `{worktree_root}`, whose `origin` points at the local source path — not at any real remote. The design never says where the human pushes from or how the clone reaches the real remote.
   - **Fix:** One sentence in R3 step 4 / R9: the operator pushes from `{worktree_root}` (add the real remote there first, e.g. from the source repo's own `origin`).

8. **The default tool-mount list is still vague** (`design/detailed-design.md` R5; `idea-honing.md` Q5)
   - **What this is:** R5 mounts "`~/.npmrc`, `~/.gitconfig`, `~/.cargo/`, `~/.sdkmanrc`-style dotfiles as applicable".
   - **Problem:** "As applicable" and the odd `~/.sdkmanrc` (sdkman config actually lives in `~/.sdkman/etc/config`) leave the Coder guessing; Q5 deferred this and the design didn't close it. The `gen-container-config.sh` golden-file test can't be written against a fuzzy list.
   - **Fix:** Enumerate the exact default list (e.g. `~/.npmrc`, `~/.gitconfig`, `~/.m2` rw, `~/.cargo/`, `~/.gradle/`, `~/.sdkman/`) and delete "as applicable".

9. **The design review prompt must scope `ponytail-review` to a document, and the design doesn't say how** (`design/detailed-design.md` R7; `research/existing-skills.md`)
   - **What this is:** `ponytail-review` is a *code* review skill ("Review a change… reads the diff, then the code it touches").
   - **Problem:** The design tells the Reviewer to review a design document "via the ponytail-review skill" but never states the prompt transformation (what plays the role of the diff, the callers, the load). The research file names the gap; the design dropped it.
   - **Fix:** Add the scoping clause to the Reviewer template in `harness/vibe/`: review the design as the artifact, rough-idea/idea-honing as the callers, and repo conventions as the environment.

## Nice to have

10. **`MISTRAL_API_KEY` via `-e` is visible in `docker inspect`** (R5). Local single-user makes this low risk; a `--env-file` on a mounted read-only file is one flag and keeps the key out of the container metadata.
11. **Design revisions share the `v{n}` number space with review rounds** (R9). `design/detailed-design-review-v1.md` (round 1) and `design/detailed-design-v1.md` (revision 1) are unrelated things that look related. A distinct suffix for revisions (`-r{J}`) would prevent confusion.
12. **`max_subagents` "sized for the topology" is not a number** (R6). The workflow is strictly sequential; say the value (e.g. 1) or drop the line.

**Verdict: fix 1 and 2 first.** The planning artifacts are otherwise in strong shape: the idea-honing answers are carried into the design almost losslessly (I traced Q1–Q9 into R1–R9), the research claims about vibe subagent semantics, the ponytail verdict contract, and repo conventions all check out against the actual repo, and the trust boundary (clone supervised on the host, local-only git in the container) is clean and consistent.

**Not checked:** Whether Vibe's programmatic mode actually accepts the `--output streaming` + subagent combination as the research describes (external docs were consulted by the earlier research step; I did not re-fetch them).
