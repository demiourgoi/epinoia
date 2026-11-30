# Final review — round 1 (ponytail format)

**What this change does:** This PDD project turned the `autonomous-pdd` rough idea into a complete, distributable skill at `skills/autonomous-pdd/`: a supervised host-side SOP (clone into a disposable checkout, scaffold the PDD tree, generate the Vibe run config, launch a Docker container) plus an in-container Vibe Manager that drives Architect, Reviewer, and Coder subagents through bounded review loops and commits every phase, round, and step. The planning record — rough idea, nine clarification rounds, research notes, a five-revision design reviewed by two reviewers across three rounds each, an eight-step implementation plan with per-step reviews, and the summary — is committed next to the code. The full gate (hermetic suites, skill validator, REUSE lint, `make install` smoke) and a live E2E run (49 checks, 0 failures) are reported green.

Load assumed for this review: a future maintainer extending the skill (Vibe bump, new harness) who reads the design and plan as the spec, and an operator running the skill one repository at a time.

## What I checked and found sound

- **Idea honing traces into the design.** All nine answers land in R1–R9 without drops or contradictions: Q1 → R9 + SOP step 4 (human pushes), Q2 → R2 `checkout_root`/`untracked_*`, Q3 → R3 step 1 fail-fast, Q4 → R8 loop semantics (sequential basic-then-advanced, both must approve or exhaust), Q5 → R5 mounts (`~/.npmrc` typo fixed, `~/.m2` read-write), Q6 → baked image + `build_image.py` split, Q7 → R6 env vars + checkout-relative artifact paths, Q8 → local clone on the host, Q9 → host-agnostic scripts.
- **The review process followed its own rules.** No review target exceeded its budget (design: 3 rounds per reviewer; steps 1–7: ≤3 rounds each, all ending in a Ship verdict; step 8 exhausted its budget with the fix confirmed by the passing live run, exactly as its round-3 review records). Rebuttals exist for every round that had findings; GLM round 3 had zero findings and correctly has no rebuttal. Review files follow the `ponytail-review` output contract, including verdicts and `Not checked` lines.
- **The shipped skill matches the rough idea.** All thirteen parameters, five agent templates, the pinned-Vibe Dockerfile baking exactly `pdd`, `ponytail-review`, `codebase-summary` (not `ponytail-review-pdd`), `setup.py`/`build_image.py`, both required reference links, the MIT `LICENSE` sidecar, and `verdict.py` with the grammar the round-1 design reviews forced (both approval forms, column-zero anchoring, precedence pinned by fixtures).
- **The reviewers' open items were closed.** The two "Not checked" flags from the design reviews (`--prompt-file` + `--agent` in programmatic mode, multi-`--add-dir` composition) are asserted by the live E2E run, which passed.

## Must fix

1. **The canonical design still asserts a security boundary the project itself proved false** (`design/detailed-design.md` R5, the `MISTRAL_API_KEY` bullet, and Appendix A, the `--env-file` row)
   - **What this is:** Both places say the mode-600 `--env-file` means "the key never exists inside the container — no agent can read or copy it into a commit — and it stays out of `docker inspect` metadata".
   - **Problem:** Step 6 review round 1 (`implementation/step-6-review-v1.md`, finding 1) proved both halves false: Docker copies `--env-file` values into the container process environment (Vibe must read the key to call the API), so the key is visible in `docker inspect .Config.Env` and readable by any shell command via `/proc/self/environ`. The shipped `README.md` and `SKILL.md` state the corrected boundary, but the design is the canonical spec and opens with "Standalone document: readable without the other PDD project files" — a design-only reader learns a boundary that does not exist, in the unsafe direction: the container allows network egress by design, so "no agent can copy it out" is exactly the claim an operator must not rely on.
   - **Fix:** Correct the two sentences to the README's wording — or, smallest and consistent with the agreed option-(b) no-in-place-revision rule, add a short "Post-approval corrections" note at the top of the design pointing to the plan's Step 6 notes and the README "API key boundary" section.
   - **If we skip it:** The PR ships a spec that contradicts the shipped behavior on a security property, and the test suite guards only the README wording — anyone regenerating docs or tightening permissions from the design reintroduces the overstatement.

