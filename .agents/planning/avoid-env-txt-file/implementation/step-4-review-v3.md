# Step 4 review — round 3: advanced (late) code and documentation review

Reviewed change: commits 53b1e09 ("PDD implementation step 4"),
20055a5 (round-1 fixes) and dccaad5 (round-2 review file) — the key-flow
rewrite of `skills/autonomous-pdd/SKILL.md`, `README.md` and
`references/references.md` plus the doc guards in
`tests/skills/autonomous-pdd/test-autonomous-pdd.sh:2075-2132`. Ground truth
checked against `launch_container.py`, `gen_container_config.py`,
`create_project.py` and `run_config.py`.

## Summary of what I verified, and how

- Read the plan's Step 4 section and notes, the design's R7/R8/R10 and
  Testing Strategy, rounds 1-2 and the round-1 rebuttal, then the **whole** of
  the three documents and the whole doc-guard region — not only the diffs.
- **Walked the operator journey end to end using only SKILL.md and
  README.md**: create `~/.mistral_key` (URL, **Advanced**, editor, one raw
  line, `chmod 600`, nothing sourced or exported — stated consistently in
  SKILL.md:58-63, README.md:22-33 and 239-250, references.md:21-24, and
  matching the loader's contract exactly), verify prerequisites, run
  `create_project.py`, scaffold and commit, generate, launch, read the
  report, resume a stopped session, and troubleshoot a missing or wrong-mode
  key. Every command shape matches the scripts' argparse; every claimed
  message string was compared against the code (see next bullet); the
  journey has no dead end and no instruction the code does not follow. The
  three points where a careful reader stumbles are findings 1, 3 and 4
  below; none leads to a harmful action.
- **Compared every claimed message, exit code and run-directory entry
  against the code.** `create_project.py`: exits 2 for dirty
  source/checkout, wrong branch, invalid branch name and git failures, 3 for
  missing git binary and unresolvable identity (`:131-:359`) — SKILL.md's
  step-1 claim is accurate, including the interrupted-run special case whose
  stderr matches SKILL's pitfall and troubleshooting row word for word.
  Launcher: `docker image autonomous-pdd:latest not found` (with the
  absolute-path `setup.py` hint), `checkout_root is dirty`, `no git identity`,
  `read_only_mount_paths entry does not exist`,
  `the run directory was generated with different parameters`,
  `unsupported harness` — all exist verbatim and all exit as documented
  (probed in earlier rounds and re-checked by grep this round). README's
  exit-3 enumeration (:247-249: "missing, unreadable, not mode 600, empty,
  more than one line, or holds a pasted `MISTRAL_API_KEY=…` assignment") is
  exactly the seven K classes, all exit 3 before any `docker run`. Run
  directory: `vibe/` + `params.json` only, `params.json` host-only, no key
  file, only `vibe/` mounted at `/home/agent/.vibe` — all previously proven
  by probe (exact entries, byte-identical `params.json`) and consistent with
  the docs' "The layout holds no key file". The report contents (name,
  follow/shell commands, PR-summary path, live-mount caution, publish
  commands) match `render_report`. Resume guidance matches the code
  (launcher-only; re-run the generator first if `params.json`/`vibe/` are
  missing or drifted — both are exit 2). Key rotation claim ("an edit of
  that file, no regeneration") matches the loader reading the file at every
  launch.
- **Judged the doc guards as a whole** by inventorying all 53 assertions
  (:2075-2132): the per-document loop (11 × 3) pins `~/.mistral_key`,
  `chmod 600`, the key page and the **Advanced** button, and forbids
  `env.txt`, `mistral.env`, `--env-file`, `source ~/.mistral`, `export
  MISTRAL_API_KEY`, the wrapper-refusal wordings and the move-the-checkout
  remedy; the passthrough `--env MISTRAL_API_KEY` is pinned for SKILL.md and
  README.md (:2109-2112); the honesty loop (8 × 2) pins `docker inspect`,
  `/proc/self/environ`, `DEBUG logs`, `only intentional on-disk copy`,
  `before you share or archive` and forbids `holds no secret`,
  `nothing to clean up`, `no cleanup is needed`; two README-specific
  negatives ban the old overstatements. What matters is pinned: no key in
  argv (doc + code), no key in generated files (doc + code), honest residual
  exposure with the delete action, the chmod rule, and no `env.txt` — with
  one exception, finding 2. Brittleness: the remaining too-broad patterns
  are finding 5. Unpinned but acceptable: no doc-level pin of the exit-3
  enumeration (the code pins every exit code), and the troubleshooting
  headings (the code's stderr contract is what must stay greppable, and the
  suite pins that separately).
- **Judged rounds 1-2 on their merits.** Round 1's must-fix is genuinely
  closed: both documents scope the claim to the scripts, name
  `~/.mistral_key` as the only *intentional* on-disk copy, say the run
  directory is not secret-free, give the delete action, and keep the
  `docker inspect`/`/proc`/not-unreadable honesty — and a revert of the
  absolute wording now fails three not-greps plus the two positive guards
  (reasoned through the exact patterns; the suite is green on the current
  text). Round 1's should-fix (the `export MISTRAL_API_KEY` guard) is in at
  :2100 and passes today. Round 1's nice-to-haves are closed (the work-tree
  guard was narrowed to the refusal wordings at :2104-2106; the duplicate
  README assertions were dropped). Round 2's should-fix (SKILL's "delete
  it") is still open and is still a should-fix, not a must-fix: the
  parenthetical "(or at least its `vibe/` session logs)" can only mean the
  run directory, README — the operator-facing manual — names
  `{checkout_root}.run/` explicitly (:222-223), and SKILL.md is relayed by
  the agent; the real defect is that the plan and summary records claim both
  documents name the directory. Round 2's nice-to-haves (guard wording
  brittleness, stale comment) are still open and still nice-to-haves.
