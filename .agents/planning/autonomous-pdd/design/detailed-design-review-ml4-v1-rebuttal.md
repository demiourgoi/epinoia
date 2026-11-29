# Rebuttal — detailed-design review v1 (Mistral Large 4)

Finding-by-finding response to `detailed-design-review-ml4-v1.md`. All nine
findings are **accepted** and applied in the revised `detailed-design.md`;
the reviewed version is preserved unchanged as
`design/detailed-design-r1.md`. References below are to the revised design.

1. **Read-only mounts are unreadable as designed** — Accepted. R6 now
   specifies that the Manager session is launched with `--add-dir` for every
   `PDD_RO_PATHS` entry — the same
   `outside_workdir = "deny"` + `--add-dir` pairing the repo's
   `.vibe/agents/ponytail-reviewer.toml` uses — so reads of `/ro/*` are
   granted while writes stay denied; the `:ro` docker mounts block writes at
   the kernel level regardless. The entrypoint passes the `--add-dir` flags
   (R5), and the `gen-container-config.sh` golden-file test asserts them.
2. **Nothing starts the Manager session inside the container** — Accepted.
   R5 now defines the image ENTRYPOINT: a baked `run-manager.sh` (from the
   skill's `scripts/`) starts the Manager in programmatic mode with
   `--output streaming` from `/workspace`, so `docker logs` streams progress
   from the first message. Chosen over a `docker exec` step because it makes
   resume equal to re-running the launcher (see the resume contract added
   with this revision).
3. **The Manager session's union-of-permissions rule is missing** —
   Accepted. R6 now states the union rule explicitly: the Manager session
   carries the union of every subagent's needs (file writes within
   `/workspace`, `git add`/`git commit`, read access to the read-only
   mounts); each subagent file narrows from it. The Reviewer's `write_file`
   allowlist matches only its review artifacts (`*-review-v{N}.md`), never
   rebuttal files; Coder and Architect write within `/workspace`; only the
   Manager commits. Appendix A records the choice.
4. **Container name breaks for ordinary branch names** — Accepted. R5: the
   launch script sanitizes the branch to Docker's
   `[a-zA-Z0-9][a-zA-Z0-9_.-]+` rule (invalid characters → `-`) before
   suffixing. The branch parameter itself is never modified — it still
   names the PDD project dir and artifact paths, which do allow slashes.
   Covered by the launch test suite (`feature/login` → `feature-login`).
5. **Clone flag contradicts the appendix** — Accepted. R3 step 1 now uses
   `git clone --no-local`, matching Appendix C (the default local clone
   hardlinks do not cross the mount boundary sanely; `--no-local` forces a
   real copy). Appendix C names the flag.
6. **Rerun behavior when `{worktree_root}` already exists is undefined** —
   Accepted. R3 step 1 plus the error-handling table: an existing
   `{worktree_root}` must be a git repository, clean, on
   `{project_git_branch}`, else exit 2 with a hint. Same-parameter reruns
   are a resume; parameter drift fails loudly instead of committing to the
   wrong branch.
7. **R2 table formatting** — Accepted: the "(required)" markers moved from
   the Default column to the Meaning column.
8. **User-name drift vs the research note** — Accepted: the research note
   is now marked superseded in place; the design's non-root user remains
   `agent` (home `/home/agent`).
9. **Review-round numbers in the prompt template vs SOP defaults** —
   Accepted: R2 now states that the `max_*_review_rounds` parameters govern
   every loop, and the README deliverable (R1) says so explicitly.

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
