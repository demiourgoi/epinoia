Reviewer: implementing agent (post-hoc ponytail review; not an independent
reviewer instance — see the summary's process note)

What this change does: step 8 runs the validation gates: `make lint`,
`make typecheck`, the hermetic suites, the skill validation, and spec-kit's
`validate_workflow` over the workflow definition.

Checked: `uvx ruff check` and `uvx ruff format --check` clean over all three
scripts directories; mypy (Python 3.11) clean per directory;
`validate-skill.py` at 0 errors / 0 warnings; spec-kit's
`validate_workflow` (run against `github/spec-kit@main`'s engine source)
accepting the workflow definition with zero errors, including the nested
`do-while` loops and the gate verdict binding; the new suite at 95 checks /
0 failures; the full `tests/run.sh` green except
`tests/skills/ponytail-review-pdd/test-run-review.sh`, which fails
identically on `main` in this environment (it needs the `opencode` binary;
CI stubs it) — verified by stashing the change and re-running.

Open, recorded in the summary: no live image build and no unattended run
were executed (no Docker daemon or mode-600 `~/.mistral_key` here), so the
rough idea's success criteria remain follow-ups.

Looks good. Ship.
