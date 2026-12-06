# Workflows

<!-- tags: workflows, processes -->

## 1. Install skills and agent configuration

```mermaid
sequenceDiagram
    participant Dev as Developer
    participant Make as Makefile
    participant Target as Target project
    participant Git as git

    Dev->>Make: make -C epinoia install [TARGET_DIR=...]
    Make->>Make: resolve TARGET_DIR (default PWD)
    Make->>Make: validate target exists and is not this repository
    Make->>Git: rev-parse --show-toplevel (target)
    Git-->>Make: AGENT_DIR (git root or target)
    Make->>Target: cp skills/ -> TARGET_DIR/.agents/skills/
    Make->>Target: cp .opencode/ -> AGENT_DIR/.opencode/
    Make->>Target: cp .vibe/ -> TARGET_DIR/.vibe/
    Make-->>Dev: report installed paths
```

Guards: an empty or missing `TARGET_DIR` exits 2; a target that resolves to this repository exits 2. Existing files are overwritten; unrelated files are untouched.

## 2. Prompt-Driven Development (PDD)

The `pdd` skill drives an interactive, gated process. It never advances without explicit user confirmation.

1. Create the project directory and the PDD file layout.
2. Choose whether to start with requirements clarification or research.
3. Refine requirements one question at a time, recording each question and answer in `idea-honing.md`.
4. Research topics into separate files under `research/`, including Mermaid diagrams and sources.
5. Checkpoint: continue clarifying, continue researching, or proceed to design.
6. Write a self-contained `design/detailed-design.md` (Overview, Requirements, Architecture, Components/Interfaces, Data Models, Error Handling, Testing Strategy, Appendices).
7. Write `implementation/plan.md` with a checklist, a fixed "Working agreements" section, and numbered steps that each state objective, guidance, tests, integration, and a demo.
8. Write `summary.md` and present the result.

## 3. Review a PDD artifact

```mermaid
sequenceDiagram
    participant Agent as Launching agent
    participant Script as run-review.sh
    participant Diff as compute-diff.sh
    participant OC as opencode
    participant Rev as Reviewer agent
    participant FS as Files

    Agent->>Script: --dry-run --project-dir ... --subject ...
    Script->>Script: validate subject, parameters, PDD files, agent, permissions
    Script-->>Agent: resolved paths, model selector, exact prompt
    Agent->>Script: same command without --dry-run
    alt code subject
        Script->>Diff: mode uncommitted or commits
        Diff->>FS: write changes-{UUID}.diff
    end
    Script->>FS: choose next rev{J}
    Script->>OC: opencode run --agent ... --model ... PROMPT
    OC->>Rev: load agent prompt + permissions
    Rev->>FS: write review file
    OC-->>Script: console transcript
    Script->>FS: write {review}.log
    Script->>FS: read review file
    Script-->>Agent: stdout = review report
```

Rules the launching agent must follow:

- Always run `--dry-run` first and show the resolved review file path.
- Do not modify the generated prompt; it is the reviewed contract with the reviewer agent.
- Do not add `--auto`, `--thinking`, or verbosity flags.
- Allow at least 10 minutes for the real run.
- Present the report in full; do not apply fixes unless explicitly asked.

## 4. Author and validate a skill

1. Use `.agents/skills/agent-sop-author/SKILL.md` to design parameters, steps, constraints, examples, and troubleshooting.
2. Put deterministic logic in `scripts/`; keep `SKILL.md` concise (under 500 lines).
3. Create the skill under `skills/` if it is distributable, or under `.agents/skills/` if it is development-only.
4. Run `.agents/skills/agent-sop-author/validate-skill.py <skill-dir>` after every change and fix all errors.
5. If the skill is a third-party derivative, run the compliance workflow below.

## 5. Record third-party content

