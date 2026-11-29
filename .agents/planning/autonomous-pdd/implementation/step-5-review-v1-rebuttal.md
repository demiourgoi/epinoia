# Rebuttal — step 5 review v1

Finding-by-finding response to `step-5-review-v1.md` (verdict `fix 1 first`).

1. **A clone-sourced identity that lives outside `~/.gitconfig` never reaches
   the container** — Accepted; this was a real gap. `identity_env` now passes
   all four resolved `GIT_AUTHOR_*`/`GIT_COMMITTER_*` values whenever the
   identity is resolvable, not only parameter-sourced fields. When the values
   match the mounted `~/.gitconfig` the env vars are redundant, and when the
   clone resolved them from `~/.config/git/config`, the system config, or a
   redirected `GIT_CONFIG_GLOBAL`, they are the only thing keeping the
   Manager's first commit alive — which is exactly what R3's "regardless of
   whether a `~/.gitconfig` exists" requires. Tests updated: the main
   construction case now asserts the four `GIT_*` argv values (its fixture
   identity comes from an external `GIT_CONFIG_GLOBAL`), the per-field mix is
   a positive assertion for both fields, and a new XDG fixture puts the
   identity only in `$XDG_CONFIG_HOME/git/config` and asserts it reaches the
   container.

2. **A missing `git` crashes with a traceback** — Adopted. The launcher now
   checks `shutil.which("git")` beside the docker check and exits 3 with
   `git is required`. A new case runs the launcher with docker present and
   git absent and asserts exit 3 plus the hint.

3. **Parameter drift between the generator (3a) and the launcher (3b) is
   invisible** — Adopted. `gen_container_config.py` now writes a host-only
   `params.json` beside `env.txt` (outside the mounted `vibe/` subtree)
   recording the branch, the three budgets, and the read-only paths. The
   launcher reads it and exits 2 on any mismatch, naming the field; a missing
   or unreadable record exits 2 with the generator hint. Tests cover a drifted
   design budget, a drifted branch, drifted read-only paths, and a run
   directory whose `params.json` was removed. The file is an addition to the
   R6 run-directory layout, but it is unmounted and contains no secret, so it
   cannot leak into the container or the agents' commits.

Validation: `make test` passes — ruff check, ruff format check, mypy, and the
588-check autonomous-pdd suite — and `uvx reuse lint` passes (224 files).

All findings are addressed. If the round budget is to be used, a
`step-5-review-v2.md` confirmation is requested.
