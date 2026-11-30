# Design review round 1 — `design/detailed-design.md`

**Reviewed change:** the whole detailed design at
`{project_dir}/design/detailed-design.md` (round 1; no earlier revision and no
earlier review). It designs the change to the `autonomous-pdd` skill
(`skills/autonomous-pdd/`) that prevents subagent context-window exhaustion:
two `max_*_rounds_per_*` parameters, a two-instance Architect split, and
scheduled coder/reviewer respawns. Files it proposes to touch:
`scripts/{scaffold_pdd,gen_container_config,launch_container,run_config}.py`
(CLI flags, summary lines, `params.json`, env vars, drift guard),
`harness/vibe/manager-prompt.md.tpl` and `harness/vibe/agents/*.tpl`
(reading lists, respawn protocol), `SKILL.md`, `README.md`,
`.agents/summary/{interfaces,data_models}.md`; deliberately unchanged:
`config.toml.tpl`, `create_project.py`, `run_manager.py`, `verdict.py`, the
commit grammar, `AGENTS.md` rules 14-19.

**Compliance check (rough idea + clarification record):** all ten
question/answer pairs are consolidated as R1-R12 with none dropped; the three
"Evaluate" questions are answered (the trailing "Can we instead detect" is
read as "detect context exhaustion" and answered by R12); the parameter
names, defaults (2 and 3), validation, and the exact threading table (C1)
match `rough-idea.md`, `idea-honing.md`, and the code as checked out. The
standalone rule holds (no local planning paths; only `{project_dir}`-relative
artifact names and durable external URLs), and the document has the three
required mermaid diagrams (architecture graph, respawn sequence, component
flowchart). The compatibility story is sound as written: a pre-change run
directory lacks the two `params.json` keys, and `check_generated_parameters`
(`launch_container.py:270-300`) dies with exit 2 naming the field on a missing
key, so the refusal-until-regenerated claim matches the code; regeneration
only overwrites the rendered files, and resume is launcher-only anyway.

**What this change does:** the design bounds every subagent context by
construction: the Manager splits the Architect into a preparation instance and
a design/rebuttal/plan instance, retires the Coder after
`max_coding_rounds_per_coder` coding rounds and each Reviewer config after
`max_review_rounds_per_reviewer` review rounds, starts the final review with a
fresh pair, and hands over only through the PDD artifacts on disk, which every
spawned instance must read in a fixed order before acting. The two new
parameters ride the existing `max_*_review_rounds` extension seam end to end
(host CLI → `summary.md` → `params.json`/drift guard → env vars → rendered
template placeholders), so the deterministic plumbing is reused, not
replaced.

## Must fix

1. **C3 and the Testing Strategy contradict each other about which rendered files carry the respawn numbers and the handover read list** (`design/detailed-design.md`, sections "C3. Rendered agent templates" and "Testing Strategy")
   - **What this is:** C3 puts the two placeholders
     `{{max_coding_rounds_per_coder}}` / `{{max_review_rounds_per_reviewer}}`
     only in `manager-prompt.md.tpl` and `pdd-manager.toml.tpl` (budgets line
     plus the new "Instance respawn protocol"); the four agent templates get
     only the D4 reading list and the fresh-instance sentence, and
     `manager-prompt.md.tpl` is not listed as gaining the D4 list. The Testing
     Strategy then requires "the rendered `manager-prompt.md` and all five
     agent files contain the rendered numbers and the respawn/reread
     instructions" and "the rendered Manager prompt/agents contain … the fixed
     handover read order".
   - **Problem:** today `pdd-architect.toml.tpl` and `pdd-coder.toml.tpl`
     contain no `{{max_*}}` placeholders at all (verified: only the manager
     agent, reviewer template, and manager prompt render budgets), so
     "all five agent files contain the rendered numbers" cannot hold under a
     literal C3 implementation, and "Manager prompt … contains the fixed
     handover read order" cannot hold either because C3 gives the D4 list only
     to the agent templates. An implementer who follows C3 writes templates,
     then writes the tests the Testing Strategy names, and the tests fail
     against the templates; the design leaves them to invent where the numbers
     go in the subagent files and whether the prompt file carries the read
     order.
   - **Fix:** pick one reading and write it into C3. Either (a) every agent
     template's Basic context gains a respawn-limits line with both
     placeholders and `manager-prompt.md.tpl`'s Phase details carry the D4
     list (this is what `idea-honing.md` Q3 already says), and the test
     assertion then reads as written; or (b) the numbers stay in the manager
     prompt and manager agent only, and the assertion targets those two files
     for the numbers while the agent files are asserted for the reading list.
     One sentence either way; no code exists yet, so this is a text-only fix.
   - **If we skip it:** the implementation step resolves the contradiction
     silently, the regenerated golden fixtures pin whichever choice was made,
     and the step review fights about intent instead of checking the design.

