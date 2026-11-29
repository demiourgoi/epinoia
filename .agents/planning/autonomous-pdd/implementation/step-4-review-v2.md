What this change does: Round 1 of the step 4 review, answered. All five
Nice-to-haves findings are adopted: the working agreements now scope the
commit grammar to the skill's runtime, the network-egress posture and the
empty-`PDD_RO_PATHS` rule are recorded in the plan, every agent denylist
gained the precedent's directory-escape entries, and the Manager template
uses the `{{verdict_script}}` placeholder. The golden fixtures were
regenerated and the suite grew to 457 checks.

## Round 1 confirmation, finding by finding

1. **Commit-grammar scoping** — Adopted faithfully. The working agreements
   now say the grammar is the in-container Manager's runtime contract
   (R9, mapped 1:1 to phases by the resume clause) and that host-side
   development commits that cannot be rewritten are not a violation of
   it. That records the supervisor's ruling exactly where the withdrawn
   finding came from, so no future round can re-derive it from the plan
   text.
2. **Network-egress posture** — Recorded in the Step 4 notes: the
   Architect's `curl` and the Coder's package managers are deliberate,
   the container is the trust boundary, the key never enters it, and a
   future reader must not "tighten" the allowlists without replacing
   what they enable.
3. **Directory-escape denylist entries** — `git -C`, `git --git-dir`,
   `git --work-tree`, `cd`, and `pushd` are now in every template's
   denylist under their own comment; the Shell Rules text is literally
   true again. The suite asserts all five entries for all five
   generated agents (17 denylist entries per agent now), and the golden
   fixtures match the regenerated output.
4. **Verdict-script single source** — The Manager template renders
   `python3 {{verdict_script}}` in the Steps text and the bash allowlist;
   the generator's constant is the only value source. The suite asserts
   the placeholder in the template and the rendered
   `python3 /opt/skills/verdict.py` allowlist entry — both sides of the
   render are pinned.
5. **Empty `PDD_RO_PATHS`** — Better than the suggested note: the
   no-mount case prints an empty value cell with the meaning
   "leave `PDD_RO_PATHS` empty (or unset) and add no `--add-dir` flags",
   so there is no placeholder string to forward. The Step 4 implications
   pin the same rule for Steps 5–6, and the suite asserts the empty
   value and the absence of both the placeholder and `/ro/` grants.

## Findings

None. The only new code is the `env_var_table` empty-case branch —
small, correct, and asserted from both sides. The plan's Step 4 notes
record the round.

## Verification

- Ran the suite myself: 457 checks, 0 failures.
- Ran the quality gates myself: ruff check, ruff format --check, and
  mypy — clean.
- Hand-checked the rendered outputs: the regenerated manager allowlist
  contains the literal verdict entry and the new denylist entries, and a
  fresh no-mount run prints the empty `PDD_RO_PATHS` cell with the
  instruction wording.
- `make test` (full) and `uvx reuse lint` (219 files) are reported green
  in the rebuttal; not re-run in this review.

Verdict: Ship.
Not checked: the real Vibe CLI's allow/deny and glob semantics remain
bash-glob approximations until the Step 8 E2E suite runs against the
pinned CLI; `uvx reuse lint` was not re-run.
