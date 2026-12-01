# Step 3 review, round 3: Manager respawn protocol

Scope: implementation step 3 with its round-1 fix — commits `f88cbcc` ("PDD
implementation step 3") and `52d0462` ("PDD code review step 3 round 1";
`2fbfb13` added only the round-2 review file). Files:
`skills/autonomous-pdd/harness/vibe/manager-prompt.md.tpl`,
`skills/autonomous-pdd/harness/vibe/agents/pdd-manager.toml.tpl`, the two
regenerated manager golden fixtures, the `manager respawn protocol` group in
`tests/skills/autonomous-pdd/test-autonomous-pdd.sh`, and the plan/summary
bookkeeping. Read against design C3's manager bullets, C5 rules 1-6 (plus
rule 7's design text), D4, the Error Handling rows, `implementation/plan.md`
(Working agreements, Step 3 and its notes), rounds 1-2 with the round-1
rebuttal, and the connected code: the generator, the architect/coder/reviewer
templates, `lib.sh`, the e2e suite, and `AGENTS.md` rule 19 (the commit
grammar). This round looks for what the basic rounds did not: each rule as a
decision procedure, the counter/ordinal arithmetic in a long run, trail-naming
consistency, harness promises, and whether the tests can fail at all.

## What this change does

It writes the instance respawn protocol (rules 1-6: naming and ordinals,
counters with the run-total-minus-log subtraction, retirement, the fresh
final-review pair, handover, review-trail naming) into the Manager prompt as
one subsection and into the Manager agent file's named steps, splits the
design phase into delegations 1a/1b with the single `PDD design for {branch}`
commit after 1b, adds the Phase 6 re-read rule to both files, annotates the
workflow mermaid with the four respawn points, regenerates the two manager
golden fixtures, and adds the 49-assertion hermetic group that pins the
rendered text. The round-1 fix moved the design-phase exception into the
general resume rule (prompt Phase 0 step 3, agent Step 1's MUST) and made the
two diagram limit labels edge-agnostic.

## Checks I ran

**Each rule as a decision procedure (no judgement, no memory outside the
files).**

- Every rule names the artifact it reads. Ordinals: `1 + the number of
  `## Respawn log` lines` recorded per config in summary.md (committed or
  dirty). C: one per `PDD implementation step {m}` commit plus one per
  existing `implementation/step-{m}-review-v{n}-rebuttal.md` /
  `summary-review-v{n}-rebuttal.md`, with design rebuttals and `verdict.py`
  explicitly excluded. R: authored review files, split by
  `floor({{max_impl_step_review_rounds}}/2)`. Architect: the design commit
  plus the `pdd-architect` log line. Since-last value: run total minus the
  rounds recorded in the log, with a mismatch handled as a recorded judgement
  call. Nothing asks the Manager to recall a value the files do not carry.
- Early ship: a shipping round writes no rebuttal, so C is unaffected; R
  still counts the review file; both loops stop early and the counters
  reconstruct from the files that exist. Budget exhaustion: the exhausted
  final round of the step/final loops writes no rebuttal (stated); the design
  loop's rebuttal is an architect delegation and is named as never counting
  toward C. Unparseable verdict: an exit-1 round decided as fix writes one
  rebuttal (stated); exit 2 stops the loop (pre-existing rule) and writes
  nothing. Failed delegation: no artifact, no increment, a retried delegation
  is the same round (stated in both files).
