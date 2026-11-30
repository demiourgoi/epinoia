## Project parameters

- project_git_repo: /home/juanrh/git/demiourgoi/epinoia
- rough_idea_path: /home/juanrh/git/demiourgoi/epinoia/avoid_env.txt_file.md
- project_git_branch: avoid-env-txt-file
- harness: vibe
- max_design_review_rounds: 5
- max_impl_step_review_rounds: 5
- max_final_review_rounds: 3
- checkout_root: /home/juanrh/git/demiourgoi/epinoia-checkouts/avoid-env-txt-file
- untracked_include: (empty)
- untracked_exclude: (empty)
- read_only_mount_paths: (empty)
- tools_mount_paths: (empty)
- git_user_name: (empty)
- git_user_email: (empty)

## Phases

### Design phase (completed)

The delegated task was the DESIGN phase only: clarify requirements
autonomously, research the touched code, and write a standalone detailed
design. No implementation plan and no code changes yet.

Central decision: `launch_container.py` reads the raw Mistral API key from
`~/.mistral_key` (regular file, mode exactly 600 — anything else exits 3 with
a `chmod 600` remedy; missing/empty keep the `MISTRAL_API_KEY is not set`
substring, all key-file failures exit 3), sets `os.environ["MISTRAL_API_KEY"]`,
and passes `docker run --env MISTRAL_API_KEY` (name only, value never in
argv). `env.txt` disappears entirely: `gen_container_config.py` no longer
writes it (the file only ever held the key; everything else travels via `-e`),
and its wrapper-work-tree guard is removed. A stale `env.txt` in an existing
`{checkout_root}.run/` is unlinked by the launcher and by the generator.
`params.json` is unchanged, so old run directories and launcher-only resume
keep working. Residual exposure (docker inspect `.Config.Env`,
`/proc/<pid>/environ`, Vibe DEBUG logs) is accepted and documented.

Artifacts produced:

- `idea-honing.md` — 10 question/answer pairs with decisions, alternatives,
  and rationale (all autonomous; no human available).
- `research/existing-code.md` — current env.txt flow with file:line citations
  and an as-is mermaid data flow.
- `research/secret-handling.md` — `--env` vs `--env-file` mechanics, the full
  leak-surface matrix, mode-600 rationale, to-be mermaid data flow, external
  sources (Docker CLI reference, OWASP).
- `research/failure-modes-and-exit-contract.md` — exit-code contract and the
  new key-file failure matrix (K1–K5, all exit 3) with a mermaid flow.
- `research/backwards-compatibility.md` — old run directories, stale env.txt
  cleanup, removal of the wrapper guard, doc inventory, untouched files.
- `research/test-and-docs-impact.md` — file-by-file test/doc/AGENTS.md impact
  list with current line references and intended assertions.
- `design/detailed-design.md` — standalone design (Overview, Detailed
  Requirements, Architecture Overview, Components and Interfaces, Data
  Models, Error Handling, Testing Strategy, Appendices) with three mermaid
  diagrams.

Judgement calls recorded for reviewers: (1) the ambient `MISTRAL_API_KEY` env
var is no longer consulted by the launcher — `~/.mistral_key` is the single
source of truth; (2) wrong file mode is a hard exit-3 rejection, not a warning;
(3) stale-env.txt unlink failures warn and continue so a resume is never
blocked; (4) the knowledge-base pages under `.agents/summary/` and
`AGENTS.md` convention 15 are part of the change's impact list so they stay
truthful.

Next phase (Manager-owned): design review rounds, then the implementation
plan.
