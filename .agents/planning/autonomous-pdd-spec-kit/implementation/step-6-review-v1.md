Reviewer: implementing agent (post-hoc ponytail review; not an independent
reviewer instance — see the summary's process note)

What this change does: step 6 wires the skill into the repository: the
Makefile `SKILLS` and `PYTHON_SCRIPTS` lists, the `tests/test-install.sh`
mirror list, the `REUSE.toml` annotations, the knowledge base
(`.agents/summary/*`, `AGENTS.md`), and `tests/README.md`.

Checked: the Makefile `SKILLS` list, the suite's `SKILLS_LIST`, and the
actual `skills/` directories agree in both directions (the install suite
asserts it and passes); every new file under the skill and the new test
suite is annotated in `REUSE.toml`; the `typecheck` target's per-directory
mypy loop runs every `PYTHON_SCRIPTS` entry and exits non-zero on the first
failure; the knowledge-base additions state the new skill's behavior and
its follow-ups accurately, including the mypy duplicate-module rationale.

Nothing found beyond the design review round 1 items that touched this
step's files (none did).

Looks good. Ship.
