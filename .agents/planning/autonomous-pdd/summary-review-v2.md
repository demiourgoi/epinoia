# Final review — round 2 (ponytail format)

**What this change does:** This round answers the round-1 rebuttal and covers the work that landed with it. All four round-1 findings were applied: the design gained a "Post-approval corrections" section that states the real API-key boundary, the effective global tool policy, and the Python script rename; the summary gained three deviation bullets (commit grammar, on-`main` flow, review-file naming), a corrected overview, and reworded next steps. Alongside the rebuttal, a performance analysis of the live E2E session (`performance_analysis.md`) landed and drove two shipped changes: `log_level = "DEBUG"` in the generated Vibe config, and a shell-expansion prohibition in the Manager templates (plan, "Post-implementation correction"), with golden files and hermetic assertions updated to 646 checks.

## Round 1 confirmation, finding by finding

1. **Design's false API-key boundary** — Fixed. The "Post-approval corrections" section is accurate (the key is never a *file* in the container, but is a process env var, visible in `docker inspect .Config.Env`, readable from `/proc/self/environ`), declares itself authoritative over the stale R5/Appendix A passages, and points to the README and the plan's Step 6 notes. The reviewed text below it is preserved per the option-(b) rule, so the false passages remain but no longer stand alone.
2. **Design's unenforceable permission model** — Fixed, in the same note: the global `[tools.*]` block is the effective policy, per-agent restrictions are instructions on Vibe 3.1.5, with pointers to the README "Agents" section and the plan's Step 8 notes. The summary's overview paragraph was also corrected to match — a change beyond what the finding asked for, and the right call.
3. **Summary's missing deviation records** — Fixed. All three bullets are present and accurate (I re-checked them against the git history from round 1), "Next steps" now says the work is already on `origin/main`, and the Status paragraph records the completed review round.
4. **`verdict.sh` in the overview** — Fixed (`verdict.py`).

The rebuttal also records two extra corrections I verified: the design note covers the `.sh`-name history (closing the same stale-name class for design-only readers), and the overview's permission sentence now matches the deviations section. The new `summary-review-v1-rebuttal.md` and `performance_analysis.md` are covered by the existing `.agents/planning/autonomous-pdd/**` REUSE annotation.

The new performance analysis itself is sound: it answers its question with evidence (subagent spans match the `self.wait` gaps within 5.6 s; the advanced reviewer's `thinking = "max"` generations dominate), quantifies secondary costs (Manager overhead ~24%, five 503 retries, four denied turns), and registers itself in the summary and the plan.

## Should fix

1. **`log_level = "DEBUG"` is a new config key that no live session has run with** (`skills/autonomous-pdd/harness/vibe/config.toml.tpl`, plan "Post-implementation correction", `performance_analysis.md` "Logging change")
   - **What this is:** The generated `config.toml` now sets `log_level = "DEBUG"`, added after the passing live E2E run while analyzing it.
   - **Problem:** The hermetic suite pins only the golden *text*; nothing has validated that the pinned Vibe 3.1.5 accepts the key. If the schema rejects it (or spells it differently), every run dies at session start, unattended. This is exactly the class of live-only caveat the design's testing strategy assigns to the E2E suite — and the change postdates the last passing run. The rebuttal itself states the live E2E was not re-executed.
   - **Fix:** One command against the pinned CLI — `vibe config schema` (the repo's documented check) — confirming `log_level` and its `DEBUG` value; or a re-run of the e2e smoke suite with the new config. Record the result in the plan's correction section.
   - **If we skip it:** The first real user run after release may fail at launch, and only that run reveals it.

2. **The shell-expansion prohibition covers only the Manager; every other agent can hit the same headless denial** (`skills/autonomous-pdd/harness/vibe/agents/pdd-architect.toml.tpl`, `pdd-coder.toml.tpl`, `pdd-reviewer.toml.tpl` — "Shell Rules" sections)
   - **What this is:** The live run showed that Vibe asks for approval when a bash command contains a shell variable expansion (`$?`, `$VAR`, `$(...)`), because it cannot determine which files the command reads; headless mode denies the whole command. The fix forbids expansions — but only in `pdd-manager.toml.tpl` and the manager prompt.
   - **Problem:** The denial is a property of the bash tool, not of the Manager. The Coder runs test commands and is the agent most likely to append `echo "exit=$?"` or use `$(...)`; its shell rules (verified) carry no such bullet, and neither do the Architect's or the Reviewer's. A denied Coder call costs a wasted turn and risks the agent misreading the denial as a test failure.
   - **Fix:** Copy the one bullet into the other three agent templates' Shell Rules and regenerate the golden files (the suite's SOP-structure and golden checks will cover them).
   - **If we skip it:** The same one-turn friction the correction just fixed for the Manager keeps firing for the agents that run the most shell commands.

## Nice to have

3. **The Manager's outside-workdir reads are known friction worth one prompt line** (`performance_analysis.md` "Wasted turns on denied tool calls"; `harness/vibe/manager-prompt.md.tpl`)
   - **What this is:** The live run paid two denials for the Manager inspecting its own runtime config: `ls -R /home/agent/.vibe/agents` and `read_file /home/agent/.vibe`.
   - **Problem:** The config is generated per run; the Manager gains nothing from reading it, and each attempt costs a turn (~3.4 s) plus a recovery turn.
   - **Fix:** One bullet in the manager prompt's Shell rules: the Vibe home is runtime configuration, never project state — do not read or list it.
   - **If we skip it:** A few seconds and two log denials per run; cosmetic.

---

**Verdict: fix 1 and 2 first.** Everything from round 1 is verifiably fixed with no regressions, and the record is now internally consistent (design corrections note, summary deviations, plan correction section, and the shipped README agree with each other and with the artifacts I checked). Findings 1 and 2 are small and both sit in the shipped templates — worth closing before the `## PR summary` is appended; finding 3 can wait.

**Not checked:** The hermetic suites, `uvx reuse lint`, and the live E2E run were not re-executed in this review session; their status is taken from the rebuttal, the plan, and the performance analysis, which agree with each other and with the artifacts I read (golden files, test assertions, REUSE glob). Whether DEBUG-level logs ever capture request headers with the API key was not audited; the log stays in the host-only run directory, the same trust domain as `env.txt`.