1. Verify the upstream license and copyright from the upstream repository; stop on copyleft.
2. Ensure `LICENSES/<SPDX-ID>.txt` exists with the full text.
3. Verbatim copy: keep files byte-identical, add a `LICENSE` sidecar, and add no headers.
4. Modified derivative: keep the upstream license, add a `LICENSE` sidecar stating the changes, and set the `license` frontmatter field for skills.
5. Update `THIRD-PARTY-NOTICES.md` (project URL, copyright, license, status, per-file table, verbatim NOTICE quote).
6. Add or update the matching `REUSE.toml` annotation group.
7. Run `uvx reuse lint` until it reports full compliance.

## 6. Run the tests

```mermaid
flowchart TD
    A[make test] --> B[make lint + make typecheck]
    B --> C[tests/run.sh]
    C --> D{flags}
    D -->|default| E[collect test-*.sh]
    D -->|--e2e| F[collect all]
    D -->|--e2e-only| G[collect test-e2e* only]
    E --> H{basename test-e2e*}
    F --> I[run every suite]
    G --> I
    H -->|yes| J[skip]
    H -->|no| I
    I --> K{any failure?}
    K -->|no| L[exit 0]
    K -->|yes| M[exit 1]
```

`make test` first runs the Python quality gates over every `PYTHON_SCRIPTS` directory (`uvx ruff check`, `uvx ruff format --check`, and `uvx mypy --python-version 3.11` run once per scripts directory), then the hermetic suites. Hermetic suites must not touch the network, spend tokens, or write outside `.local/`. Live suites run real opencode or Docker sessions and are gated behind `--e2e`.

The autonomous-pdd live suite additionally requires Docker, a mode-600 `~/.mistral_key`, and `timeout`; it builds the image, runs the SOP scripts against a fixture repository, launches a real Manager container, and checks the artifacts, commits, verdicts, and run export. `E2E_TIMEOUT_SECS` bounds the session (default 3600) and `E2E_KEEP_CONTAINER=0` removes the container afterwards.

CI (`.github/workflows/tests.yml`) runs `make test` and the aletheia pytest suite on pull requests and pushes to `main`; it does not run the live e2e suites.

## 7. Review with Mistral Vibe (alternative surface)

1. Install with `make install` so `.vibe/` lands in the project.
2. Start Vibe with the `ponytail-reviewer` agent.
3. The agent loads the `ponytail-review` skill, reads the artifact, and writes `.review.md`.
4. Read-only enforcement comes from the agent instructions plus `[tools.bash]`/`[tools.write_file]` permissions.

The Vibe path is independent of `run-review.sh` and does not produce revision-numbered review files or a `.log` transcript; it is a manual alternative to the opencode orchestration.

## 8. Review agent changes with aletheia

```mermaid
sequenceDiagram
    participant Agent as Coding agent (MCP host)
    participant Al as Aletheia MCP (stdio)
    participant FS as Working directory
    participant GUI as Review GUI (loopback HTTP)
    participant U as User

    Agent->>Al: record_baseline(paths)
    Al->>FS: snapshot pre-change content
    Al-->>Agent: url + recorded / marked_for_creation
    Agent->>Al: edit(...) then edit("new.py", "", content)
    Al->>FS: atomic write, automatic baseline on first change
    Agent->>U: shows the constant review url
    U->>GUI: reviews live diffs at /review
    U->>GUI: approve (adopt) / save-edit / reject (rollback)
    GUI->>FS: baseline content restored for rejected files (created files deleted)
    Agent->>Al: get_change_status()
    Al-->>Agent: live drift, decided files gone
```

Recommended host setup: add the `aletheia` stdio MCP server and set `disabled_tools = ["edit", "write_file"]` so every file change (edit *and* creation) flows through the baseline-aware `edit` tool. The reminder hook from `aletheia setup` covers the remaining side channels (shell commands).

## 9. Run PDD unattended (autonomous-pdd)

### 9.1 Setup and image build

