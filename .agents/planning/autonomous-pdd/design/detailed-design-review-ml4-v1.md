## Review (ponytail format)

**What this design does:** It specifies `skills/autonomous-pdd`, a skill whose supervised host-side SOP clones a target repo, scaffolds a PDD project, and launches a Docker container where a Vibe Manager agent orchestrates Architect/Reviewer/Coder subagents through the PDD phases with bounded, verdict-driven review loops, committing everything and ending at a PR summary that a human pushes. The design is thorough and faithful to the rough idea and all nine honing answers; four gaps need fixing before implementation.

### Must fix

1. **Read-only mounts are unreadable as designed** (`detailed-design.md`, R6 "Generated per-run container configuration")
   - **What this is:** R6 sets `outside_workdir = "deny"` for the `/ro/*` reference mounts but never grants read access to them.
   - **Problem:** In Vibe, `deny` blocks all out-of-workdir access, including reads; the repo's own pattern (`.vibe/agents/ponytail-reviewer.toml:2`, `research/vibe-cli.md`) pairs `deny` with `--add-dir` to open specific extra directories. Without `--add-dir /ro/<name>` per entry, `read_only_mount_paths` (a rough-idea parameter for dependency repos) is unusable — the Architect cannot read the mounted dependency repos.
   - **Fix:** In `gen-container-config.sh`/`launch-container.sh`, pass `--add-dir` for every `PDD_RO_PATHS` entry (or a per-tool read allowlist for `/ro/**`), keeping writes denied.
   - **If we skip it:** The `read_only_mount_paths` feature silently does nothing; agents hit permission errors on first use of a mounted reference repo.

2. **Nothing starts the Manager session inside the container** (R3 step 3, R5 "Container launch")
   - **What this is:** The design launches `docker run -d -it` and says "the Manager session runs in programmatic mode with `--output streaming`", and the layout includes `harness/vibe/manager-prompt.md.tpl` — but no entrypoint, CMD, or `docker exec` step is specified that actually invokes `vibe --prompt ... --output streaming`.
   - **Problem:** The container starts and sits idle; `docker logs` shows nothing and the "fully unattended" core never runs unless an operator manually starts the session. Concrete case: run the SOP end-to-end — step 4 prints follow-along commands but no run ever begins.
   - **Fix:** Define the container entrypoint (or an explicit `docker exec` in `launch-container.sh`) that runs the Manager with the generated prompt in programmatic mode, so logs stream from launch.
   - **If we skip it:** The skill is not actually autonomous; every run needs a human typing the start command inside the container.

3. **The Manager session's union-of-permissions rule is missing** (R6/R7 vs `research/vibe-cli.md` open question 2)
   - **What this is:** Vibe subagent tool rules can only narrow the parent session's permissions, never widen them, so the Manager session must be granted the union of everything its subagents need. R6 lists per-agent allow/deny lists but never states the session-level grants, and doesn't say which agents get `write_file` (Coder yes; Reviewer restricted to its review/rebuttal files like the `**/.review.md` pattern).
   - **Problem:** If the Manager session lacks `write_file`, the Coder subagent cannot write code and the whole flow stalls; if it's over-granted, the "only Manager commits / reviewer is read-only" guardrails exist only on paper. Concrete case: generate the agent files from R6 as written and the Coder's first `write_file` is denied by the parent session.
   - **Fix:** Add an explicit R6 rule: the Manager session is granted the union (write tools within `/workspace`, `git add`/`git commit`), each subagent file narrows from it, and the Reviewer's `write_file` allowlist is limited to its review/rebuttal paths.
   - **If we skip it:** Either implementation is impossible (permissions too narrow) or the security boundary the rough idea demands is not enforced.

4. **Container name breaks for ordinary branch names** (R5 "Container launch": name = `{project_git_branch}`)
   - **What this is:** The container name is the raw branch name with `-1`/`-2` suffixes if taken.
   - **Problem:** Docker names must match `[a-zA-Z0-9][a-zA-Z0-9_.-]+`; a branch like `feature/autonomous-pdd` contains `/` and `docker run --name` fails. Concrete case: `project_git_branch=feature/x` → SOP step 3 fails at launch with "Invalid container name".
   - **Fix:** Sanitize the branch for the name (replace invalid characters with `-`), keep the suffix scheme, and document that the sanitized name is what gets printed in step 4.
   - **If we skip it:** The SOP fails on the most common branch-naming convention, right at the launch step.

### Should fix

5. **Clone flag contradicts the appendix** (R3 step 1 vs Appendix C)
   - **What this is:** R3 says `git clone --local <repo> <root>`; Appendix C says `--local` hardlinks "don't cross the mount boundary sanely" and "a full clone is the robust choice".
   - **Problem:** The two sections disagree; an implementer picks either, and behavior becomes host-dependent (hardlink vs copy depends on filesystems). 
   - **Fix:** Pick one — plain `git clone` (full copy) matches Appendix C; align R3.
   - **If we skip it:** Two implementations drift apart and tests assert different clone behavior depending on the host filesystem.

6. **Rerun behavior when `{worktree_root}` already exists is undefined** (R3 step 1)
   - **What this is:** "Create the local clone if it does not exist, with `project_git_branch` checked out" says nothing about an existing directory.
   - **Problem:** Concrete case: rerun the SOP with a custom `worktree_root` and a different `project_git_branch` — the clone is skipped, no checkout happens, and artifacts get committed onto the wrong branch.
   - **Fix:** If `{worktree_root}` exists, verify it is a clean clone on `{project_git_branch}`; otherwise fail fast with a hint (same exit-2 style as the dirty-tree check).
   - **If we skip it:** Silent wrong-branch commits on reruns.

### Nice to have

7. **R2 table formatting** — the `rough_idea_path` row puts "(required)" in the Default column; move it to the Meaning column so the table stays machine-greppable.
8. **User-name drift** — `research/docker.md` says the non-root user is `appuser`; R5 says `agent` (`/home/agent`). Align the research note or mark it superseded.
9. **Review-round numbers in the prompt template vs SOP defaults** — the rough-idea template says "at most 3 review rounds", but SOP defaults are 5/5/3. State in README/SKILL.md that the parameters govern, so users of the template aren't surprised.

**Verdict: fix 1, 2, 3 and 4 first.** The design is otherwise consistent with `rough-idea.md`, all nine `idea-honing.md` answers, and the research notes (verified against `skills/pdd`, `Makefile`, `.vibe/config.toml`, `.vibe/agents/ponytail-reviewer.toml`, `tests/run.sh`, `AGENTS.md`).

**Not checked:** I could not execute the actual `ponytail-review-readonly` opencode agent (opencode is not installed in this environment), nor build the Dockerfile or validate the generated vibe config against a live `vibe config schema`; the review is design-level, cross-checked against repo files only.
