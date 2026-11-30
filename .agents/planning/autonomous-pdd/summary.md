# Summary: the autonomous-pdd agent skill

## Status

Implementation complete. All eight steps in `implementation/plan.md` are
committed with their ponytail review rounds, and the supervised live E2E run
passed (49 checks, 0 failures) against the built image. The full gate is
green: `make test` (five suites, 646 autonomous-pdd hermetic checks),
`uvx reuse lint`, `validate-skill.py` (0 errors, 0 warnings), and a
`make install` smoke into a temporary target. Final review rounds 1–2 are
complete (findings in `summary-review-v1.md` and `summary-review-v2.md`,
responses in the matching rebuttals); `## PR summary` follows.

## Artifacts created (planning phase)

- `rough-idea.md` — the goal: the PDD process unattended, as a
  distributable skill running a Manager/Architect/Reviewer/Coder agent
  topology inside a Docker container.
- `idea-honing.md` — nine clarification rounds (Q1–Q9) plus two recorded
  follow-ups: Q8 (the clone decision does not lock the work inside the
  container — `/workspace` is a live bind mount) and Q6 (Vibe version
  pinning via Dockerfile `ARG`).
- `research/docker.md`, `research/vibe-cli.md`, `research/existing-skills.md`
  — base image and Dockerfile findings, Vibe programmatic-mode /
  subagent-permission semantics, and the repo's own skill precedents
  (verdict contract, no-grep workaround, `--add-dir` pattern).
- `design/detailed-design.md` — the canonical design (revision 5);
  preserved revisions `-r1` … `-r4`.
- Design review rounds with rebuttals:
  `design/detailed-design-review-{ml4,glm}-v{1,2,3}.md` and the matching
  `-rebuttal` files (no GLM-v3 rebuttal: zero findings).
- `implementation/plan.md` — 8 steps, all complete with Implementation
  notes: `verdict.py` plus the checkout/scaffold/generate/launch scripts →
  Vibe harness templates → Docker image and entrypoint → `setup.py`,
  `SKILL.md`, `README.md`, wiring → the hermetic and live E2E suites plus the
  final gate. The scripts were ported from bash to Python 3 (standard library
  only) during Step 3; the design's `.sh` names are historical.
- This summary.

## Overview of the design

A supervised host-side SOP (any harness: Zed, opencode, vibe) clones the
target repo (`git clone --no-local` into `checkout_root`, default
`../{repo}-checkouts/{branch}`), scaffolds the PDD project, and launches a
Docker container whose baked entrypoint starts a Vibe Manager session in
programmatic mode with streaming logs. Inside, the Manager orchestrates
Architect, Reviewer (basic + advanced), and Coder subagents through the
PDD phases with bounded, verdict-driven review loops; it is the only
committer, and every phase/round/step is committed with a phase-mapped
message. Approval detection is deterministic first (`verdict.py`:
`Verdict: Ship.`, `Looks good. Ship.`, or a `Must fix` fallback) with a
safety-biased Manager judgment fallback when the parser exits 1.
The effective tool policy is the generated global `[tools.*]` block (Vibe
3.1.5 ignores per-agent allow/deny lists, so per-agent restrictions are
instructions); `git push`, branch creation, and remote operations are
denylisted for all agents; the API key reaches the container only through a
mode-600 `--env-file` that is never mounted (Docker reads it on the host;
the key is still a container process environment variable). All
state lives in the live-mounted checkout, so the operator can inspect
agent work from the host at any time and publishes the branch from
`{checkout_root}`; resume after a mid-phase crash re-runs only the
launcher. The Vibe CLI is pinned via `VIBE_VERSION` (a Dockerfile `ARG`),
installed as the last Dockerfile layer so a bump is a one-line,
reviewable change with a cheap cached rebuild, and the README documents
the update procedure.

## Design review history

- **Round 1** (ML4 + GLM in parallel): 9 + 12 findings, all accepted and
  applied (rebuttals per review); the reviewed design is preserved as
  `-r1`. The same revision also applied the operator decisions to rename
  `worktree_root` → `checkout_root` (default `../{repo}-checkouts/{branch}`,
  env var `PDD_CHECKOUT`) and to drop local-project-file references from
  the design (base-skill standalone rule).
- **Round 2**: ML4 — Ship, with 2 should-fix + 2 nice-to-have; GLM —
  "fix 1 and 2 first, then ship", 2 should-fix + 1 nice-to-have. All
  applied: `--output-dir` takes a directory, `env.txt` moved outside the
  mounted subtree, `--prompt-file`, mid-phase-crash resume (launcher-only),
  slash-branch `project_dir` note. Plus the operator-added `verdict.sh`
  judgment fallback. Reviewed design preserved as `-r2`.