2. **The Coder's respawn counter does not say which review files count** (`design/detailed-design.md`, section "C5. The Manager's respawn protocol", counter rule 2)
   - **What this is:** C is defined as +1 per `PDD implementation step {m}`
     commit and "+1 for each review round whose `verdict.py` result is `fix`",
     with the note that verdicts are re-runnable "on each review file".
   - **Problem:** design review rounds also end in `fix` verdicts, but their
     rebuttal and revision is an Architect delegation — the Coder never serves
     them — and `design/detailed-design-review-v{n}.md` files sit right next
     to the ones that do count. A Manager reconstructing C on resume by
     running `verdict.py` "on each review file" counts design rounds unless
     the rule excludes them. Concrete case: design review round 1 returns
     `fix`, then step 1 is implemented and its round 1 returns `fix`;
     intended C = 2 (step commit + step fix round), the literal reading gives
     C = 3, so the reconstructed respawn point differs from what the original
     session counted, and R10's "reconstructable on resume" property breaks.
   - **Fix:** name the stems, exactly as the reviewer counter rule in the same
     section already does: C counts `PDD implementation step {m}` commits plus
     `fix` verdicts of `implementation/step-{m}-review-v{n}.md` and
     `summary-review-v{n}.md` only; `design/detailed-design-review-v*.md`
     never counts because those fix rounds belong to the Architect.
   - **If we skip it:** the rendered prompt bakes in one reading and a resumed
     session applies another, so respawn points move between sessions — the
     exact drift the artifact-backed counters exist to prevent.

## Should fix

3. **The respawn protocol leaves no trace, so a run that ignores it still passes every test** (`design/detailed-design.md`, sections "C5" and "Testing Strategy")
   - **What this is:** C5 defines counting, retirement, and spawn-message
     contents, but no rule writes any record of a respawn to an artifact; the
     Testing Strategy says the e2e suite "exercises real respawns" by
     launching with both limits set to 1.
   - **Problem:** the hermetic suite proves the parameters reach every surface
     and that the rendered instructions exist; the e2e suite asserts
     artifacts, verdict parsing, the commit grammar, `PDD_*` env, and
     `export.json` — none of which change if the Manager simply never retires
     anyone. Concrete case: a live e2e run with
     `PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER=1` in which the Manager skips the
     protocol and drives every round through one context; every assertion in
     the design's own test list still passes, and the change's only purpose —
     bounded subagent contexts — silently did not happen.
   - **Fix:** add one C5 rule — the Manager appends a one-line record to
     `summary.md` at each retirement/respawn (agent config, instance ordinal,
     rounds served) — and one e2e assertion that the record exists. With both
     limits at 1 the fresh final-review pair is mandatory (R4), so at least
     one record must exist in every live run.
   - **If we skip it:** the central mechanism of this change is unobservable
     in any run, hermetic or live; a prompt regression in the protocol ships
     green.

4. **R5's PR-summary clause is recorded but implemented nowhere, while Appendix D claims full coverage** (`design/detailed-design.md`, requirement R5, sections C3-C7, Appendix D)
   - **What this is:** R5 carries the rough idea's "The Manager relies mostly
     on the detailed design and the implementation plan for the PR summary",
     and Appendix D states "Every clarification requirement R1-R12 above is
     implemented by C1-C7 and verified in the Testing Strategy; none was
     dropped."
   - **Problem:** no C section touches the closing-summary phase and no test
     covers it: C3's manager bullets are the budgets line, the respawn
     protocol, the phase-1 split, and the mermaid annotation. The D4 reading
     list does make the Manager read the design and plan at session start, but
     nothing tells it to base the end-of-run PR summary on the latest
     artifacts from disk. Concrete case: a resumed Manager that read the plan
     300 turns ago writes `## PR summary` from what its own session happens to
     remember — exactly the failure the rough idea calls out — and no test or
     later review can tell.
   - **Fix:** add one line to C3's manager bullet: the closing phase re-reads
     the latest `design/detailed-design.md` and `implementation/plan.md` from
     disk and derives the PR summary from them (optionally plus one hermetic
     rendered-text assertion alongside the other manager-prompt checks).
   - **If we skip it:** a rough-idea requirement is silently dropped and
     Appendix D's traceability claim is false for R5's second clause.

