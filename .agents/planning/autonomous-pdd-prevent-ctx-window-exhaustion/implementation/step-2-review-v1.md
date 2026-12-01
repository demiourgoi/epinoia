# Code review — implementation step 2, round 1

What this change does: every rendered Vibe file (the Manager prompt and the
five agent files) now carries the D4 handover reading list, the design's
fresh-instance sentence, and a "Respawn limits" line that renders the two new
parameters. The reviewer, architect and coder templates also gained their
specific handover bullets, the golden fixtures were regenerated, and the
hermetic suite gained a 49-assertion "respawn protocol" group.

Load assumed: none at runtime. These are instruction templates rendered once
per run by `gen_container_config.py`, plus a hermetic suite that greps small
files. No concurrency, data volume or timing concerns apply to this step.

## What I checked

Each rendered file — the Manager prompt plus `pdd-manager`, `pdd-architect`,
`pdd-coder`, `pdd-reviewer-basic`, `pdd-reviewer-advanced` — carries exactly
one reading list, one fresh-instance sentence and one respawn-limits line.
In the six committed fixtures `rg -c` returns 1/1/1 for the three anchors and
9 for the `^  [1-9]\. ` item lines, and the 21-line reading-list block is
byte-identical across the five templates (after normalising
`{{project_dir}}`), as is the fresh-instance sentence and the respawn-limits
sentence. No drifting wording.

Anchors are the ones the design names: the list follows
"- Project parameters: …" in `manager-prompt.md.tpl` (line 13-14), and the
"Read {{project_dir}}/summary.md first" bullet in the architect, coder and
reviewer templates (lines 19-20). The manager agent file uses its
"…before your first decision" bullet instead, which is the only existing
analogue there and is recorded as deviation 3 of the plan's Step 2 notes.

Placement of the per-agent bullets is right: reviewer Step 1 body plus
constraint (`pdd-reviewer.toml.tpl:101-112`) and Step 4 body plus constraint
(`:156-163`); architect Overview two-instance note (`:68-76`), Step 1
reconstruction constraint (`:114-117`) and Step 6 whole-trail reading
(`:180-186`); coder Step 1 body and constraint (`:97`, `:106-109`). The
architect's commit key (`PDD design for {branch}`) appears once in that file,
so the commit-key assertion cannot be satisfied by a duplicate elsewhere.

Placeholders render from the generator's values: `values[...]` has both
entries (`gen_container_config.py:373-374`) and the flags default to 2/3
(`:126-129`). A template that used a placeholder missing from `values`
fails loudly — `render_template` dies with exit 3 naming the placeholders
(`:176-180`), it never renders empty. The agent templates get `toml_escape`
applied, and the regenerated TOML parses (the suite already checks that).

The fixtures are a faithful render, not hand edits: `git diff
HEAD:<template> HEAD:<fixture>` shows only substituted values
(`{{project_dir}}`, `{{checkout}}`, `{{branch}}`, `{{mounts}}`, the three
budget values, the two new limits, the reviewer variant fields) and no other
text change, and no `{{` remains anywhere under `fixtures/golden-run/`. The
golden group (`test-autonomous-pdd.sh:817-825`) still compares all seven
files byte-for-byte against a fresh render on every `make test`, and the
fixtures carry the golden argument set (branch `feature/gen`, budgets 4/3/2,
`/ro/alpha,/ro/beta`, limits 2/3).

