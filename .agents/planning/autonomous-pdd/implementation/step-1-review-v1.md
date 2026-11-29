What this change does: Step 1 of the autonomous-pdd skill. It creates
`skills/autonomous-pdd/` with `scripts/verdict.sh`, a small parser that reads a
review file and prints `ship` or `fix`, plus its hermetic test suite and repo
wiring (Makefile `SKILLS`, `test-install.sh`, REUSE annotations, a placeholder
`SKILL.md`). The parser is the deterministic approval gate for every review
loop of the future unattended agent, so its correctness is safety-critical.

## Design compliance (checked against `design/detailed-design.md`)

- **Layout** ("Skill directory layout", R1): `scripts/verdict.sh` in place;
  `assets/`, `harness/vibe/agents/`, `references/` exist in the working tree.
  Git cannot carry empty directories, so a fresh clone gets them when Steps
  4–7 add files there. No functional gap.
- **Script contract** ("Script contracts" table): exit 0 + `ship` on
  `Verdict: Ship.` or `Looks good. Ship.`; exit 0 + `fix` on `Verdict: fix …`
  or a numbered `Must fix` finding; exit 1 on no parseable signal. All match.
  Two extensions exist: a missing or unreadable file also exits 1 (the plan
  says so; the design table does not mention it) and a usage error exits 2
  (recorded in the implementation notes).
- **Verdict grammar** ("Verdict grammar", R8): approval forms, fix forms,
  case-insensitive, bold tolerated — all match. The `Must fix` fallback fires
  only when no verdict line exists, which is what R8 says ("even without a
  parseable verdict line"). The extra precedence rules (a `fix` line beats a
  `Ship` line in a contradictory review; `Must fix` findings beat
  `Looks good. Ship.`) are not in the design but lean toward "not ship",
  the direction R8's "biased to safety" asks for. I verified all three by
  hand: contradictory → `fix`; `Verdict: Ship.` + Must fix findings → `ship`
  (per R8 the fallback does not apply); Must fix findings +
  `Looks good. Ship.` → `fix`.
- **Testing strategy**: every fixture the design lists for `verdict.sh`
  (`Verdict: Ship.`; `Looks good. Ship.`; `Verdict: fix …`; `Must fix`
  fallback; missing signal → exit 1) is in the suite, plus case, bold, CRLF,
  and guard cases. Suite placement follows the recorded deviation
  (`tests/skills/autonomous-pdd/`, discovered by `make test`).
- **Compliance** (R1, working agreements): REUSE annotations cover every new
  file; the skill is in the root `Makefile` `SKILLS` and the mirrored
  `SKILLS_LIST`; the planning-docs glob also covers this review file.
- **Recorded deviations** are sound: the Step 7 pull-forward (placeholder
  `SKILL.md`, Makefile, `test-install.sh`) is forced — `test-install.sh`'s
  registry guard fails on a skill directory without a `SKILL.md` — and pure
  bash instead of "bash + grep" is leaner than the plan asked for, not less.

## Findings

**Must fix:** none.

**Should fix:**

1. **The precedence rules are not tested** (`skills/autonomous-pdd/scripts/verdict.sh:L109-124`,
   `tests/skills/autonomous-pdd/test-autonomous-pdd.sh`)
   - **What this is:** The final four `if` blocks decide the verdict:
     fix line → ship line → Must fix fallback → `Looks good. Ship.`. This
     order is the safety core of the gate and is documented in the script
     header and the implementation notes.
   - **Problem:** Every fixture has at most one signal in it. If someone
     later reorders the blocks — say `ship` before `fix` — all 26 checks
     still pass, and a contradictory review ("Verdict: Ship." plus
     "Verdict: fix 1.") then prints `ship`. The same holds for the other two
     precedence decisions.
   - **Fix:** Add three fixtures: ship + fix lines in one file → `fix`;
     `Verdict: Ship.` plus numbered Must fix findings → `ship` (the fallback
     only applies without a verdict line, per R8); Must fix findings plus
     `Looks good. Ship.` → `fix`. I built these three by hand; they behave
     as recorded today, so the tests will pin the behavior, not change it.
   - **If we skip it:** A future edit can silently flip the gate to approve
     contradictory or must-fix reviews, and no test fails.

2. **Speculative prefix tolerance widens approval beyond the design grammar**
   (`skills/autonomous-pdd/scripts/verdict.sh:L45,L47,L50`)
   - **What this is:** The verdict and "Looks good" regexes also accept a
     bullet (`- `), a quote (`>`), and any leading indent before
     "Verdict:" / "Looks good. Ship.".
   - **Problem:** The reviewer writes both forms at column zero, and the
     design tolerates only case and bold. The extra prefixes create a false
     approval path. Concrete case, verified by hand: a review with no
     verdict line that shows an example approval in an indented code block
     (`    Verdict: Ship.`) sets the ship flag; if that review also has
     numbered Must fix findings, the quoted line counts as an explicit
     verdict, beats the fallback, and prints `ship`. The fixes are skipped
     with no human in the loop. (A quoted `Looks good. Ship.` is less
     dangerous: Must fix findings outrank it, so that combination still
     prints `fix`.)
   - **Fix:** Delete the `(-[[:space:]]+)?[>]?` fragments from
     `re_verdict_line`, `re_verdict`, and `re_looks_good` — the Must fix
     label keeps its bullet, that form is real. In `re_verdict` the value
     capture then becomes group 1, so `BASH_REMATCH[2]` becomes
     `BASH_REMATCH[1]`. No existing fixture changes: they are all at
     column zero. Off-format files then exit 1 into the Manager's judgment
     fallback, which is the safe path the design already defines.
   - **If we skip it:** One off-format review that quotes the grammar can
     silently approve code with must-fix findings.

**Nice to have:**

3. **Pin the exit-code contract for the Manager before Step 4**
   (`skills/autonomous-pdd/scripts/verdict.sh:L8,L25-28`, plan Step 4)
   - **What this is:** The design defines exit 0 (parsed) and exit 1
     (judgment fallback). The script adds exit 2 for a usage error, which
     the design does not mention.
   - **Problem:** R8 wires only exit 1 to the fallback. When Step 4 writes
     the Manager prompt, "anything else" is undefined: does exit 2 mean stop
     cleanly, fall back, or retry?
   - **Fix:** One sentence in the plan's Step 4 guidance: exit 2 is a caller
     bug — the Manager stops cleanly and records it; it is neither an
     approval nor a judgment-fallback trigger.
   - **If we skip it:** The Manager prompt may handle the third exit code
     inconsistently, decided by whoever writes that prompt.

## Verification

- Ran the new suite myself: 26 checks, 0 failures.
- Ran the three precedence probes by hand; all match the implementation
  notes and R8.
- `make test` is green per the author; `uvx reuse lint` and
  `validate-skill.py` (deferred to Step 7 for the placeholder `SKILL.md`)
  were not re-run during this review.

Verdict: fix 1 and 2 first.
Lean: -3 speculative regex fragments (finding 2); no whole lines.
Not checked: `uvx reuse lint` was not re-run in this review; it is reported
passing in the implementation notes.
