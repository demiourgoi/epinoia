# Rebuttal — step 7 review v1

Finding-by-finding response to `step-7-review-v1.md` (verdict `fix 1 first`).

1. **`env.txt` can be committed by an unrelated repository holding the
   checkout** — Accepted; this was a real unguarded path. The generator now
   checks the run directory's placement before writing the key:
   `git -C <run_dir> rev-parse --is-inside-work-tree`; if it is inside a work
   tree and `git -C <run_dir> check-ignore -q -- env.txt` fails, the script
   exits 2 and names the remedy (add `*.run/` or `env.txt` to that
   repository's `.gitignore`, or move the checkout outside any work tree).
   It also removes any existing `env.txt` on that failure, so a stale key
   never stays one `git add -A` away from a commit. A deliberate gitignored
   placement passes. Tests: a wrapper repository around the checkout exits 2
   with the remedy and no key; a pre-existing `env.txt` is removed on the
   repeated unsafe run; the same fixture with `*.run/` in the wrapper's
   `.gitignore` exits 0 and writes a mode-600 `env.txt`. The README's "Run
   directory" section and the SKILL.md troubleshooting name the error.

2. **`env.txt` cleanup and rotation are not documented** — Adopted. The
   README's "API key boundary" now says the key stays on disk until it is
   changed: regenerate with a new `MISTRAL_API_KEY` to overwrite it,
   regenerate with the key unset to remove it, or delete
   `{run_dir}/env.txt` after the run to take the key off disk. Rotating the
   key means regenerating the run configuration with the new key exported.

3. **Re-installing over an older skill leaves its removed files behind** —
   Adopted, with the replacement option. `setup.py` now removes the
   installer-owned destination directories before copying (unlinking a
   symlink instead of following it), so an upgrade cannot leave a stale
   script or template behind. Tests: a reinstall over a tree containing
   `scripts/obsolete.py` and `.vibe/autonomous-pdd/obsolete.tpl` removes both
   and keeps the current files. The README's setup section notes that a
   reinstall replaces those directories.

Validation: `make test` passes (ruff check, ruff format check, mypy, and all
five hermetic suites — the autonomous-pdd suite is now 719 checks), and
`uvx reuse lint` passes.

All findings are addressed. If the round budget is to be used, a
`step-7-review-v2.md` confirmation is requested.