Each new assertion fails for its own reason. All greps are file-scoped, the
limit patterns pin the number to its role ("2 coding round(s) and each
Reviewer config", "after 3 review round(s); start the final"), so a crossed,
hard-coded or swapped placeholder fails the default or the explicit 4/1
assertion, and the 4/1 loop exists precisely because the default fixture
cannot separate a hard-coded 2/3 from a rendered one. The count arithmetic in
the notes matches the code: 6×5 + 6×2 + 2×2 + 2 + 1 = 49, suite 687 → 736.
Two small holes are listed below as optional.

The file list matches the commit. Commit `b4785c6` touches the four listed
templates, the test file, the six fixtures, the plan and `summary.md`, plus
`agents/pdd-manager.toml.tpl`, which is outside the listed set and recorded
as deviation 5. No other file was touched, nothing listed was skipped, and
`config.toml.tpl` and both manager mermaid diagrams are untouched, so the
byte-identical mermaid assertion is unaffected.

## Findings

No must-fix findings.

1. **Optional — the nine-item count greps the whole file, not the list**
   (`tests/skills/autonomous-pdd/test-autonomous-pdd.sh:1072-1073`)
   - **What this is:** The only check that the reading list has all nine
     items counts every line in the rendered file that starts with two
     spaces, a digit and ". ".
   - **Problem:** That pattern is not scoped to the reading list. Any later
     step that writes a numbered list nested under a bullet (two-space
     indent) in the Manager prompt or a manager agent file breaks the
     assertion even though the reading list is intact. The count is also
     blind to *which* nine items exist: the item texts are only pinned by
     the regenerated golden fixtures, so the count can be satisfied by
     unrelated numbered lines.
   - **Concrete failing case:** step 3 adds the "Instance respawn protocol"
     rules as a nested numbered list under a bullet in
     `manager-prompt.md.tpl`. The rendered file then has 16 matching lines
     and the suite fails "manager-prompt.md lists all nine handover items
     (got '16', want '9')" while the list is correct.
   - **Fix:** bound the count to the block, reusing the extraction style the
     suite already uses at line 986:
     `sed -n '/^- Handover reading list/,/^- You may be a fresh instance/p' "$RENDERED" | grep -cE '^  [1-9]\. '`.
     Cheaper alternative: keep the whole-file count and add one assertion
     for `  9\. The codebase summaries`, which both bounds the list and pins
     its last item.
   - **If we skip it:** the next template step can trip a false red suite
     and spend its fix loop on a test that is not measuring what it claims.

2. **Optional — the fresh-instance assertion pins only the first half of
   the sentence** (`tests/skills/autonomous-pdd/test-autonomous-pdd.sh:1074-1075`)
   - **What this is:** The design mandates one exact sentence in every
     rendered file: "You may be a fresh instance respawned mid-run;
     reconstruct your state from these files and `git log`, never from
     conversation." The new assertion stops at "mid-run".
   - **Problem:** The tail — "reconstruct your state from these files and
     `git log`, never from conversation" — is the part that actually
     forbids reconstructing from conversation, and nothing asserts it. The
     golden comparison cannot cover it either, because the fixtures are
     regenerated from the same template in the same step.
   - **Concrete failing case:** an edit keeps the literal "- You may be a
     fresh instance respawned mid-run." bullet and drops the second line
     ("these files and `git log`, never from conversation."). All 49
     assertions pass, the fixtures agree with the template, and the
     design-mandated sentence is silently gone.
   - **Fix:** extend the six patterns to
     `'You may be a fresh instance respawned mid-run; reconstruct your state from'`;
     both clauses fit on the same template line, so nothing else changes.
   - **If we skip it:** a later pass can weaken the rule a respawned
     instance depends on, and no hermetic test notices.

3. **Optional — the mutation claims in the Step 2 notes cannot be
   reproduced as written** (`implementation/plan.md:344-360`)
   - **What this is:** Items 1, 3 and 5 report that a template mutation fails
     "exactly" the listed assertions "and nothing else".
   - **Problem:** with the fixtures left untouched, the golden byte
     comparison for the mutated file must fail as well, because the rendered
     file no longer matches the committed fixture. Either the note is
     inaccurate, or the mutation run regenerated the fixtures and the note
     does not say so.
   - **Concrete failing case:** swap the two placeholders in
     `pdd-coder.toml.tpl` and run `tests/run.sh`; in addition to the four
     limit assertions of item 1, "generated agents/pdd-coder.toml matches
     the golden file" fails.
   - **Fix:** add "plus the golden comparison for the mutated file" to items
     1, 3 and 5 (or state that the fixtures were regenerated during the
     mutation). One clause each.
   - **If we skip it:** a later reviewer who re-runs a mutation sees an
     unexpected failure and has to re-diagnose whether the fixture or the
     template is broken.

Not checked: I did not execute `tests/run.sh` in this session; the evidence
above is static (anchor counts, block comparison, template-to-fixture diffs,
assertion enumeration), and the coder's report of 736 tests / 0 failures is
taken as reported. The live `--e2e` suite and real Vibe spawn semantics stay
out of scope for this step.

Verdict: Ship.
