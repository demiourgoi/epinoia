# Rebuttal: design review round 1

All eight findings are accepted; 1–4 and 5 are must-fix by the review's
own grouping, 6–8 were fixed in the same pass because each fix is a few
lines. What changed:

1. **Dockerfile user ordering** — accepted, fixed. The template directory
   is now created and chowned as root (`USER root` … `USER agent`), with a
   comment explaining why; the `specify` steps still run as the agent user.
2. **opencode config replacement** — accepted, fixed. The entrypoint now
   merges the baked `permission` and `provider` keys over the init-written
   `opencode.json` (parsing the existing file defensively, replacing it
   only when absent or unreadable).
3. **Exclude idempotence** — accepted, fixed. Membership is now compared
   per stripped line, so a comment mentioning `.specify/` no longer causes
   duplicate appends.
4. **Missing `specify` guard** — accepted, fixed. `shutil.which("specify")`
   is checked before any call; the failure is the documented exit-3
   message.
5. **Verdict tokens in prose** — accepted, fixed. Every verdict prompt and
   the reviewer persona now require the `VERDICT:` string to appear exactly
   once, only as the final line, and the implementation-step prompt does
   the same for `DONE`. The review is right that the expression language
   cannot anchor a match; the prompt is the enforceable place.
6. **Duplicated container path** — accepted, fixed. The scaffold imports
   `CONTAINER_CHECKOUT` from `run_config.py`; the unused
   `CONTAINER_SKILLS` constant is gone.
7. **Function-local imports** — accepted, fixed. `shlex` and `shutil` are
   module-level imports; the `shlex_quote` wrapper is deleted
   (the `-14 lines` lean estimate came true here).
8. **Example path** — accepted, fixed. Example 1 uses
   `{autonomous_pdd_skill_dir}` like the step text.

Verification after the fixes: `make lint` and `make typecheck` clean, the
hermetic suite 95/95, and spec-kit's `validate_workflow` still accepts the
workflow definition. Round 2 re-review follows in
`detailed-design-review-v2.md`.
