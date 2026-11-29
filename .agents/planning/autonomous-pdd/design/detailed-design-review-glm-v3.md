

**What this change does:** The design was revised to attend the two round-2 reviews (GLM and Mistral Large 4), whose findings — the `--output-dir` directory/file mix-up, the API-key file readable inside the container, the `--prompt-file` suggestion, and ML4's mid-phase-crash resume gap — are all applied, plus three operator-added changes: a safety-biased judgment fallback when `verdict.sh` exits 1, resume re-running only SOP steps 3–4, and a note that a slash branch yields a nested `project_dir`.

**Verification:** I traced every round-2 finding into the revised design: the entrypoint now passes `--output-dir /home/agent/.vibe` with `--prompt-file` (both re-verified against the live Vibe CLI docs by the rebuttals, and the export path is an E2E smoke check); the run-dir layout is restructured so only `vibe/` is mounted and `env.txt` is a host-only sibling, with Appendix A, the mount bullets, the script contracts, and the golden-file test all updated consistently; resume is precisely scoped to steps 3–4 so a dirty mid-phase-crash checkout cannot block it, with the step-1 hint distinguishing an interrupted run from parameter drift. The new judgment fallback is stated consistently in all four places it appears (loop semantics, verdict grammar, error-handling table, testing strategy), is biased to not-ship on ambiguity, and its recorded-in-`summary.md` requirement makes it auditable. The reviewed design is correctly preserved as `detailed-design-r2.md`.

Looks good. **Verdict: Ship.**

I checked: the round-2 rebuttals against the actual diff, the new run-directory layout and entrypoint flags against the Vibe CLI documentation and the repo's own `--add-dir` precedent in `.vibe/agents/ponytail-reviewer.toml`, and the internal consistency of the judgment fallback and resume contract across every section that mentions them.

**Not checked:** Live execution of the Manager session (the remaining `--add-dir`/programmatic-mode composition question) — already covered as an explicit E2E smoke check in the testing strategy.

The design phase is done: two review rounds, both fully attended, zero open findings. Per the project's own workflow, the next step is the implementation plan.
