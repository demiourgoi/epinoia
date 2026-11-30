# Rebuttal to design review round 3

Rebuttal to `design/detailed-design-review-v3.md` (`Verdict: fix 1`). The
revision under review is archived verbatim as `design/detailed-design-r3.md`;
the canonical `design/detailed-design.md` has been revised in place. The
must-fix finding is fixed with the Reviewer's proposed formula; both
optional items are fixed too (each was a one-clause text change). No finding
is rejected.

## Should fix (the one must-fix)

1. **Instance ordinal repeats at the final-review reset when
   `run_total mod limit != 0` — FIXED with the Reviewer's log-count
   formula.** C5 rule 1 now derives the ordinal from the respawn log, which
   rule 2 already made part of the counter state:
   `ordinal = 1 + (number of `## Respawn log` lines already recorded for
   that agent config)`, with the Manager appending the retiring instance's
   line (rule 7) **before** spawning the fresh one. Proof of the invariant:
   every retirement/respawn appends exactly one line per config and each
   spawn consumes the current count + 1, so per config the ordinals are
   exactly 1, 2, 3, … — strictly increasing, never repeating, at rule-3
   retirements *and* at rule 4's forced final-review reset. It reconstructs
   on resume exactly like the counters (the log lines are committed or
   dirty-visible, per rule 7). The Reviewer's concrete default-parameter
   case (limit 2, three ship-on-round-1 steps: run_total 3 at the final
   review) now gives the fresh coder ordinal 3 (two prior log lines), not a
   repeated "instance 2"; the architect reproduces 1 and 2 (one line at the
   1a→1b boundary). The old `1 + floor(run_total / limit)` formula is removed
   from rule 1 — that was its only home in the document (verified by search);
   `run_total` remains only in rule 2, where it feeds the since-last-respawn
   subtraction, which is unaffected. Walked default-parameter run: ordinals
   per config are strictly increasing across the final-review reset.

## Nice to have (both fixed)

2. **Manager agent file had no named home for the respawn protocol and the
   phase-6 rule — FIXED.** C3's manager bullet now names the homes in
   `pdd-manager.toml.tpl` (which has `## Steps` 1-8, no Phase details): the
   "Instance respawn protocol" rules go under `## Steps` — the counting and
   reconstruction constraints in Step 1, the retirement/spawn rules in the
   loop steps 3-5 — and the phase-6 re-read rule goes in Step 6 beside the
   existing `## PR summary` constraint. The hermetic "respawn protocol"
   group's greps (manager prompt **and** manager agent) now have an
   implementable placement in both files.

3. **Exhaustion row's "no fix+rebuttal delegation for the exhausted final
   round" was overbroad for the design loop — FIXED.** The Error Handling
   first row now scopes the claim to the step and final loops (where the
   existing workflow mermaid routes an exhausted budget away from the coder
   fix nodes) and notes that the design loop may still write
   `design/detailed-design-review-v{n}-rebuttal.md` on its exhausted final
   round (an Architect delegation) — which never counts toward C by stem
   (C5 rule 2), so the counter conclusion ("C unaffected") is unchanged for
   all three loops.

## Not changed

- Everything in the review's "checked and found sound" list stands: all
  counter walks give single defined answers matching resume equality; the
  respawn log is git-reconstructable; the architect split is safe at every
  interruption point; no assertion names a file/anchor/commit no component
  produces; coverage claims for R1-R12 hold; the deliberate pins
  (Appendix C, `config.toml.tpl`, 1M/800k preset) are unchanged.
- The harness-contract caveat (`agents_spawn` fresh-context semantics) is
  unchanged: treated as contract in Appendix A, exercised only by `--e2e`.