- Re-ran the hermetic suite: `test-autonomous-pdd.sh: 767 tests, 0 failures`;
  other hermetic suites green; `test-install.sh` fails only for the absent
  `make` (42 × rc=127, pre-existing). `validate-skill.py` over
  `skills/autonomous-pdd`: 0 errors, 0 warnings; SKILL.md is 374 lines
  (< 500). `git status` stays clean apart from this review file; the probes
  from earlier rounds under the gitignored `.local/` were reused, and this
  round needed no new probes beyond direct message comparison.

## Must fix

None. The round-1 blocker is genuinely fixed and pinned, every
operator-facing mechanic in the three documents matches the code, the
journey has no harmful dead end, and the suite and validator are green.

## Should fix

1. SKILL.md's cleanup instruction still says "delete it", and the plan and
   summary records claim both documents name the directory.
   (`skills/autonomous-pdd/SKILL.md:246`, versus
   `implementation/plan.md:596-597` and `summary.md:406`)
   - **What this is:** carried from round 2, unfixed (no code commit after
     the round-2 review). README tells the operator to "delete
     `{checkout_root}.run/`, or at least its `vibe/` session logs"
     (:221-223); SKILL.md:246 says "before you share or archive a run,
     delete it (or at least its `vibe/` session logs)" — the one
     destructive instruction in the section is the ambiguous one, and
     `plan.md:596-597` / `summary.md:406` state that "both documents now
     say to delete `{checkout_root}.run/`", which SKILL.md does not.
   - **Why it matters:** the parenthetical almost certainly saves the
     reader, so this is not a must-fix — but SKILL.md is the text the agent
     relays, and the planning record now claims a precision the SOP lacks.
   - **Fix:** in SKILL.md:246 replace "delete it" with "delete
     `{checkout_root}.run/`", exactly as README does; the
     `before you share or archive` guard stays satisfied and the plan and
     summary sentences become true.
   - **If we skip it:** an operator relayed the SKILL wording alone could
     hesitate over what "it" is; the record keeps describing a document
     sentence that does not exist.

2. The doc guards pin the chmod rule but not the single-line rule, and the
   name-only passthrough is unpinned in references.md.
   (`tests/skills/autonomous-pdd/test-autonomous-pdd.sh:2083-2107` and
   `:2109-2112`)
   - **What this is:** the per-document loop asserts `~/.mistral_key`,
     `chmod 600`, the key page and **Advanced** in all three documents, but
     no guard anywhere asserts the single-raw-line instruction that all
     three documents carry (SKILL.md:60, :274, :347; README.md:27, :242-243;
     references.md:22). The `--env MISTRAL_API_KEY` passthrough is asserted
     only for SKILL.md and README.md (:2109-2112), although references.md:27
     also states it.
   - **Problem:** a future edit that drops "as a single raw line" from all
     three documents ships green — losing the instruction whose absence
     produces the K6/K7 failures (multi-line and assignment-paste keys), one
     of the two content rules R10's operator story exists to teach; the
     code still catches the bad file (pinned since Step 1), so the operator
     hits a clean exit 3 instead of being told upfront. The task of this
     guard suite is to pin the changed promises, and one of the two named
     content rules is missing. Likewise a silent drop of the passthrough
     from references.md goes unnoticed.
   - **Fix:** one line in the loop —
     `assert_file_grep 'single raw line|one line' "$SKILL_DIR/$DOC"` —
     (all three documents match today: "single raw line" in SKILL.md and
     README.md, "one line" in references.md and SKILL.md:274), and move the
     `--env MISTRAL_API_KEY` assertion into the loop so it covers
     references.md too (it matches there today).
   - **If we skip it:** the single-line rule — the rule that stops the two
     most likely operator mistakes — is the one promise of this step the
     guard suite cannot see.

## Nice to have

