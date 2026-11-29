## Review round 3 (ponytail format)

**What this design does:** Unchanged in substance — `skills/autonomous-pdd` as a supervised host SOP plus an unattended Vibe Manager container running Architect/Reviewer/Coder through bounded review loops. This revision only closes the round-2 findings; I found no new gaps and no regressions.

### Must fix

None.

### Should fix

None.

### Nice to have

1. **One stale hint in the error table** (`detailed-design.md` line 583)
   - **What this is:** The row for an existing dirty `{checkout_root}` still says "(same-parameter rerun = resume…)".
   - **Problem:** The revised resume contract (R3 step 1 hint at line 109, R8, line 593) says resume re-runs **only `launch-container.sh`** — a same-parameter rerun of step 1 on a dirty checkout is exactly the exit-2 case. The parenthetical contradicts the corrected hint next to it.
   - **Fix:** Align the row with R3: "dirty with `{checkout_root}.run/` present → interrupted run, resume via the launcher only; otherwise commit or stash first."
   - **If we skip it:** An operator reading only the error table may re-run the full SOP on an interrupted run and misread the exit 2.

**Verdict: Ship.** The design is complete and internally consistent: every rough-idea requirement and all nine clarification answers trace into R1–R9, three review rounds are preserved with their rebuttals and revisions (`-r1`, `-r2`, `-v1`, `-v2`), the trust boundary is sound (host-supervised clone, local-only git, key never inside the container, read-only mounts via `--add-dir`), and the testing strategy covers every fix. The project is ready for the implementation-plan phase.

**Not checked:** Live Vibe behavior of the `--agent` + `--prompt-file` programmatic combination and multi-`--add-dir` composition (now budgeted as E2E smoke checks, but I could not run them here — opencode/docker are unavailable in this environment); an actual image build; the generated `config.toml` against a live `vibe config schema`. As in previous rounds, this review was performed by applying the `ponytail-review` methodology directly, cross-checked against the repo files.
