# Research: the autonomous-pdd baseline

Sources: `skills/autonomous-pdd/` (SKILL.md, README.md, scripts,
`assets/Dockerfile`, `harness/vibe/` templates) and its PDD project
(`.agents/planning/autonomous-pdd/design/detailed-design.md`, revision 5
plus the post-approval corrections).

## What is reused verbatim

- **SOP step 1**: `create_project.py` is invoked unchanged from the sibling
  skill. The checkout contract (clone, branch, untracked copy, identity,
  exit codes 2/3) is shared, so the two skills cannot drift on the most
  safety-critical host logic.
- **The trust boundary**: git local-only inside the container, the push on
  the host, the raw key in `~/.mistral_key` (mode 600) passed by name via
  `--env MISTRAL_API_KEY`, never a file in the checkout or run directory.
- **The mount and identity model**: the container runs as the host
  uid/gid, bind mounts use `:z`, identity falls back to
  `GIT_AUTHOR_*`/`GIT_COMMITTER_*` env vars, and the launcher's drift guard
  refuses a run directory generated with different parameters.
- **The tool denylist**: the global `[tools.*]` block from the baseline's
  generated `config.toml` (git push/branch/remote and history-rewriting
  commands, destructive shell commands, directory-escape forms, `sed`,
  `awk`) is shipped as a baked `vibe-config.toml`. Per the baseline's R6
  correction, tool policy is config-level, never per-agent.

## What is deliberately dropped

- **The Manager session and harness agent templates**: replaced by the
  workflow engine and the persona files. No `--agent`, `--trust`,
  `--add-dir`, `--prompt-file`, or `--max-turns` surface remains; the
  entrypoint runs `specify workflow run` instead of `vibe`.
- **`verdict.py` and the ship/fix grammar**: the verdict is a property of
  the captured step reply (`VERDICT: READY`/`VERDICT: BLOCKED`), not a
  parsed review file, so no deterministic parser step is needed.
- **The respawn limits** (`max_coding_rounds_per_coder`,
  `max_review_rounds_per_reviewer`): every workflow step is a fresh CLI
  invocation with an empty context, so instance hygiene is structural and
  the parameters disappear.
- **The basic/advanced reviewer split**: the adversarial diversity now
  comes from the cross-harness dispatch (coder on Vibe, reviewer on
  opencode) rather than from two model aliases.

## What is kept with a changed mechanism

- **Review budgets** become loop conditions over artifact-derived round
  numbers instead of Manager-enforced counters.
- **Resume** becomes the engine's replay plus the saved run id, instead of
  the Manager's git-log phase reconstruction. The commit grammar keeps the
  same idempotency property (exact-message check) that absorbs at-least-once
  repetition.
- **The run directory** shrinks to the host-only `params.json`: no per-run
  Vibe config, agents, or Manager prompt are generated, because the
  workflow, personas, and harness configs are baked into the image.

## Conventions observed from the repo

Distributable skills live in `skills/<name>/` with `SKILL.md` frontmatter
matching the directory name, deterministic logic in `scripts/` (Python 3.11+
standard library only), a LICENSE sidecar, `REUSE.toml` annotations, a
hermetic suite under `tests/skills/<name>/`, the Makefile `SKILLS` and
`PYTHON_SCRIPTS` lists, the `tests/test-install.sh` mirror list, and
knowledge-base updates in the same change. Skills validate with
`.agents/skills/agent-sop-author/validate-skill.py`.