## Nice to have (optional — not in the fix list)

5. **The golden-fixture regeneration recipe omits the read-only mount flags** (Testing Strategy, "golden fixtures"). The "golden files" fixture generation
   also passes `--read-only-mount-paths /deps/alpha,/deps/beta`; the rendered
   `{{mounts}}` block differs without them, so fixtures regenerated from the
   parenthetical "(branch `feature/gen`, budgets 4/3/2)" alone fail the
   byte-for-byte comparison. Name the full set. Skipped: one confusing red
   test run; the diff names the difference, so it self-corrects.

6. **The Architect instance-2 rule keys on the file, not the commit** (C5,
   counter rule 2). After an interruption mid-design, a dirty, uncommitted
   `design/detailed-design.md` exists and the `PDD design for {branch}` commit
   does not, so neither the instance-1 nor the instance-2 condition matches;
   Phase 0 rescues the run generically, but the design's own documented
   interrupt case falls outside its own rule. Key instance 2 on the missing
   `PDD design for {branch}` commit — the same key the phase grammar already
   uses. Skipped: one extra judgement call in `summary.md` per interrupted
   design phase; the outcome is the same.

7. **Instance ordinals restart at 1 at the final-review reset** (C5 rules 1
   and 4). The counter reset plus the ordinal formula
   `1 + floor(rounds_served / limit)` names the fresh final-review pair
   "instance 1" even when earlier instances of the same config existed, so one
   ordinal can label two different tasks in a run. Either derive the ordinal
   from the run-total rounds served (never reset) or state that ordinals
   restart at the final review. Skipped: mildly confusing spawn messages; each
   message still names its exact task, so nothing is lost.

8. **"A forgotten surface fails loudly" overstates `render_template`**
   (Testing Strategy, "Assertions that prove the respawn rules").
   `render_template` (`gen_container_config.py:186-208`) dies only when a
   template uses a placeholder missing from the `values` dict; the opposite
   forget — `values` entries added, templates never updated — renders
   silently, and that is the "forgotten template update" direction. Drop the
   `render_template` clause and keep the rendered-content assertions as the
   guard for that direction (they already cover it). Skipped: an implementer
   may rely on a check that does not fire in the direction that matters.

## Checked and found sound (no action)

- The C1/C2/D1/D3 threading table matches the code exactly: flags on the same
  three scripts that take the budgets (`create_project.py` correctly excluded —
  it takes none today), `render_summary` insertion point after
  `max_final_review_rounds`, `params.json` keys, drift-guard semantics
  (`generated.get(field) != value` exits 2 naming the field on a missing key),
  `run_env` order, env-var table, `values` dict, and the docs list
  (SKILL.md/README/`interfaces.md`/`data_models.md`; `references/references.md`
  documents no parameters, so it correctly needs no change).
- The commit grammar, the byte-identical manager mermaid assertion, and the
  `floor(n/2)` basic/advanced split rule all match the existing rendered
  Manager prompt and `AGENTS.md` rule 19; the respawn points ride existing
  phase commits only.
- The handover list (D4) covers what a fresh instance needs: the full review
  trail with rebuttals (item 7, C5.6), the design-revision archive
  (`-r{J}` for deltas, item 5, C3 architect step 6), and the plan's
  Implementation notes (item 6); the Manager concludes every round and
  retirement happens only at delegation boundaries (C5 rule 3).
- The counters are well defined for the asked cases: rounds that ship early
  simply leave fewer authored files (the split rule keys on `n`, which is
  fixed by assignment, not by who would have authored later rounds); a review
  that ships inside a step stops that step's loops without touching the
  counters; `verdict.py` re-runs make the reviewer counter reconstructable;
  the basic reviewer with budget 1 authors nothing (`floor(1/2) = 0`), matching
  the prompt's loop rule.
- The design keeps the repo's deliberate pins (Appendix C rejects compaction
  tuning, a second Architect config, and Manager respawn; `config.toml.tpl`
  and the 1M/800k preset stay per `AGENTS.md` rule 10), and the e2e claims
  match the suite as written (budgets of 1 today; env dump greps
  `^PDD_`).

Not checked: the live Vibe `agents_spawn` fresh-context semantics — the
design's Appendix A treats it as the harness contract and cites the docs; only
the `--e2e` suite exercises the real harness, which this review environment
cannot run.

Verdict: fix 1, 2, 3, and 4.
