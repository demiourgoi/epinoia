Reviewer: implementing agent (post-hoc ponytail review; not an independent
reviewer instance — see the summary's process note)

What this change does: step 3 ships the run-config generator
(`gen_container_config.py`, writing the host-only `params.json`) and the
launcher (`launch_container.py`).

Findings: one, from design review round 1, in this step's files — the
function-local `shutil` import in `remove_stale_entries` (round 1 finding
7). Fixed: module-level import.

Checked after the fix: the drift-guard field set matches the generator's
`params.json` exactly (the suite asserts both directions of the mismatch);
the stale `env.txt` / sibling `vibe/` cleanup warns instead of failing; the
launcher's key handling still passes the name only (the suite asserts the
raw key never appears in the docker argv); the mount table and identity
fallback mirror the baseline contract; the report names the container, the
follow command, the workflow, the PR summary, and the publish commands.
The generator never reads `MISTRAL_API_KEY` and writes no key file.

Verdict: Ship.
