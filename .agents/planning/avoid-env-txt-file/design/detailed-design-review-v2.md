# Design review round 2 — avoid env.txt in autonomous-pdd

Reviewed change: the revised `design/detailed-design.md`, as a delta against
the archived pre-revision copy `design/detailed-design-r1.md`, together with
the round-1 rebuttal. The touched files are unchanged from round 1:
`skills/autonomous-pdd/scripts/launch_container.py`,
`skills/autonomous-pdd/scripts/gen_container_config.py`,
`skills/autonomous-pdd/SKILL.md`, `skills/autonomous-pdd/README.md`,
`skills/autonomous-pdd/references/references.md`, `AGENTS.md`,
`tests/README.md`, `.agents/summary/*.md`, and the two test suites.

What this change does: unchanged in substance — remove `env.txt` from the run
flow, read the raw key from a mode-600 `~/.mistral_key`, pass
`docker run --env MISTRAL_API_KEY`, delete the generator's key file and its
wrapper-work-tree guard.

What I verified: the full `diff` between `detailed-design-r1.md` and the
revised design (the revision touches exactly the seven fix areas and nothing
else), every rebuttal claim against the revised text and the real code and
tests, and the updated `idea-honing.md` and research notes. All seven round-1
findings are genuinely fixed in the design:

- **Fixture homes (round-1 finding 1):** R9 and the Testing Strategy now name
  every `HOME` the launcher runs under — `$LAUNCH_HOME` (shared by the
  `LAUNCH_NOID`/`LAUNCH_NAMEONLY` variants; verified: both use
  `HOME="$LAUNCH_HOME"`), `$LAUNCH_XDG` (:1472-1481, asserted `assert_rc 0` at
  :1478), `$LAUNCH_SPARSE` (:1529-1537, asserted at :1535), and the e2e
  `HOME="$E2E_HOME"` (test-e2e-autonomous-pdd.sh:95, launch at :147, asserted
  at :155) with `install -m 600 "$HOME/.mistral_key" "$E2E_HOME/.mistral_key"`
  after the real-home prerequisite check — `install` can run there because
  `$E2E_HOME` is created before any launcher call. The claim that the
  `LAUNCH_NO_DOCKER`/`LAUNCH_NO_GIT` runs exit at the binary check before the
  key load is true (both checks precede the image and key checks in
  `main()`). The failure fixtures use a dedicated keyless home, so the K1
  case no longer collides with the valid key in `$LAUNCH_HOME`. Workable.
- **Non-regular file (finding 2):** one validation order now appears
  identically in R2, Components (numbered steps 1-7), Data Models, Error
  Handling (K1-K7), and the Testing Strategy; K2 ("not a regular file" →
  `cannot read … not a regular file`) is split from K3 (mode → `mode 600`),
  and the Testing Strategy's directory case matches the matrix. A directory
  (mode 0755) now deterministically yields the `cannot read` message.
- **R7 overpromise (finding 3):** rescoped to "no code path in this change
  writes the key to disk", with the mounted Vibe home explicitly excluded
  from the absolute claim and the Vibe-DEBUG residual kept under R8; the
  sequence-diagram note was updated to match.
- **Four stale e2e-prerequisite docs (finding 4):** R10 now lists
  `AGENTS.md` conventions 7 and 15, `tests/README.md`,
  `.agents/summary/workflows.md`, and `.agents/summary/dependencies.md`; all
  four locations exist as described (AGENTS.md:101, tests/README.md:50-51,
  workflows.md:117, dependencies.md:78) and the "Docker and a mode-600
  `~/.mistral_key`" wording fits each one-line edit.
- **`KEY=VALUE` paste (finding 5):** K7 (`^(export\s+)?MISTRAL_API_KEY\s*=`)
  is added consistently in R2, Components step 7, Data Models, the K7 matrix
  row, and a new test case (`raw key only` assertion); the message contains
  the asserted substring.
- **`import subprocess` (finding 6):** added to the generator's deletion
  list; verified that `run_git` is its only call site (line 32 vs 202-204).