- Resume: I walked a dirty tree at every interruption point through both
  rendered files — before 1a, mid-1a, between 1a and 1b, after 1b before the
  commit, mid-review-round, and mid-final-loop — and each routes to one
  consistent action. The mid-1a and between-1a-and-1b cases (round 1's and
  round 2's findings) stay closed: the exception's "made only after 1b
  returns" clause blocks the premature design commit, and Phase 1 / Step 2
  finish 1b's work and commit it as the design commit.
- Cadence divergence, checked and safe: the prompt says to rebuild the
  counters "before your first spawn of a session", the agent file's MUST
  says "before every spawn". The stricter reading subsumes the weaker one
  and both texts reach the same session (the entrypoint pairs the prompt file
  with the agent file), so no rule depends on memory the other file forbids.
- Rules 1-2 count a `## Respawn log` whose write rule (rule 7) is Step 4's
  content. That is the plan's order, disclosed in the step notes, accepted
  in round 1, and the branch ships as a whole; within this step the counting
  rules are complete and consistent.

**Counter/ordinal arithmetic in a long run (the round's target scenario).**

- I simulated the rules exactly as written — ordinal = 1 + log lines per
  config, retirement before each delegation when since-last has reached the
  limit, the log line appended before the fresh spawn, the forced final pair
  — over a six-step run (impl budget 4: rounds 1-2 basic, 3-4 advanced; two
  steps ship inside the basic loop, one exhausts all four rounds; design and
  final loops with a fix round each; limits 2 and 3). The coder retired six
  times and the final review forced a seventh reset: per config the ordinals
  were strictly increasing (coder 1..8, basic 1..4, advanced 1..3), every
  retirement recorded exactly the retiring instance's since-last rounds,
  since-last never went negative, and a simulated crash+resume before every
  delegation reconstructed the identical state from the artifacts alone. A
  coder retired twice and then the final review yields ordinals 1, 2, 3 and
  a fresh instance 4 — the log-count formula cannot collide at the forced
  reset, which was design review round 3's fix.
- A resume inside the final loop (before round 1's commit) re-runs "start
  with rule 4's fresh pair": the extra retirement lines record zero or the
  pre-crash rounds, the subtraction and the ordinals stay correct, and only
  the log grows by two lines. Benign, no rule needs to forbid it.
- Handover completeness: rule 1 requires each spawn message to state the
  rounds the previous instance served, the exact input files (the nine-item
  D4 reading list), the exact output files, and the acceptance checks; item 7
  of that list names all previous review rounds and every rebuttal. Both
  manager files carry that list exactly once (Step 2's occurrence-count
  assertions still pass), and the reviewer and coder templates' own naming
  rules agree with it.

**Review-trail naming vs the phases and the commit grammar.**

- Rule 6's three stems (`design/detailed-design-review`,
  `implementation/step-{m}-review`, `summary-review`) and the
  `-v{n}-rebuttal.md` suffix match exactly what Phases 2, 4 and 5 write, and
  the three round commits match the prompt's Commits section and `AGENTS.md`
  rule 19 verbatim. The reviewer template's "use the next free round number"
  and the coder template's rebuttal file names derive the same names, so a
  respawned instance and the Manager cannot disagree.
- Rule 2's counter anchors name the review shapes exactly
  (`<stem>-v{n}.md`), so rebuttal files cannot inflate R; rule 6's
  `<stem>-v*.md` glob is the reading list, not the counter, and the two do
  not collide in the counter text.

**Harness promises.**

- The protocol names no environment variables; the two `PDD_MAX_*` vars
  exist (Step 1) and reach the templates as rendered numbers, not env names.
- It promises no new concurrency or spawn volume: delegations stay
  sequential (`max_concurrent_subagents = 1`, unchanged) and the protocol
  changes which instance serves a round — every delegation was already one
  `agents_spawn` call, so retirement changes naming, not the spawn count.
  `max_subagents = 4` is untouched and was already exercised by the
  pre-change per-round delegations.
- "A subagent instance is one `agents_spawn` context" restates the design's
  Appendix A harness contract (fresh context per spawn). That contract is
  the standing caveat every review of this design carries: treated as given,
  verified only by the live e2e suite (Step 4), not re-verified here.

**Test proportionality — would an ignored protocol fail a test?**

- Hermetically the protocol is wording plus bytes, by design: a deleted or
  renamed rule, a swapped or hard-coded limit (the explicit `4`/`1` render),
  a moved diagram label, or any unregenerated drift fails the group or the
  golden comparison. I verified every per-file pattern in the group matches
  exactly one line in each rendered manager file, so each assertion fails
  for its own reason.
- A Manager that ignores the protocol can only fail live. The designed
  detector is Step 4's e2e trace (both limits at 1 make the final-pair lines
  mandatory and the architect line unconditional). The e2e suite contains no
  such assertions today, which is correct: Step 4 is pending and its plan
  section carries them.
- The one regeneration-proof blind spot is the carried-over optional finding
  below.

**State of the suites and artifacts.**

- `tests/run.sh`: `test-autonomous-pdd.sh` 810 tests / 0 failures (including
  the byte-for-byte golden comparison and the byte-identical manager
  mermaid assertion); `test-validate-skill.sh` 31/0, `test-compute-diff.sh`
  33/0, `test-run-review.sh` 87/0; `tests/test-install.sh` 42/54 on the
  recorded missing-`make` sandbox gap, unchanged. No Python changed in this
  step, so the ruff/mypy gates carry over.
- Independently of the suite: the two workflow mermaid blocks are
  byte-identical (templates and fixtures), no fixture contains a leftover
  `{{...}}`, the rendered limits and budgets appear in both manager fixtures,
  and only the two manager fixtures changed under `fixtures/golden-run/`
  across the two step-3 commits.
- The round-1 rebuttal's claims hold in the current files: the exception
  lives once per file in the general resume rule, Phase 1 / Step 2 keep only
  the routing, "once, after 1b returns" is intact, the two limit labels are
  edge-agnostic, and `summary.md`'s Open findings records the
  design-review-4 closure. The plan's Step 3 notes and summary.md's step-3
  sections match the commits (45 → 49 assertions, suite 806 → 810, the two
  regenerated fixtures).
- The working tree is clean; my scratch files stayed under the gitignored
  `.local/`.

## Findings

### Nice to have (optional — excluded from the fix list; carried over from round 2 and re-verified)

1. **The assertions pin the round-1 exception's wording, not its home**
   (`tests/skills/autonomous-pdd/test-autonomous-pdd.sh:1181-1184`)
   - **What this is:** the two assertions the round-1 fix added. Each greps
     a rendered manager file for a phrase of the new exception sentence
     (`is the exception: delegations 1a and 1b share the single`,
     `a dirty tree from an interrupted 1a stays uncommitted`).
   - **Problem:** they pass wherever the sentence sits. Round 1's finding was
     a placement bug — the exception existed only in the design-phase text
     while the general resume rule stayed unconditional. An edit that moves
     the sentence back under the design phase
     (`manager-prompt.md.tpl:187` / `pdd-manager.toml.tpl:214`), restores
     Phase 0 step 3 / the Step 1 MUST to the unconditional form, and
     regenerates the fixtures in the same commit (every template-touching
     step regenerates) keeps both patterns matching one line each, keeps the
     golden comparison green, and leaves the suite green. No assertion pins
     the ordering: the only other resume-text assertion (`:1028`,
     'Reconstruct the current state') is presence-only, and I grepped the
     whole suite — nothing else touches Phase 0 step 3 or the Step 1 MUST.
     This is round 2's optional finding, re-verified today; it was excluded
     from that round's fix list and stays excluded from this one.
   - **Fix:** two lines with the `assert_line_after` helper that
     `tests/skills/autonomous-pdd/lib.sh:103-116` already provides (used
     elsewhere for the Dockerfile layer order): in the per-file loop, assert
     the exception line precedes the design-phase heading —
     `'^### 1\. Design phase$'` for the prompt, `'^### 2\. Run the design
     phase$'` for the agent file. The rendered text does not change, so no
     fixture regeneration is needed.
   - **If we skip it:** the suite protects the sentence, not the placement
     fix it was added for, so the exact round-1 regression can return green.
   - **Concrete failing case:** a later template pass (for example Step 4's
     regeneration) lifts "The design phase is the exception: …" out of
     Phase 0 step 3 back under the design phase and regenerates both manager
     fixtures. The suite stays green, yet a session that dies mid-1a resumes
     by "finishing" 1a and commits `PDD design for feature/x` with only the
     honing and research files; Phase 1's first routing key then reads "both
     instances done" and the detailed design never runs.

## Not checked

- Live Vibe `agents_spawn` fresh-context semantics and the `--e2e` suite —
  the standing caveat in `summary.md`; this round is hermetic text plus
  suites.
- The earlier rounds' mutation runs were not re-executed; pattern uniqueness
  (each pattern exactly one line per rendered file), the byte-identical golden
  comparison, and the green suite run above stand in for them.

Verdict: Ship.