- **Round 3**: both reviewers Ship with zero must/should findings; ML4's
  single nice-to-have (stale error-table hint) applied. Reviewed design
  preserved as `-r3`.
- **Post-approval revision** (operator decision, not from a review): the
  Vibe version policy — pinned via Dockerfile `ARG`, install-last layer
  ordering, README update howto. An unpinned build-time policy and a
  Manager-side runtime self-update were explored and rejected; the
  pre-change design is preserved as `-r4`.

## Operator decisions recorded mid-flight

- `verdict.sh` judgment fallback on parser exit 1 (Manager reads the
  review, safety-biased, recorded in this file's runtime counterpart by
  the skill).
- `worktree_root` → `checkout_root` rename with the `-checkouts/` default.
- Vibe pinned via Dockerfile `ARG` (`VIBE_VERSION`), install last,
  README "Updating the Vibe CLI" howto.
- Q8 follow-up: the clone keeps full host-side access (live bind mount);
  worktree rejected again for its read-write main-`.git` mount.

## Performance analysis

- [`performance_analysis.md`](performance_analysis.md) — where the live E2E
  session's wall-clock time goes. The subagents are not hanging and the
  Manager's `self.wait` is not the bottleneck: the advanced reviewer's
  `thinking = "max"` generations dominate. The skill targets complex changes,
  so this fixed cost is expected; the E2E fixture is a smoke test, not a
  benchmark.

## Open items (areas needing refinement)

- None blocking. The items both design reviewers marked "Not checked" —
  `--prompt-file` + `--agent` in programmatic mode, multi-`--add-dir`
  composition with the generated config, a real image build, and the
  generated `config.toml` against the pinned CLI — are covered by the live
  E2E run, which passed.
- The judgment fallback's prompt-level behavior remains live-only (E2E); its
  deterministic grammar is covered hermetically.
- DEBUG-level logs may capture request details; the log stays in the
  host-only run directory, the same trust domain as `env.txt`. Whether
  request headers with the API key reach the log was not audited.

## Recorded deviations

- The deliverable scripts are Python 3 (standard library only), not the
  design's bash; the bash wrapper rule was kept for what remains.
- Every bind mount carries Docker's `:z` and the container runs as the host
  uid/gid, so SELinux hosts and non-1000 host users can read and write the
  checkout and run directory.
- The manager/coder model is the account's exact DeepSeek ID
  `deepseek-v4-1-flash-1017` at `thinking = "max"`.
- The effective tool policy is the generated global `[tools.*]` block. Vibe
  3.1.5 ignores agent-file allow/deny lists and lets an agent-level
  `permission` only narrow the session's, so the agent files carry no tool
  block; the per-agent commit restriction and the reviewer write constraint
  are instructions, not enforcement.
- Every design review round commits its review file, including a round whose
  review budget is exhausted, matching the per-step loops.
- The e2e suite uses its own `.local/autonomous-pdd-e2e/` parent so a
  concurrent hermetic run cannot delete a live session's mounts.
- **Commit-message grammar on this history.** The design-phase and Step 4–8
  host-side commits use `autonomous-pdd: …` messages (plus one
  `WIP fixing e2e tests` commit), not the `PDD implementation step {m}`
  grammar; only Steps 2–3 carry the runtime grammar. The plan's working
  agreements pre-authorize this for host-side commits that cannot be
  rewritten (already pushed, or named by supervisor direction), so phase
  reconstruction from commit messages does not work on this history — the
  grammar is the in-container Manager's runtime contract, not this
  development history's.
- **The project ran on `main` and is already pushed.** The work was
  committed directly on `main` and pushed to `origin/main`, so the design's
  "a human pushes the branch and opens the PR" step cannot happen for this
  project; the closing record is the `## PR summary` section.
- **Design-review file naming.** The design-review files carry a
  `-ml4-`/`-glm-` reviewer infix
  (`detailed-design-review-{ml4,glm}-v{n}.md`) because two reviewers ran in
  parallel, not R9's `detailed-design-review-v{n}.md`; the round number is
  still the `v{n}` suffix, and the rebuttals follow the same infix.

## Next steps

- Final review rounds 1–2 are complete: findings are in
  `summary-review-v1.md` and `summary-review-v2.md`, with responses in the
  matching rebuttals.
- Append `## PR summary` and commit `PDD summary update` as the closing
  record. The work is already on `origin/main`; no branch push or PR opening
  remains.

