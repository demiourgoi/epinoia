# Rebuttal to design review round 1

Rebuttal to `design/detailed-design-review-v1.md` (`Verdict: fix 1, 2, 3,
and 4`). The previous design revision is archived verbatim as
`design/detailed-design-r1.md`; the canonical `design/detailed-design.md`
has been revised in place. All four must-fix findings are fixed, and all
four optional nice-to-haves are fixed too (each was a one-sentence or
one-bullet text change). No finding is rejected.

## Must fix

1. **C3 vs Testing Strategy contradiction on which rendered files carry the
   placeholders and the D4 read list — FIXED.** I picked the review's option
   (a), which is also what the requirements clarification already specified:
   **every** rendered file — `manager-prompt.md.tpl` and all four agent
   templates (`pdd-manager.toml.tpl`, `pdd-architect.toml.tpl`,
   `pdd-coder.toml.tpl`, `pdd-reviewer.toml.tpl`, the latter rendered twice
   as the two reviewer variants) — gains in its Basic context both (i) the
   D4 handover reading list plus the fresh-instance sentence, and (ii) a
   "Respawn limits" line rendering `{{max_coding_rounds_per_coder}}` and
   `{{max_review_rounds_per_reviewer}}` next to the review budgets (the
   reviewer template and the two manager files already render `{{max_*}}`
   budgets today — verified against the templates; the architect and coder
   templates gain the line). `manager-prompt.md.tpl`'s Phase details carry
   the same D4 list for the Manager session itself. C3 now says this in one
   place, and the Testing Strategy's rendered-content assertions read
   exactly as written: the rendered `manager-prompt.md` and all five agent
   files each contain both rendered respawn numbers and the D4 list.

2. **Coder respawn counter did not exclude design-review files — FIXED.**
   C5 rule 2 now names the stems: C counts +1 per `PDD implementation step
   {m}` commit plus +1 per round whose review file is
   `implementation/step-{m}-review-v{n}.md` or `summary-review-v{n}.md` and
   whose `verdict.py` result is `fix`. `design/detailed-design-review-v{n}.md`
   **never** counts toward C, because those fix rounds are Architect
   delegations (rebuttal + design revision), not coder ones. The
   concrete case from the review (design round 1 `fix` + step 1 commit +
   step round 1 `fix` → intended C = 2) now reconstructs as C = 2 on
   resume, preserving R10.

3. **No on-disk trace of respawns — FIXED.** New C5 rule 7 ("On-disk
   trace"): at every retirement/respawn the Manager appends one line to a
   `## Respawn log` section of `summary.md` —
   `- {agent_config} instance {ordinal} retired after {rounds} round(s)` —
   appended below `## Project parameters` and committed with the same
   grammar commit as the round that triggered the respawn. The Testing
   Strategy gains a hermetic rendered-text assertion that the manager
   prompt/agent contain this rule, and an e2e assertion that with both new
   parameters set to 1 the live `summary.md` contains a `## Respawn log`
   section naming at least the mandatory final-review fresh pair
   (`pdd-coder`, `pdd-reviewer-advanced`) — R4 makes that pair unconditional,
   so every live run with limits 1 must show it. The central mechanism is
   now observable in the artifacts, not only in the prompt.

4. **R5's PR-summary clause implemented nowhere — FIXED.** C3's manager
   bullets gain the closing-phase rule: Phase 6 re-reads the latest
   `design/detailed-design.md` and `implementation/plan.md` **from disk**
   before writing `## PR summary`, and derives the PR summary from those
   files (not from session memory) — exactly the rough idea's "the Manager
   must rely mostly on the detailed design and the implementation plan".
   A hermetic rendered-text assertion covers the rule alongside the other
   manager-prompt checks, so Appendix D's full-coverage claim is now true
   for R5's second clause as well.

## Nice to have (all fixed — each was cheap)

5. **Golden-fixture regen args incomplete — FIXED.** The recipe now names
   the full fixture argument set of the "golden files" test group: branch
   `feature/gen`, `--max-design-review-rounds 4
   --max-impl-step-review-rounds 3 --max-final-review-rounds 2
   --read-only-mount-paths /deps/alpha,/deps/beta`, plus the fixture values
   for the two new flags. (`{{mounts}}` renders from the read-only paths, so
   omitting them would indeed produce a different golden file.)

6. **Architect instance-2 keyed on the file, not the commit — FIXED.** C5
   rule 2 now keys the split on the `PDD design for {branch}` commit (the
   same key the phase grammar uses): if the commit exists, both architect
   instances are done; if it does not and the preparation artifacts are
   incomplete (`idea-honing.md` empty or `research/` without files), spawn
   instance 1; otherwise spawn instance 2. An interrupted, uncommitted
   design is finished and committed by phase 0 first, which creates the
   commit, so the documented interrupt case now falls inside the rule.

7. **Instance ordinals repeating at the final-review reset — FIXED.** C5
   rule 1 now derives the ordinal from a per-config **run-total** that never
   resets: `ordinal = 1 + floor(run_total / limit)`. Only the
   since-last-respawn counter resets at a respawn (including the final
   review), so the fresh final-review pair continues the ordinal sequence
   and one ordinal never labels two different instances in a run.

8. **`render_template` over-claim — FIXED.** The Testing Strategy sentence
   now states both directions precisely: `render_template` fails loudly
   when a template uses a placeholder missing from the `values` dict; the
   opposite direction (a `values` entry whose template was never updated)
   is caught by the rendered-content assertions and the regenerated golden
   fixtures, which compare the rendered files byte-for-byte.

## Not changed

- The reviewer's "checked and found sound" list stands (threading table,
  commit grammar, D4 coverage, counter definitions for the ship-early and
  budget-1 cases, deliberate pins in Appendix C, e2e claims).
- The one thing this review environment cannot check — live Vibe
  `agents_spawn` fresh-context semantics — remains treated as the harness
  contract in Appendix A and exercised only by the `--e2e` suite; no design
  change was needed for it.
