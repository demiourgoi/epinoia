What this change does: Step 4 in two commits — the Vibe harness templates
(`config.toml.tpl`, four agent templates, the manager prompt) and
`gen_container_config.py`, which renders them into the run directory
`{checkout_root}.run/` and prints the R6 env-var table, plus a follow-up
commit that rewrote every agent's instructions into the `agent-sop-author`
SOP structure and embedded the R8 mermaid workflow in both the Manager's
instructions and the initial prompt. The suite grew to 429 checks,
including golden-file snapshots of the full rendered run directory.

## Design compliance (checked against R6, R7, and the rough idea)

- **Run directory** (R6): `{checkout_root}.run/` sibling, only `vibe/`
  (config, agents, manager-prompt) written for mounting; `env.txt` is an
  unmounted sibling, mode 600, written only when `MISTRAL_API_KEY` is
  set — and removed when it is not, so a rotated key cannot leave a
  stale secret. Tests assert the mode, the absence, and that the key
  never appears inside the mounted `vibe/` subtree.
- **config.toml** (R6): five `[[models]]` presets with the exact R7
  aliases, models, and thinking levels; `skill_paths = ["/opt/skills"]`;
  `max_subagents = 4`, `max_concurrent_subagents = 1`; the GLM entry
  keeps the repo's 1M-context/800k-compact precedent.
- **Agent permissions** (R6): denylists everywhere (remote git, branch
  ops, history rewriting, destructive shell, `sed`/`awk`); read-only git
  allowed for all; `git add`/`git commit` in the Manager's allowlist only
  (asserted present there and absent everywhere else); the union rule
  stated in the Manager file; file tools `outside_workdir = "deny"`; the
  no-grep workaround (`rg`, `read_file` offset/limit) in every template.
- **Reviewer write allowlist** (R6): `*-review-v[0-9].md` and
  `-v[0-9][0-9].md` under the planning tree only — positive and negative
  glob cases are tested, including one-digit and two-digit rebuttals and
  a path outside the planning tree. `permission = "ask"` makes the
  allowlist exclusive in programmatic mode.
- **Reviewer variants** (R7): one template rendered twice with only the
  name, description, scope, and model alias differing — matches R7's own
  wording; the design-review scoping mapping (reviewed change, callers,
  environment) is stated in the reviewer instructions verbatim.
- **Manager prompt** (R8): the mermaid workflow (identical between the
  Manager instructions and the prompt — asserted by extracting both
  blocks and comparing), the resume clause, the verdict-first rule with
  the full exit-code contract (0 carries the verdict, 1 → judgment
  fallback biased to safety, 2 → caller bug: stop, never a verdict), the
  commit grammar, and the guardrails. The floor(n/2) basic/advanced
  budget split and the never-block-on-exhaustion rule are all there.
- **Rough idea**: every agent's instructions follow the `agent-sop-author`
  SOP structure (title, Overview, Parameters with the four acquisition
  constraints adapted to unattended derivation, numbered Steps with RFC
  2119 constraints, Shell Rules, Examples, Troubleshooting), while
  staying harness-specific TOML files — no skill abstraction, as the
  rough idea demands.