3. SKILL.md's key-file troubleshooting entry over-claims the message family
   it explains. (`skills/autonomous-pdd/SKILL.md:340-344`)
   - **What this is:** the entry headed `MISTRAL_API_KEY is not set` says
     "the rest of the message says which: missing file, a directory, the
     wrong mode, an empty file, several lines, or a pasted
     `MISTRAL_API_KEY=…` assignment". In the code, only the missing and
     empty cases carry the heading substring (K1 "is missing", K5 "is
     empty"); the directory, wrong-mode, unreadable, multi-line and
     assignment failures have their own messages — `not a regular file`,
     `must have mode 600 (got 0…)`, `cannot read …`, `must contain a single
     line`, `must contain the raw key only` — none of which contains
     `MISTRAL_API_KEY is not set` (all verified against the loader and by
     the Step-1 probes).
   - **Why it matters:** an operator who lands on this entry from a
     missing/empty file gets a correct remedy, and the other failures are
     self-describing (each names the file and the fix), so nobody takes a
     wrong action — but the sentence tells the reader the heading message
     distinguishes six causes when it can distinguish two. README's
     equivalent row (:303) is worded defensibly ("the rest of the message
     names the problem").
   - **Fix:** reword the first sentence to present the family honestly: a
     missing or empty file reports `MISTRAL_API_KEY is not set`; the other
     key-file failures carry their own messages — and the remedy below
     covers them all.
   - **If we skip it:** the one inaccurate claim in an otherwise
     message-exact troubleshooting section survives.

4. "the key is never a file inside the container" is the absolute cousin of
   the overstatement the guards ban.
   (`skills/autonomous-pdd/SKILL.md:236-237`, `README.md:211`, guard at
   `tests/skills/autonomous-pdd/test-autonomous-pdd.sh:2075`)
   - **What this is:** both documents conclude the scoped sentence with "so
     the key is never a file inside the container", and the guard forbids
     only the old exact form `never exists inside the container` (README
     only). Read absolutely, the sentence is false under the accepted
     residual: Vibe's DEBUG logs in the mounted run home — which is inside
     the container at `/home/agent/.vibe` — may capture the request headers,
     which both documents state two sentences later.
   - **Why it matters:** rounds 1-2 accepted this sentence as launcher-scoped
     ("no script writes it … the launcher mounts no key file"), and the
     adjacent DEBUG caveat plus the delete action keep the paragraphs honest,
     so this is wording tightening, not a reopened defect; but the guard's
     own existence shows the repo considers the absolute form an
     overstatement, and this near-identical sibling is unpinned and present
     in both documents.
   - **Fix:** scope the conclusion — "so no step of this SOP places the key
     in a file inside the container" — or widen the guard pattern to
     `never (exists|is) (a file )?inside the container` so the sibling cannot
     quietly spread.
   - **If we skip it:** a future reader can quote an absolute the same
     paragraph contradicts.

5. Three guard patterns pin exact wording and one bans a legitimate
   sentence. (`tests/skills/autonomous-pdd/test-autonomous-pdd.sh:2123`,
   `:2125`, `:2127`)
   - **What this is:** carried from round 2 (finding 2), still open, plus
     one extension: `only intentional on-disk copy` and
     `before you share or archive` fail on honest rewordings ("the sole
     intentional copy on disk", "before sharing or archiving a run"), and
     the `holds no secret` substring ban — narrower than the old
     "holds no secret at all" it targets — would also block a legitimate
     future sentence such as "`params.json` holds no secret".
   - **Why it matters:** a future honest edit should not have to fight the
     test; over-pinned wording invites deleting the guard instead of
     improving the doc.
   - **Fix:** relax to `intentional on-disk copy`, `before (you
     share|sharing)`, and `holds no secret at all`.
   - **If we skip it:** the next documentation rewording trips a guard that
     is guarding prose, not a promise.

6. The comment above the narrowed work-tree guard still describes the old
   ban. (`tests/skills/autonomous-pdd/test-autonomous-pdd.sh:2102-2103`)
   - **What this is:** carried from round 2 (finding 3), still open: the
     comment says "the phrase itself is what must not return", but the
     guard at :2104 bans the two refusal wordings, not the phrase
     "git work tree" — which is allowed now that a checkout inside another
     work tree is supported.
   - **Why it matters:** the comment invites a later editor to widen the
     guard back to the over-broad form round 1 removed.
   - **Fix:** reword to "the refusal wording is gone; the phrase
     'git work tree' itself is allowed, because a checkout inside another
     work tree is now supported".
   - **If we skip it:** one stale comment misdescribes the very guard it
     documents.

## Verdict

No blocker: the round-1 must-fix is genuinely closed and pinned, the journey
and every claimed message, exit code and run-directory entry check out
against the code, the residual exposure is stated honestly with the action an
operator needs, and the remaining findings are two one-line should-fixes (an
ambiguous pronoun plus two missing guard lines) and wording cleanups that can
all ride with Step 5.

Verdict: Ship