- **`references.md` guard (finding 7):** the doc guards now pin the
  `env.txt` not-grep on all three skill documents.

I also re-checked the revised design end to end against the code and the test
contracts: the K1-K7 messages keep the `MISTRAL_API_KEY is not set` substring
(K1, K5) and the `mode 600` + `chmod 600` remedy (K3); the exit-2/exit-3
split is unchanged; `params.json` stays byte-compatible; the stale-`env.txt`
unlink, wrapper-repo exit-0 behavior, golden fixtures, and quality gates are
all still accurate; and the failure-fixture cases (missing, directory, mode
644, empty, two lines, bare assignment) are each constructible in the
harness. The rebuttal's line-number citations check out. No round-1 finding
needs re-raising against the design. The revision did leave three small
contradictions in the supporting planning notes (below); none of them is in
the design itself, and the design is the contract the implementation plan is
written from.

## Must fix

None. The revised design is internally consistent, consistent with the code
and the test suites, faithful to the rough idea, and implementable as
written.

## Should fix

1. **`research/test-and-docs-impact.md` now contradicts itself and the design about `tests/README.md`** (§5 "Explicitly untouched" vs §3 and the design's R10)
   - **What this is:** The revision added `tests/README.md` (lines 49-51) to
     §3 of the research note as a file whose e2e-prerequisite paragraph must
     be reworded, matching the design's R10 — but §5, "Explicitly
     untouched", still lists `tests/README.md` as a file that must not be
     changed.
   - **Problem:** Concrete case: the doc-update step is planned or
     cross-checked from the research note, §5 says leave `tests/README.md`
     alone, the line "needs Docker and `MISTRAL_API_KEY`" survives the
     change, and nothing catches it — the hermetic doc guards cover only the
     three skill documents, so the stale claim ships silently. This is
     exactly the failure mode round-1 finding 4 existed to prevent, one
     artifact removed from the design.
   - **Fix:** Delete `tests/README.md` from §5 of
     `research/test-and-docs-impact.md`. One line; §3 and the design already
     say the right thing.
   - **If we skip it:** a planning input contradicts the design on the one
     document class with no test guard, and the stale prerequisite claim can
     survive the change.

## Nice to have

2. **`research/secret-handling.md` still lumps the regular-file check into the mode check** (§"Mode 600 enforcement")
   - **What this is:** The bullet says "require `stat.S_ISREG` and
     `stat.S_IMODE(mode) == 0o600`; otherwise exit 3 with a `chmod 600`
     remedy" — the exact lumping round-1 finding 2 removed from the design.
     The same note's "New data flow" diagram was updated to the split order,
     but this bullet was not.
   - **Problem:** For a non-regular file the design's K2 message has no
     `chmod 600` remedy (`cannot read … not a regular file`), so the bullet
     describes a message the revised design no longer specifies. It cannot
     change the implementation (the design and `failure-modes` matrix are
     the authority and both are split), but a reader of the note alone gets
     the old behaviour.
   - **Fix:** Reword the bullet to the split order: not a regular file →
     K2's `cannot read` message; mode ≠ 0600 → K3's `chmod 600` remedy.
   - **If we skip it:** one supporting note disagrees with the design's
     failure matrix; harmless as long as the design governs.

3. **`idea-honing.md` Q8 item 8 ends with a dangling fragment** (the line "page documents `env.txt` anymore.")
   - **What this is:** When item 8 (`tests/README.md`) was inserted into the
     Q8 impact list, the old item 7 sentence ("…so no page documents
     `env.txt` anymore.") was split, leaving "page documents `env.txt`
     anymore." stranded as a standalone line under item 8.
   - **Problem:** The fragment reads as a broken sentence in the
     clarification record; the impact list itself is complete and correct.
   - **Fix:** Delete the stray line.
   - **If we skip it:** cosmetic only; the design is unaffected.

The revised design fixes every round-1 finding for real, keeps the exit-code,
message, and compatibility contracts intact, and its test plan now works in
both harnesses, so it is sound enough to implement as written.

Verdict: Ship
