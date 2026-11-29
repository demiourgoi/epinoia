What this change does: Round 1 of the step 2 review, answered. The
untracked copy now refuses to overwrite files the target branch tracks
(skipping them with a stderr warning), the step commit was reworded to
the agreed grammar, and the suite grew to 117 checks covering the three
untested branches — remote-URL sources, per-field identity mixes, and
submodules. The dirty-check hint now explains the script's own copied
files. The fixes were folded into the amended step commit, so step 2
remains one commit, as the working agreements ask.

## Findings

**Must fix:** none.

**Should fix:** none.

**Nice to have:** none.

## Round 1 confirmation, finding by finding

1. **Tracked-file collision** — Fixed and verified end to end. The
   candidate loop now checks `git -C "$dest" ls-files --error-unmatch`
   before copying: right after a clone or the clean-checkout
   verification the index equals HEAD, so the check is exact. I re-ran
   my round-1 probe: the source's untracked `notes.txt` colliding with
   the branch's tracked `notes.txt` now keeps the committed content,
   prints only a warning on stderr, keeps stdout to the checkout path,
   and leaves no tracked modification — just the legitimately copied
   untracked files. The fixture in the suite asserts all of that,
   including the clean `git status`. The unasked-for bonus (a failed
   destination-directory creation now exits 2 with a message instead of
   a bare coreutils status) is correct too.
2. **Commit grammar** — Fixed. The step commit is now
   `PDD implementation step 2` and this round's artifacts are
   `PDD code review step 2 round 1`. Both were reworded before pushing,
   so no history was rewritten after the fact.
3. **Untested branches** — Fixed, all three, hermetically:
   - remote: a `file://` source asserts the required `--checkout-root`
     (exit 2), and — a nice addition — that a dirty source's working
     copy is not what gets cloned (the dirty check is correctly skipped
     and the clone comes from committed content), and that no untracked
     files are copied;
   - identity mix: both directions (clone name + email parameter, clone
     email + name parameter) succeed, and both exit-3 cases assert the
     message names only the actually missing field
     (`assert_err_not_grep` is exactly the right tool);
   - submodules: a two-repo fixture with a bumped submodule commit and
     a parent branch pointing at it; the assertion that the checkout's
     submodule sits at the target branch's commit pins the post-switch
     `submodule update` subtlety. The `protocol.file.allow` allow in
     the fixture config keeps it hermetic on modern Git.
4. **Dirty-hint puzzle** — Adopted. The hint now says copied untracked
   files count and that the PDD setup commit clears them; the suite
   asserts both clauses.

The plan's Step 2 implementation notes record the round; the review and
rebuttal fall under the planning REUSE glob; no new files lack
annotations.

## Verification

- Ran the suite myself after the fixes: 117 checks, 0 failures.
- Re-ran the round-1 collision probe by hand: branch content preserved,
   warning on stderr only, stdout clean, no tracked modifications.
- `make test` (5 suites) and `uvx reuse lint` are reported green in the
  rebuttal; not re-run in this review. Only `tests/skills/autonomous-pdd/`
  and the step scripts changed, so no other suite is affected.

Verdict: Ship.
Not checked: live `make test` and `uvx reuse lint` were not re-run here;
both are reported passing in the rebuttal.
