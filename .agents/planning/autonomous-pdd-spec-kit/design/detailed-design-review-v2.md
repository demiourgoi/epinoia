Reviewer: implementing agent (post-hoc ponytail review; not an independent
reviewer instance — see the summary's process note)

What this change does: re-review of the design and the shipped artifacts
after round 1's eight fixes: the Dockerfile user ordering, the merged
opencode config, the per-line exclude check, the `specify` guard, the
verdict/DONE token rules in the prompts and persona, the shared
`CONTAINER_CHECKOUT` constant, the module-level imports, and the example
path.

Checked: every round-1 fix at the exact file and line it claimed to change
(`assets/Dockerfile` USER switching; `run_workflow.py`'s merge, per-line
exclude, and which-guard; the three verdict prompts and the DONE prompt;
`reviewer.md`'s reply discipline; `scaffold_pdd.py`'s import and the
droped constants; `setup.py` and `gen_container_config.py` imports; the
SKILL.md example); the gates after the changes (`make lint`,
`make typecheck`, the 95-check hermetic suite, and spec-kit's
`validate_workflow`, all green); and a fresh scan for the same finding
classes (user/permission boundaries, silent replacements, idempotence,
token anchoring, duplicated constants).

One residual, recorded rather than hidden: the token rules are prompt-level
enforcement, not a parser — a reviewer that violates them anyway can still
produce a false READY. The truncation/timeout guards bound the other
half of that risk; a stricter gate would need a custom workflow filter,
which the design deliberately avoids (no catalog or extension packages).

Looks good. Ship.
