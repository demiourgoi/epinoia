# Summary: the autonomous-pdd agent skill

## Status

Planning phase complete; implementation pending (8 steps in
`implementation/plan.md`, executed step by step with a ponytail review per
step per the working agreements).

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
- `implementation/plan.md` — 8 steps: scaffold + `verdict.sh` →
  `create-project.sh` → `scaffold-pdd.sh` → harness templates +
  `gen-container-config.sh` → `launch-container.sh` → image
  (Dockerfile, `build-image.sh`, `run-manager.sh`) → `setup.sh`,
  `SKILL.md`, `README.md`, wiring → E2E suite + full validation.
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
message. Approval detection is deterministic first (`verdict.sh`:
`Verdict: Ship.`, `Looks good. Ship.`, or a `Must fix` fallback) with a
safety-biased Manager judgment fallback when the parser exits 1.
Permissions use explicit allow/deny lists over a session-level union rule;
`git push`, branch creation, and remote operations are denylisted for all
agents; the API key reaches the container only through a mode-600
`--env-file` that is never mounted (Docker reads it on the host). All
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

## Open items (areas needing refinement)

- Live verification deferred to the E2E suite (implementation Step 8) —
  the items both reviewers marked "Not checked": `--prompt-file` +
  `--agent` combination in programmatic mode, multi-`--add-dir`
  composition with the generated config, a real image build, and the
  generated `config.toml` against a live `vibe config schema`.
- The judgment fallback's prompt-level behavior is only verifiable live
  (E2E); its deterministic grammar is covered hermetically.

## Next steps

- Execute `implementation/plan.md` step by step (Step 1: skill scaffold +
  `verdict.sh`), with a ponytail review per step, files named
  `step-{m}-review-v{n}.md` next to the plan.
- This summary grows during implementation: per-step review outcomes
  (see "Design review history" above for the pattern) and verification
  results are appended as they happen.
- The flow ends with a `## PR summary` section appended here, per the
  design's artifact conventions; a human pushes the branch and opens the
  PR.