1. From the epinoia checkout, run `python3 skills/autonomous-pdd/scripts/setup.py` (or `-g` for a global install, or a `TARGET_DIR` argument).
2. `setup.py` installs the skill to `.agents/skills/autonomous-pdd/` and the harness templates to `.vibe/autonomous-pdd/`, replacing previous installs.
3. It then calls `build_image.py`, which builds `autonomous-pdd:v{VERSION}` and `autonomous-pdd:latest` with `skills/` as the context.
4. The image bakes `pdd`, `ponytail-review`, and `codebase-summary` at `/opt/skills`, plus `verdict.py` and `run_manager.py`; the Vibe CLI is pinned by `ARG VIBE_VERSION` and installed last.

### 9.2 Host-side SOP

```mermaid
sequenceDiagram
    participant Op as Operator
    participant Agent as Host agent
    participant CP as create_project.py
    participant SC as scaffold_pdd.py
    participant GC as gen_container_config.py
    participant LC as launch_container.py
    participant DK as Docker
    participant M as Manager (container)

    Op->>Agent: run autonomous-pdd with parameters
    Agent->>CP: clone/verify checkout
    CP-->>Agent: absolute checkout path
    Agent->>SC: scaffold PDD project
    SC-->>Agent: initial commit message
    Agent->>Agent: git add + commit in checkout
    Agent->>GC: generate run directory
    GC-->>Agent: env-var table
    Agent->>LC: launch with the same parameters
    LC->>DK: docker run (detached, host uid/gid, :z mounts)
    DK->>M: entrypoint starts Vibe Manager
    LC-->>Agent: operator report
    Agent-->>Op: report + live-mount caution
```

The host agent must pass every acquired parameter to each script, must not compute `checkout_root` or `{project_dir}` itself, and must not run `docker build`/`docker run`/`docker exec` in place of the scripts. The launcher refuses a run directory generated with different parameters.

### 9.3 In-container Manager workflow

```mermaid
flowchart TD
    S([Start]) --> RS[Reconstruct state:<br>summary.md + git log]
    RS --> A1A[Architect instance 1:<br>codebase summary, idea honing,<br>research]
    A1A --> A1B["Architect instance 2<br>(fresh context):<br>detailed design"]
    A1B --> DR1[Reviewer advanced:<br>design review round n]
    DR1 --> DA{Verdict: Ship?}
    DA -- no --> AR[Architect: rebuttal + revise design]
    AR -- rounds < max_design_review_rounds --> DR1
    AR -- budget exhausted --> IP
    DA -- yes --> IP[Architect: implementation plan<br>+ append summary phases]
    IP --> ST1[For each implementation step m]
    ST1 --> C1[Coder: implement step m]
    C1 --> BR[Reviewer basic:<br>early code review round]
    BR --> BAV{Ship or basic budget done?}
    BAV -- no, budget left --> CF[Coder: fixes + rebuttal]
    CF --> BR
    BAV -- yes --> AR2[Reviewer advanced:<br>late code review round]
    AR2 --> AAV{Ship or budget done?}
    AAV -- no, budget left --> CF2[Coder: fixes + rebuttal]
    CF2 --> AR2
    AAV -- yes --> NXT{More steps?}
    NXT -- yes --> ST1
    NXT -- no --> FR[Reviewer advanced + Coder:<br>final review rounds]
    FR --> FRD{Ship or budget done?}
    FRD -- no, rounds left --> CFX[Coder: fixes + rebuttal]
    CFX --> FR
    FRD -- yes --> CS[Manager: refresh the codebase summary]
    CS --> PRS[Manager: append ## PR summary]
    PRS --> E([End: a human pushes the branch])
```

The Manager runs `verdict.py` before reading any review. On exit 1 it applies a safety-biased judgment fallback and records the parser failure and its basis in `summary.md`; on exit 2 it stops the loop cleanly and records the command and stderr. Every phase, review round, and implementation step is committed with the grammar in `data_models.md`. An exhausted review budget records open findings and proceeds; it never blocks forever.