- **Script**: `gen_container_config.py` renders with an
  unknown-placeholder check, maps `/ro/{basename}` with `_2`/`_3`
  collision suffixes, prints the full R6 env table with the matching
  `--add-dir` grants, and keeps host paths out of the table. TOML values
  are escaped; I probed a branch name containing `"` and `\` — every
  generated TOML parses. Recorded deviations (env.txt removal on unset,
  no project-tree verification, one-template-two-reviewers, the
  DeepSeek model-ID assumption) are sound and tested where testable.

## Findings

**Must fix:** none.

**Should fix:** none.

**Nice to have:**

1. **The working agreements still claim the design's commit grammar for
   host-side commits**
   (`.agents/planning/autonomous-pdd/implementation/plan.md:L39-45`)
   - **What this is:** The plan's working agreements say "One commit per
     step with the design's grammar: `PDD implementation step {m}`" and
     "commit reviews as `PDD code review step {m} round {n}`". The
     design's grammar is the in-container Manager contract: R9
     enumerates the messages the pdd-manager agent commits inside
     `/workspace` on the project branch so its resume clause can map
     commits 1:1 to phases. This host-side implementation of the skill
     is not that workflow; the skill is not running yet.
   - **Problem:** Round 1 flagged the two ad-hoc step-4 commit names as
     a violation of the plan line; the supervisor overruled it — the
     grammar constrains the skill's runtime, not the development of
     the skill, and the pushed history stays as is. The remaining
     problem is the plan line itself: as long as it says the grammar
     binds host-side commits, any future review round can re-derive
     the withdrawn finding from the plan's own text.
   - **Fix:** One line: scope the agreement to the runtime — the commit
     grammar governs the Manager's in-container commits (R9);
     host-side development commits follow the supervisor's judgment.
   - **If we skip it:** Reviewers keep flagging supervisor-chosen commit
     names, and this disagreement repeats every step.

2. **The network-egress posture is nowhere recorded**
   (`skills/autonomous-pdd/harness/vibe/agents/pdd-architect.toml.tpl:L270`,
   `pdd-coder.toml.tpl:L253-289`)
   - **What this is:** The architect gets `curl`, and the coder gets
     package managers (`pip`, `npm`, `uv`, `cargo`, …) that download and
     run third-party code.
   - **Problem:** Both can move workspace data out or bring code in.
     That is defensible — the container is the sandbox, and build/test
     toolchains are exactly what the design's "run the tests" step needs
     — but the plan never says so, while the env.txt design carefully
     keeps the API key out of the container. An unexplained asymmetry.
   - **Fix:** One paragraph in the plan's Step 4 notes: egress via
     research fetches and package installs is accepted because the
     container is the trust boundary and the API key never enters it.
   - **If we skip it:** A future reader "tightens" security by deleting
     curl or the toolchains and breaks research or the build steps.

3. **The denylists dropped the precedent's `git -C`-family entries while
   the instructions claim they are denylisted**
   (`skills/autonomous-pdd/harness/vibe/agents/*.tpl`, Shell Rules)
   - **What this is:** The repo's `.vibe/agents/ponytail-reviewer.toml`
     explicitly denies `git -C`, `git --git-dir`, `git --work-tree`;
     these templates rely on the exclusive allowlist instead, and every
     template's Shell Rules say those forms "are denylisted and fail
     with a tool error".
   - **Problem:** The effect is the same (an unlisted command is denied
     in programmatic mode), but the stated mechanism is false in the
     letter, and the cheap belt-and-suspenders the repo precedent has is
     gone.
   - **Fix:** Add the three denylist entries (and `cd`/`pushd` if the
     platform's prefix matching treats them as commands) to match the
     precedent, or reword the instructions to "are not allowlisted".
   - **If we skip it:** Nothing breaks; a platform change to allowlist
     semantics would silently reopen the directory-escape forms.

4. **The verdict-script path has two sources of truth**
   (`skills/autonomous-pdd/harness/vibe/agents/pdd-manager.toml.tpl:L147,L336`)
   - **What this is:** The generator passes `{{verdict_script}}` and the
     manager prompt uses it, but the Manager's instructions hardcode
     `python3 /opt/skills/verdict.py` in the Steps text and the bash
     allowlist.
   - **Problem:** A future path change must find the prompt placeholder
     and three literals in the manager template.
   - **Fix:** Use the placeholder in the manager template too (it
     renders inside the TOML strings just like the other values), or
     drop the unused placeholder from the generator's value map.
   - **If we skip it:** One more thing to forget when Step 6 bakes the
     image.

5. **`PDD_RO_PATHS` prints `(none)` for the no-mount case**
   (`skills/autonomous-pdd/scripts/gen_container_config.py:L239-243`)
   - **What this is:** The env-var table prints the literal string
     `(none)` when there are no read-only mounts.
   - **Problem:** It is a table placeholder, not a path list. If Step 5
     or the host agent passes it literally, Step 6's entrypoint would
     try to grant `--add-dir (none)`.
   - **Fix:** Pin the empty case where Steps 5–6 will read it: one line
     in the plan's implications — an empty mount list means pass
     `PDD_RO_PATHS` empty (or unset) and no `--add-dir` flags; never
     forward the placeholder.
   - **If we skip it:** A literal-string bug becomes possible in the
     step that consumes this table.

## Verification

- Ran the suite myself: 429 checks, 0 failures — golden files for all
  seven rendered artifacts match a fresh render, every agent's
  denylist/allowlist and the manager-only `git add`/`git commit` are
  asserted, the reviewer globs pass their positive and negative cases,
  and the two mermaid blocks are byte-identical.
- Ran the quality gates myself: ruff check, ruff format --check, and
  mypy — clean on all five source files.
- Hand probe: a branch containing `"` and `\` renders agent TOMLs that
  all parse (the escaping round-trips).
- `make test` (full) and `uvx reuse lint` are reported green in the
  implementation notes; not re-run in this review.

Verdict: Ship.
Not checked: the real Vibe CLI's allow/deny and glob semantics — the
suite checks them with bash glob semantics and the plan defers
verification to the Step 8 E2E suite; `uvx reuse lint` was not re-run.
