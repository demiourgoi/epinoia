# Rebuttal — step 4 review v1

Finding-by-finding response to `step-4-review-v1.md` (Ship, five
Nice-to-haves).

1. **The working agreements still claim the design's commit grammar for
   host-side commits** — Accepted. The Working agreements now scope the
   grammar to the skill's runtime: `PDD implementation step {m}` and the
   review-round messages are what the in-container Manager commits (R9), and
   its resume clause maps them 1:1 to phases. Host-side development commits
   that cannot be rewritten (already pushed, or named by supervisor
   direction) are explicitly outside that contract, so future rounds cannot
   re-derive the withdrawn finding from the plan text.

2. **The network-egress posture is nowhere recorded** — Accepted. The Step 4
   notes now record that the Architect's `curl` and the Coder's package
   managers are allowlisted on purpose: the container is the trust boundary,
   the run is disposable, and `MISTRAL_API_KEY` never enters the container
   (R5's hidden `--env-file`). The note warns against removing them without
   replacing the research fetches and build/test steps they enable.

3. **The denylists dropped the precedent's `git -C`-family entries while the
   instructions claim they are denylisted** — Adopted. Every agent template
   now denylists `git -C`, `git --git-dir`, `git --work-tree`, `cd`, and
   `pushd` under a "directory-escape forms" group, matching
   `.vibe/agents/ponytail-reviewer.toml` and making the Shell Rules text
   literally true. The suite asserts all five entries for all five generated
   agents.

4. **The verdict-script path has two sources of truth** — Adopted. The
   Manager template now uses `python3 {{verdict_script}}` in the design-review
   step and the bash allowlist; the remaining prose mentions of
   `verdict.py` name the tool, not a path. The generator's `VERDICT_SCRIPT`
   constant stays the only value source. A source-level test asserts the
   template contains the placeholder, and the rendered allowlist entry is
   still asserted.

5. **`PDD_RO_PATHS` prints `(none)` for the no-mount case** — Adopted beyond
   the suggested note. The empty case now prints an empty value cell, not a
   placeholder, so there is nothing literal to forward; the meaning cell says
   to leave `PDD_RO_PATHS` empty (or unset) and add no `--add-dir` flags. The
   Step 4 implications pin the same contract for Steps 5–6, and the suite
   asserts the empty value plus the absence of `(none)` and of `/ro/` grants
   in the no-mount case.

Validation: `make test` passes — ruff check, ruff format check, mypy, and the
457-check autonomous-pdd suite, with the golden run directory regenerated —
and `uvx reuse lint` passes (219 files, including this review round's
artifacts).

No findings remain. If the round budget is to be used, a
`step-4-review-v2.md` confirmation is requested.
