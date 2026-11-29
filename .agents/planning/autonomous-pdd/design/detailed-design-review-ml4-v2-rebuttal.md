# Rebuttal — detailed-design review v2 (Mistral Large 4)

Finding-by-finding response to `detailed-design-review-ml4-v2.md`. The
round-2-reviewed design is preserved unchanged as
`design/detailed-design-r2.md`; the fixes land in the revised
`detailed-design.md`.

1. **`--output-dir` is passed a file path, but Vibe expects a directory** —
   Accepted; re-verified against the live CLI docs (`--output-dir DIR` is
   the directory into which Vibe writes `export.json`). The entrypoint
   now passes `--output-dir /home/agent/.vibe`, so the export lands at
   `/home/agent/.vibe/export.json` (host side:
   `{run_dir}/vibe/export.json`). The parallel GLM round flagged the same
   thing; the E2E suite now smoke-checks the export path.
2. **The resume contract breaks after a mid-phase crash** — Accepted.
   Resume is now defined precisely: it re-runs **only SOP steps 3–4**
   (`launch-container.sh`); steps 1–2 are not re-run, so a checkout left
   dirty by a mid-phase crash does not block it. The Manager's resume
   clause (R7/R8) now says it finishes and commits the interrupted
   round/step before continuing, and the exit-2 hint on a dirty existing
   `{checkout_root}` distinguishes the interrupted-run case (run dir
   exists → resume via the launcher) from genuine drift (commit or stash
   first).
3. **The design still names `{project_dir}` files in its layout
   listings** — Accepted as a rebuttal correction; no design change.
   Those names are the data model of the artifacts the skill itself
   creates in the *target* project's PDD directory — a layout
   specification, not a reference to this planning project's files. Our
   round-1 rebuttal overclaimed ("references dropped"): the claim is
   narrowed to citation-style references (clarification-question numbers,
   research-file citations), which are gone.
4. **`{project_git_branch}` with a slash yields a nested `project_dir`** —
   Accepted: one clarifying line added to R3 step 2 (directories are
   created recursively; unrelated to container-name sanitization).

**Also applied in this revision** (from the parallel GLM round and from
the operator, not from this review):

- `env.txt` (API key) moved **outside the mounted subtree**: only the run
  directory's `vibe/` subdirectory is mounted at `/home/agent/.vibe`;
  Docker reads the env file on the host, so the key never exists inside
  the container — closing the read-and-copy-into-a-commit channel
  (GLM round 2, finding 2).
- `--prompt-file` replaces `--prompt "$(cat …)"` (GLM round 2, finding 3;
  verified against the live CLI docs).
- **`verdict.sh` judgment fallback (operator decision)**: when the parser
  exits 1 (no parseable signal), the Manager reads the review file itself
  and decides approval against the same grammar, **biased to safety** —
  only an unambiguous approval counts as ship; must-fix findings or
  genuine ambiguity count as a fix. The call, its basis, and the parser
  failure are recorded in `summary.md`. This replaces the old "retry
  once" rule (retrying a deterministic parser is pointless) and removes
  the one remaining hard stall in the flow while keeping the happy path
  deterministic.

This round's verdict was Ship; with the should-fixes and nice-to-haves
folded in, the design is ready for the implementation-plan phase.
