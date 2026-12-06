# autonomous-pdd-spec-kit agent skill

We want to implement an _agent skill_ called **`autonomous-pdd-spec-kit`**
on the directory `skills/autonomous-pdd-spec-kit`.

The __goal__ of that skill is running the same unattended Prompt-Driven
Development process as the sibling **`autonomous-pdd`** skill, but with the
orchestration performed by a **spec-kit workflow** (`specify workflow run`)
instead of an in-container Manager agent session.

The **motivation** is that, in practice, the hardest part of autonomous-pdd
is not the spec process but the orchestration bookkeeping: bounded review
loops, resume after interruption, verdict parsing, commit-per-phase
discipline. spec-kit's workflow engine provides exactly those primitives as
maintained infrastructure: resumable runs with persisted state, `while` /
`do-while` loops, `if` / `switch` branching on expressions over previous
step outputs, review gates that pause or accept machine-readable verdicts,
and per-step dispatch to the integration CLIs (`vibe -p` for Mistral Vibe,
`opencode run` for opencode).

**What must stay as-is** (from the baseline skill):

- Host-side supervised SOP: clone target repo, scaffold the PDD project,
  build/verify the Docker image, launch the container. The trust boundary
  does not move: remote git access, credentials and the push stay on the
  host; inside the container git remains local-only; the API key is passed
  as an environment variable, never a file in the checkout.
- Artifacts on disk as the inter-agent contract: PDD artifacts and code;
  agents return minimal text.
- Commit-per-phase, ending in a PR summary; the human pushes and opens the
  PR.

**What changes**:

- The Manager agent session is replaced by a custom workflow YAML,
  installed locally (no community catalog): the workflow engine owns
  sequencing, state, checkpoints and resume.
- Agent personas (Architect, Reviewer, Coder) move from harness agent files
  to step prompts; per-step `integration:` selects the harness: coding steps
  on `vibe`, adversarial review steps on `opencode`, so reviewer and coder
  failure modes stay uncorrelated.
- Review-round caps become workflow inputs consumed by loop conditions.
- Verdicts become machine-readable: review steps end with exactly
  `VERDICT: READY` or `VERDICT: BLOCKED`, captured and parsed with
  expression filters; the loop continues on BLOCKED (up to the cap), exits
  on READY.
- Context hygiene becomes structural: every step is a fresh CLI invocation,
  so the baseline's reviewer-respawn limits disappear.

**Requirements** (from the comparison session, all must hold):

1. Multi-agent review loops with round caps, expressed as workflow loops.
2. Both opencode and Vibe CLI in the same workflow, via per-step
   `integration:` overrides.
3. Custom agent personas on both harnesses, expressed as step prompts.
4. Fresh reviewer instance per step.
5. Other skills usable as steps; deterministic host logic in `shell` steps.
6. Fully autonomous gating: verdict-driven branching, no human mid-run;
   guards for timeouts and truncated captures.
7. Stop/resume via `specify workflow status/resume`; optional human approval
   gate for specific projects.
8. Runs inside the existing Docker container pattern; no cloud accounts; no
   telemetry; no catalogs at run time.

**Success criteria**:

- One unattended E2E run on a real repo and branch: rough idea in, commits
  per phase, bounded review rounds executed across vibe (coder) and
  opencode (reviewer), PR summary out, nothing pushed from inside the
  container.
- Interrupt the run mid-implementation, resume it, and land in a consistent
  worktree state with no duplicate commits.
- A variant of the workflow with one gate step passes human approval before
  final review, resumable headless.
- No network calls other than the model API during the run.

The source for this rough idea is the design note
`autonomous-pdd-on-spec-kit.md` (Google Drive folder `Mistral/spec-kit`),
with the comparison session `autonomous-spec-driven-tools.md` as additional
context, and the baseline
`skills/autonomous-pdd` (SKILL.md, README.md, detailed design R5-R8).
