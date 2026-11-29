# Rebuttal — detailed-design review v2 (GLM)

Finding-by-finding response to `detailed-design-review-glm-v2.md`. The
round-2-reviewed design is preserved unchanged as
`design/detailed-design-r2.md`; the fixes land in the revised
`detailed-design.md`.

1. **`--output-dir` is given a file path, but it takes a directory** —
   Accepted; re-verified against the live CLI docs. The entrypoint now
   passes `--output-dir /home/agent/.vibe`, so `export.json` lands at
   `/home/agent/.vibe/export.json` (host side:
   `{run_dir}/vibe/export.json`). The E2E suite smoke-checks the export
   path.
2. **The API-key file is readable (and copyable) by every agent** —
   Accepted, including the copy-channel analysis. The run-directory
   layout changed (R6): only its `vibe/` subdirectory is mounted at
   `/home/agent/.vibe`; `env.txt` (mode 600) is an unmounted, host-only
   sibling — Docker reads the env file on the host at container start, so
   the key never exists inside the container. Appendix A's rationale row,
   the mount bullet, and the golden-file test were updated; the test
   asserts the layout, so a regression that remounts the key file fails
   loudly.
3. **Use `--prompt-file` instead of `--prompt "$(cat …)"`** — Accepted;
   verified against the live CLI docs ("read the prompt from a file with
   `--prompt-file PATH`"). The entrypoint uses it, which also removes
   the quoting fragility and the kernel argument-limit risk for the long
   generated prompt.

**Also applied in this revision** (from the parallel ML4 round and from
the operator, not from this review):

- Resume re-runs **only SOP steps 3–4** (`launch-container.sh`), so a
  mid-phase crash (dirty checkout) does not block it; the Manager
  commits the interrupted work as it resumes, and the step-1 hint
  distinguishes an interrupted run from parameter drift (ML4 round 2,
  finding 2).
- A note in R3 step 2 that a slash branch yields a nested `project_dir`
  (ML4 round 2, finding 4).
- **`verdict.sh` judgment fallback (operator decision)**: on exit 1 (no
  parseable signal), the Manager reads the review and decides approval
  itself against the same grammar, **biased to safety** — only an
  unambiguous approval counts as ship; must-fix findings or genuine
  ambiguity count as a fix; the call and its basis are recorded in
  `summary.md`. This replaces the old "retry once" rule and removes the
  one remaining hard stall in the flow.
- Your "Not checked" item on `--add-dir` composition is now an explicit
  E2E smoke check, together with `--prompt-file` and the export path.

This round's verdict was "fix 1 and 2 first, then ship"; both are applied
(the first verified against the live docs, the second closed at the
mount level), so the design is ready for the implementation-plan phase.