The Manager also bounds each subagent's context instead of letting one context serve the whole run. It retires a Coder instance after `max_coding_rounds_per_coder` coding rounds and a Reviewer instance after `max_review_rounds_per_reviewer` review rounds (the basic and advanced reviewers keep separate counters), spawning a fresh instance of the same config that reconstructs its state from the PDD artifacts and `git log` in a fixed read order and continues the same loop; the loop budgets, not the respawn limits, bound the total rounds. The final review always starts with a fresh Coder and advanced Reviewer. The Architect is spawned twice: codebase summary, idea honing, and research first, then the design, rebuttals, and implementation plan. Each retirement appends `- {agent_config} instance {ordinal} retired after {rounds} round(s)` to the `## Respawn log` section of `summary.md`, so respawns are reconstructable on resume. The rendered limits appear in every agent file as lifecycle context; only the Manager enforces them, because only the Manager spawns and retires subagents.

### 9.4 Resume and publish

- If the session stops, re-run **only** `launch_container.py` with the same parameters. The fresh Manager reconstructs the phase from `git log` and `summary.md`, finishes interrupted work, and continues.
- Do not re-run `create_project.py` or `scaffold_pdd.py`.
- If the run directory is missing or drifted, re-run `gen_container_config.py` first.
- When the run ends, push from the host with the commands the launcher printed and open the PR from `## PR summary` in `summary.md`.

## 10. Run PDD unattended on a spec-kit workflow (autonomous-pdd-spec-kit)

The `autonomous-pdd-spec-kit` skill replaces the Manager session with a
spec-kit workflow run inside the same container pattern. The host-side SOP is
the sibling skill's with two differences: step 1 runs the sibling's
`create_project.py` unchanged, and step 2's scaffold also writes the
`run-context.md` contract (parameters, artifact layout, commit grammar,
verdict contract, unattended preamble) that every step prompt tells its agent
to read. The run directory holds only `params.json`; the workflow, personas,
and harness tool policies are baked into the image.

Order of operations:

1. `setup.py` verifies the sibling skill, installs this skill, and builds
   `autonomous-pdd-spec-kit:latest` `FROM autonomous-pdd:latest` (the base
   image must exist first).
2. The Dockerfile pins `specify-cli` (`ARG SPECIFY_CLI_VERSION`), bakes the
   workflow package, personas, entrypoint, and harness configs, and builds a
   template spec-kit project (`specify init --integration vibe`, opencode
   multi-install with `--configure-ignore-file`, `specify workflow add
   --dev`) at `/opt/specify-template`, so the run needs no catalogs.
3. The entrypoint `run_workflow.py` copies the template `.specify/` into the
   checkout when missing, writes the Vibe tool policy to `.vibe/config.toml`
   and the opencode reviewer permissions to `.opencode/opencode.json`,
   appends `.specify/`, `.vibe/`, and `.opencode/` to `.git/info/exclude`
   (local-only), and starts `specify workflow run autonomous-pdd-spec-kit`,
   or resumes the saved run id when the persisted run is paused or failed.

The workflow phases mirror section 9.3's shape: intake and design prompts on
`vibe`, then three bounded review loops (`do-while` steps) — design review,
per-step code review inside the implementation loop, final review — with the
review steps on `opencode` (model from `reviewer_model`), verdicts captured
as a final `VERDICT: READY`/`VERDICT: BLOCKED` line, and rebuttal steps on
`vibe` conditioned on a non-READY verdict. Loop conditions are safe-biased
(a truncated or timed-out capture can never read as READY) and compare the
round number, derived from the review artifacts on disk, against the
`max_*_review_rounds` inputs, so the caps hold across resumes; an exhausted
budget appends a `PDD summary update` note to `summary.md` and proceeds. The
implementation loop ends when the coder step's captured output ends with
`DONE`; an optional `gate` step before the final review (input
`enable_final_gate`) resumes headless with
`specify workflow resume <run_id> --input final_gate_verdict=approve`.

Context hygiene is structural: every step is a fresh CLI invocation, so there
are no respawn limits and no in-context state; the contract is
`run-context.md` plus the PDD artifacts plus `git log`, with idempotent
commits (exact-message check) absorbing the engine's at-least-once resume.
