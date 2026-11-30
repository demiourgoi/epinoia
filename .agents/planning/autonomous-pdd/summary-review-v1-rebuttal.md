# Rebuttal — final review v1

Finding-by-finding response to `summary-review-v1.md` (verdict
`fix 1, 2 and 3 first`). All four findings are accepted and applied. The
design's reviewed text is preserved unchanged under the agreed option-(b)
no-in-place-revision rule; the corrections are recorded in a new section at
the top of the canonical design.

1. **The canonical design still asserts a security boundary the project
   proved false** — Accepted. Added a `## Post-approval corrections` section
   to `design/detailed-design.md`, after the standalone-document comment and
   before the Overview. It states the real API-key boundary inline: the
   mode-600 `--env-file` is unmounted, so the key is never a *file* inside
   the container and never appears in the live-mounted checkout, but it is
   still a container process environment variable (Vibe must read it to call
   the API), visible in `docker inspect .Config.Env` and readable from
   `/proc/self/environ`; agent instructions keep it out of commits but are
   not a cryptographic boundary. The note points to the README's "API key
   boundary" section and the plan's Step 6 notes, and declares itself
   authoritative where the R5 bullet and the Appendix A `--env-file` row
   contradict it. Those two passages are left unchanged, per the
   no-in-place-revision rule the review names.

2. **The design's permission model describes enforcement the pinned Vibe
   cannot do** — Accepted. Folded into the same corrections note: the
   effective policy is the single global `[tools.*]` block in the generated
   `config.toml`; Vibe 3.1.5 ignores agent-file allow/deny lists, and an
   agent-level `permission` can only narrow the session's (a narrowing such
   as `bash = "ask"` is silently denied in programmatic mode). The shipped
   agent templates carry no per-agent tool blocks, so "only the Manager
   commits" and the reviewer write constraint are instructions, enforced by
   the global denylist, the container boundary, and the prompts. The note
   points to the README's "Agents" section and the plan's Step 8 notes. R6's
   "Generated agent files" and "Union rule" bullets are left unchanged for
   the same reason.

3. **The summary's deviation record misses three facts about how this
   project actually ran** — Accepted. Added three bullets to "Recorded
   deviations":
   - the design-phase and Step 4–8 host-side commits use
     `autonomous-pdd: …` messages (plus one `WIP fixing e2e tests` commit),
     not the `PDD implementation step {m}` grammar; only Steps 2–3 carry the
     runtime grammar. The plan's working agreements pre-authorize this for
     host-side commits that cannot be rewritten (already pushed, or named by
     supervisor direction), so phase reconstruction from commit messages
     does not work on this history — the grammar is the in-container
     Manager's runtime contract, not this development history's;
   - the project ran directly on `main` and is already pushed to
     `origin/main`, so the design's "a human pushes the branch and opens the
     PR" step cannot happen for this project; the closing record is the
     `## PR summary` section;
   - the design-review files carry a `-ml4-`/`-glm-` reviewer infix
     (`detailed-design-review-{ml4,glm}-v{n}.md`) because two reviewers ran
     in parallel, not R9's `detailed-design-review-v{n}.md` naming; the
     round number is still the `v{n}` suffix, and the rebuttals follow the
     same infix.

   Reworded "Next steps" accordingly: final review round 1 is complete, and
   the remaining action is to append `## PR summary` and commit
   `PDD summary update` as the closing record; the work is already on
   `origin/main`, so no branch push or PR opening remains. The Status
   paragraph now records the completed review round instead of saying it
   still follows.

4. **The summary's overview names the superseded script** — Accepted.
   `verdict.sh` → `verdict.py` in the "Overview of the design" paragraph.

**Also applied** (not from this review): the corrections note's third bullet
records the script-language correction — the deterministic scripts are
Python 3 (standard library only), and the design's `.sh` names are
historical — so a design-only reader does not hit the same stale-name
problem the review found for `verdict.sh` in the summary. The plan's
"Language correction" section remains the detailed record. The summary's
"Overview of the design" paragraph also described the pre-implementation
permission model ("explicit allow/deny lists over a session-level union
rule"); it now states the effective global `[tools.*]` policy and that
per-agent restrictions are instructions, matching finding 2's correction
and the "Recorded deviations" section.

Validation: the edits are confined to planning markdown. `uvx reuse lint`
passes (the `.agents/planning/autonomous-pdd/**` annotation covers the new
rebuttal file), and `make test` passes (five suites). Re-running the
hermetic suite reports 646 checks, so the Status paragraph's 643 — the
Step 8 count before the post-implementation shell-expansion assertions — is
corrected to 646, and the plan's post-implementation correction now records
the same count. The review's "Not checked" items (the live E2E run and
the working-copy state) were not re-executed as new evidence here; the
review's own evidence stands.
