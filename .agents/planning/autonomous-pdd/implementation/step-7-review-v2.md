What this change does: Round 1 of the step 7 review, answered — including
the API-key leak vector carried in from the between-steps audit. The
generator now refuses to write `env.txt` inside a git work tree that does
not ignore it (and removes any stale key file on that failure); the
README documents key cleanup and rotation; `setup.py` replaces
installer-owned directories on reinstall instead of merging. The suite
grew to 719 checks.

## Round 1 confirmation, finding by finding

1. **The `env.txt` leak vector** — Fixed and verified end to end with my
   original audit probes, all three outcomes:
   - a checkout inside a wrapper repository → exit 2 with the precise
     remedy (naming the work tree, the two `.gitignore` options, or
     moving the checkout) and **no key written** — the run directory
     holds only `params.json` and `vibe/`;
   - a pre-existing stale `env.txt` on a repeated unsafe run → **the
     stale key file is removed**, so it is never left one
     `git add -A` away from a commit;
   - the same fixture with `*.run/` in the wrapper's `.gitignore` →
     exit 0 and a mode-600 `env.txt` — a deliberate, ignored placement
     passes.
   The check sits in `write_env_file` after the key-presence and
   newline guards and before the write, so the key can never reach an
   unsafe location; the git-missing case dies with exit 3 instead of a
   traceback; the README's "Run directory" section and the SKILL.md
   troubleshooting both name the error (asserted by tests).
2. **Key cleanup and rotation** — Adopted: the README's "API key
   boundary" now says `env.txt` stays on disk until changed —
   regenerate with a new key to overwrite, regenerate with the key
   unset to remove, or delete `{run_dir}/env.txt` after the run;
   rotating means regenerating with the new key exported.
3. **Reinstall leaves stale files** — Adopted with the stronger option:
   `replace_tree` removes the installer-owned destination (unlinking a
   symlink rather than following it, `rmtree` for a directory) before
   copying, for both the skill and the harness templates — and the
   harness install gained the self-install overlap guard it previously
   lacked. Tests plant `obsolete.py` and `obsolete.tpl` in an installed
   tree and assert a reinstall removes both; the README's setup section
   documents the replace semantics.

## Findings

None. The placement check's scope is right (it runs only when a key is
about to be written; the keyless path already removes the file), the
`NoReturn` typing on `die` cleans up the control flow, and the docstring
states the exact threat the check closes.

## Verification

- Ran the suite myself: 719 checks, 0 failures — including the new
  wrapper-work-tree group (exit 2 + remedy, stale-key removal, the
  gitignored pass case, both documents naming the error) and the
  reinstall-replaces group.
- Ran the quality gates myself: ruff check, ruff format --check, and
  mypy — clean on all ten source files.
- Hand probes: the three audit scenarios above, re-run against the fixed
  generator with the same wrapper-repo fixture as the original finding.
- `make test` (full, five suites) and `uvx reuse lint` are reported green
  in the rebuttal; not re-run in this review.

Verdict: Ship.
Not checked: a live container run end to end (Step 8's E2E territory);
`uvx reuse lint` was not re-run.