## PR summary

**What this is.** `skills/autonomous-pdd` runs Prompt-Driven Development
unattended on a repository branch. A supervised host agent runs a cloning,
scaffolding, run-configuration, and launch SOP; a Docker container then runs
a Manager agent that drives Architect, Reviewer, and Coder subagents through
design and its review loop, the implementation plan, every implementation
step and its review loop, and the final review. The Manager commits every
phase, review round, and step with a fixed message grammar, so a stopped
session resumes from `git log` and `summary.md`. The host does the clone;
the agents never push, and a human publishes the branch.

**What ships.**

- Host SOP scripts (Python 3, standard library only):
  `create_project.py` (checkout and identity), `scaffold_pdd.py` (PDD tree
  and `summary.md`), `gen_container_config.py` (per-run Vibe home),
  `launch_container.py` (mounts and `docker run`), `setup.py` and
  `build_image.py`, plus `verdict.py` (deterministic review-approval parser)
  and `run_manager.py` (container entrypoint).
- Generated per-run Vibe home: `config.toml` with the model presets and the
  single global `[tools.*]` policy; four agent templates rendered to five
  agent files (the reviewer is rendered as basic and advanced); the Manager
  prompt.
- Container: `VIBE_VERSION = 3.1.5` pinned as a Dockerfile `ARG`, the three
  baked skills (`pdd`, `ponytail-review`, `codebase-summary`), the baked
  `/opt/skills/verdict.py`, and the entrypoint. Bind mounts use `:z` and the
  session runs as the host uid/gid.
- Skill docs and packaging: `SKILL.md` (the SOP), `README.md` (manual,
  parameters, contracts, troubleshooting), `LICENSE`, Makefile wiring, and
  REUSE annotations.
- Tests: a hermetic suite with golden fixtures (646 checks) and a live E2E
  suite (49 checks); `make test` / `make test-e2e` run the Python quality
  gates first.

**Contracts a reviewer should know.**

- Review budgets are parameters. Every review round commits its review
  file; the commit grammar is `PDD design for {branch}`,
  `PDD design review round {n}`, `PDD implementation plan for {branch}`,
  `PDD implementation step {m}`, `PDD code review step {m} round {n}`,
  `PDD final review round {n}`, and `PDD summary update`.
- `env.txt` (mode 600) carries `MISTRAL_API_KEY`; it is never mounted and is
  removed on exit. The key is still a container environment variable, so it
  is visible to anyone with Docker access and readable from
  `/proc/self/environ` inside the container; agent instructions keep it out
  of commits.
- The container is the trust boundary. The global denylist blocks
  `git push`, branch and remote operations, history rewriting, `cd`/`pushd`,
  and destructive shell commands. Per-agent commit/write restrictions are
  instructions, not enforcement, because the pinned CLI ignores agent-file
  allow/deny lists.
- Models: manager and coder `deepseek-v4-1-flash-1017` (`max`), architect
  `mistral-large-4-0` (`high`), reviewer-advanced `zai-glm-5-3` (`max`),
  reviewer-basic `mistral-large-4-0` (`high`).

**Verification.** The hermetic suite passed at 646/646 after the final
corrections; the live E2E passed at 49/49 at the Step 8 milestone (real
image build, real SOP scripts, Manager exit 0, every phase and review
committed, a valid export with `vibe_version`); `uvx reuse lint` is clean,
`validate-skill.py` reports 0 errors and 0 warnings, and a `make install`
smoke into a temporary target ships the complete skill. The later `DEBUG`
logging change is validated against the pinned CLI's config schema; the
next live run is its behavioral confirmation.

**Known limitations and follow-ups.**

- The image's `/home/agent` is owned by uid 1000 while the launcher runs the
  session as the host uid/gid. On a non-1000 host the session cannot write
  `~/.npm`, `~/.cache`, and similar paths, and the nvm/sdk toolchains are
  not on the configured PATH; a target repository whose package installs
  need them fails at that call. Verified against the built image; the E2E
  fixture is stdlib-only and does not exercise it.
- The `.cargo` and `.gradle` host caches are mounted read-only (`.m2` is
  read-write); a Rust or Gradle target cannot write its caches through
  those mounts. Verified in the launcher's default tool-config mounts.
- The judgment fallback's prompt-level behavior is only verifiable live; its
  deterministic grammar is covered hermetically.
- `DEBUG`-level logs may capture request details; the log stays in the
  host-only run directory, the same trust domain as `env.txt`. Whether
  request headers with the API key reach the log was not audited.