## Should fix

2. **The design's permission model describes enforcement the pinned Vibe cannot do** (`design/detailed-design.md` R6, "Generated agent files" and the "Union rule"; plan Step 8 notes)
   - **What this is:** R6 specifies per-agent explicit allow/deny lists, the session-level union rule, and a reviewer `write_file` allowlist that "never" accepts rebuttal files — as enforced properties.
   - **Problem:** The live run proved Vibe 3.1.5 ignores agent-file `[tools.*]` allow/deny lists, and an agent-level `permission` only narrows: `bash = "ask"` silently denied `git add`, `git commit`, and `python3` headless. The shipped templates therefore carry no per-agent tool blocks; "only the Manager commits" and the reviewer write constraint are instructions, not enforcement. The README and templates record this correctly — only the design still teaches the broken model.
   - **Fix:** Fold into finding 1's corrections note (or one paragraph in R6): the effective policy is the generated global `[tools.*]` block; per-agent restrictions are instruction-only on Vibe 3.1.5 and enforced by the global denylist plus the container boundary.
   - **If we skip it:** The next maintainer to touch `harness/vibe/agents/*.tpl` reads R6 as the spec, re-adds per-agent blocks, and the Manager stalls headless — a bug class only a live run catches again.

3. **The summary's deviation record misses three facts about how this project actually ran** (`summary.md` "Recorded deviations" and "Next steps"; the git history of this repository)
   - **What this is:** The summary is the closing record, with a section for deviations from the agreed process.
   - **Problem:** Three deviations are unrecorded: (a) the step 4–8 and design-phase commits use `autonomous-pdd: …` messages plus one `WIP fixing e2e tests` commit, not the `PDD implementation step {m}` grammar that the plan's Step 3 notes say would resume from Step 4 — phase reconstruction from commit messages does not work on this history (the plan's working agreements pre-authorize the exception, but nothing points to it from the summary); (b) the project ran directly on `main`, already pushed to `origin/main`, so the Next steps line "A human pushes the branch and opens the PR" cannot happen; (c) design-review files carry a `-ml4-`/`-glm-` infix because two reviewers ran in parallel, not R9's `detailed-design-review-v{n}.md` naming.
   - **Fix:** Three bullets in "Recorded deviations", and reword the Next steps line to: the work is already on `origin/main`; append `## PR summary` as the closing record.
   - **If we skip it:** Anyone auditing this PDD record against R9 finds mismatches with no explanation, and the closing instruction tells a human to do something already done.

## Nice to have

4. **The summary's overview names the superseded script** (`summary.md`, the "Overview of the design" paragraph)
   - **What this is:** The overview says approval detection is "deterministic first (`verdict.sh`: …)", while the same file's "Recorded deviations" says the scripts were ported to Python and the `.sh` names are historical.
   - **Problem:** The overview teaches the pre-port name to a reader who has not reached the deviations section; the shipped parser is `scripts/verdict.py`.
   - **Fix:** One word: `verdict.sh` → `verdict.py` in that paragraph.
   - **If we skip it:** A reader greps for a file that does not exist.

---

**Verdict: fix 1, 2 and 3 first.** The shipped skill itself — scripts, templates, image recipe, tests, and the corrected README/SKILL documentation — is in strong shape: every rough-idea requirement and all nine clarification answers trace into it, the review loops respected their budgets with verdicts that chain correctly, the live E2E run closed the reviewers' open items, and the recorded deviations (Python port, `:z` mounts + host uid/gid, exact model ID, instruction-only tool policy, review-file commit rule, separate e2e directory) are all real and well documented where operators and maintainers will look. What remains is the record's own consistency: the canonical design contradicts the shipped behavior on the API-key boundary and the permission model (findings 1–2), and the summary under-reports how the run itself was executed (finding 3).

**Not checked:** The hermetic gates (`make test`, `uvx reuse lint`, `validate-skill.py`), the live E2E run, and the working-copy state were not re-executed in this review session; their green status is taken from the plan's implementation notes and the summary, which agree with each other and with the committed artifacts I read. The git history was inspected first-hand for finding 3.
