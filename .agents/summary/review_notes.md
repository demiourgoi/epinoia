# Review Notes

<!-- tags: review, gaps, recommendations -->

## Consistency check

No contradictions were found between `README.md`, `DEVELOPER_GUIDE.md`, the `Makefile`, the skills, the CI workflow, and the tests.

Points verified:

- The two skill trees are described consistently: `skills/` holds distributable artifacts and `.agents/skills/` holds development-only skills.
- `make install` placement matches the discovery rules documented for Zed, opencode, and Mistral Vibe, and matches the assertions in `tests/test-install.sh`.
- The review subject table in `skills/ponytail-review-pdd/SKILL.md` matches the review-file naming implemented by `run-review.sh`.
- The model default is not duplicated: the opencode agent frontmatter is the single source of truth, and `test-run-review.sh` proves the script follows it.
- The `autonomous-pdd` README, `SKILL.md`, script docstrings, and tests agree on the parameter names, exit codes, run-directory layout, verdict grammar, and commit grammar.
- The `autonomous-pdd` key flow reads the same in `SKILL.md`, `README.md`, `references/references.md`, `tests/README.md`, and the script docstrings: a raw key in `~/.mistral_key` (mode 600) that only `launch_container.py` reads, passed to the container as `--env MISTRAL_API_KEY`; `env.txt` survives only as a stale artifact that both scripts delete.
- The generated `config.toml` model aliases match the agent templates' `active_model` values, and the golden-run fixtures pin the generated files.
- The licensing table in this knowledge base matches `THIRD-PARTY-NOTICES.md`, `REUSE.toml`, and the `LICENSE` sidecars.

Minor documentation nuances found:

1. `DEVELOPER_GUIDE.md` says the Vibe agent restricts itself with `enabled_tools`/`disabled_tools`, but `.vibe/agents/ponytail-reviewer.toml` defines only `enabled_tools` plus `[tools.bash]` and `[tools.write_file]` allow/deny lists. The restriction is real; the guide names one mechanism too many.
2. `skills/ponytail-review-pdd/SKILL.md` describes the default model as `mistral/zai-glm-5-3`, while the agent's line is `mistral/zai-glm-5-3#max`. The model matches; the variant is intentionally taken from the same line. The wording could mention the variant.
3. The `autonomous-pdd` design document's pre-implementation sections describe bash scripts and per-agent tool blocks; its "Post-approval corrections" section and the shipped artifacts supersede them. Readers should treat the corrections section and the code as authoritative.

## Completeness check

Areas with limited coverage:

- **Vibe configuration is untested outside autonomous-pdd.** `tests/test-install.sh` asserts that `.vibe/config.toml` and the Vibe reviewer agent are copied, but no test validates the reviewer TOML, its model alias, context limits, or tool permissions. `vibe config schema` is the available schema check but is not wired into the suite. The autonomous-pdd golden-run fixtures do cover its generated config and agent files.
- **No schema validation for opencode config.** Permission entries are exercised indirectly by the live e2e permissions test, but `opencode.json` itself is not validated offline.
- **Upstream drift is unchecked.** `skills/pdd`, `skills/codebase-summary`, and `.agents/skills/agent-sop-author` are modified derivatives of `strands-agents/agent-sop`; nothing compares them with a newer upstream. The same applies to the verbatim ponytail skill.
- **Full reviews are deliberately not automated.** The hermetic suite covers orchestration with a stubbed `opencode`; the live suite only proves the agent runs and permissions hold. No automated test judges review quality.
- **The autonomous-pdd image build is not in CI.** CI runs `make test`, which is hermetic and does not build the image; the image build and the live Manager session are covered only by the opt-in e2e suite.
- **The autonomous-pdd live fixture does not exercise dependency installs.** The e2e fixture is a standard-library Python project, so it never runs `npm`, `cargo`, `gradle`, or `sdk`. The launcher runs the session as the host uid/gid while the image's `HOME=/home/agent` is owned by the baked `agent` user, and `.cargo`/`.gradle` are mounted read-only (`.m2` is read-write). A repository with dependencies may therefore hit a writable-home or read-only-cache failure that the green e2e run does not reveal.
- **The autonomous-pdd judgment fallback is live-only.** Its deterministic grammar is covered hermetically; the Manager's prompt-level fallback behavior is exercised only by the live e2e run.
- **The `reviewer-basic` model preset is rejected by its provider.** `skills/autonomous-pdd/harness/vibe/config.toml.tpl` pairs the basic reviewer with `mistral-large-4-0` at `thinking = "max"`, and a live run answered a spawn of that agent with HTTP 400, `reasoning_effort max is not supported for this model, supported values: high, low, medium`. The same model at `thinking = "high"` (the Architect) works. No hermetic test can catch a provider-side rejection, so the first real run with the basic reviewer is the first time it is exercised; lowering that preset to `high` is the likely fix. The `reviewer-advanced` preset (`zai-glm-5-3`) is unaffected.
- **DEBUG logs may capture request details.** The Vibe log is written to `{checkout_root}.run/vibe/logs/`, inside the mounted subtree, while the key lives in `~/.mistral_key` and in the launcher's and container's environments; whether request headers with the API key reach the log was not audited, so the key file is not provably the only on-disk copy during a run.
- **No shell linting.** The `ponytail-review-pdd` scripts are tested behaviorally but not checked with `shellcheck` or `shfmt`; the autonomous-pdd scripts are covered by ruff and mypy.
- **macOS portability is untested.** `test-run-review.sh` uses GNU `sed -i`; the UUID fallback and relative-path fallback are exercised only on Linux. The autonomous-pdd scripts are Python and should be portable, but Docker/SELinux behavior is Linux-tested only.
- **Test fixtures accumulate.** Suites intentionally leave their workspaces under `.local/` for inspection; repeated runs grow that directory until it is cleaned.
- **`validate-skill.py` has no test of its own.** It is used manually and runs an external `uvx` validator that needs network access or a warm cache.

## Recommendations

1. Add a small Vibe reviewer config test (for example, `vibe config schema` plus assertions on the `reviewer` alias and `active_model`) if Vibe is part of the supported developer workflow.
2. Add `shellcheck` to the test workflow for the remaining Bash scripts; they rely on subtle `set -euo pipefail` behavior and quoting.
3. Record upstream commit hashes next to derived skills (in the `LICENSE` sidecars or `THIRD-PARTY-NOTICES.md`) to make drift checks possible.
4. If macOS support is expected, replace `sed -i` with a portable helper and run the suite there.
5. Keep `AGENTS.md` and this knowledge base in sync after changes to skill layout, install placement, review file naming, the model default, or the autonomous-pdd run contract.
6. Document the Vibe review path in the same level of detail as the opencode path, or explicitly mark it as a manual alternative (it is currently tested only by installation).
7. Consider a CI job that builds the autonomous-pdd image without running a model session, to catch Dockerfile and template regressions on every change.

## Refresh log

- This knowledge base was first generated before the `aletheia/` subproject existed; it was later extended with aletheia coverage.
- The current refresh adds the `autonomous-pdd` skill (host scripts, Docker image, Vibe agent topology, run directory, verdict and commit grammars, hermetic and live tests), the `mistral-vibe-cli` skill, the Python quality gates, and the GitHub Actions workflow. It also corrects the earlier claim that the skills trees contain no Python and that the repository has no CI configuration.
- A later refresh documented the instance-respawn mechanism (respawn limits, fresh-instance handover, `## Respawn log`) in `architecture.md`, `data_models.md`, and `index.md`, which previously covered it only in `workflows.md`, `components.md`, and `interfaces.md`.
- A later amendment clarified that the `Respawn limits` line rendered into every agent file is lifecycle context, not enforcement: only the Manager spawns and retires subagents. The design records this as Appendix E.
- A full regeneration with the `codebase-summary` skill is still worthwhile after large structural changes, but the current files were checked against the code and tests.
- The current refresh follows the removal of the `env.txt` key file: the `autonomous-pdd` key now comes from `~/.mistral_key` and travels by name, so the run-directory, launcher, environment-variable, and test-coverage statements in `architecture.md`, `components.md`, `data_models.md`, `dependencies.md`, `interfaces.md`, `workflows.md`, and `AGENTS.md` were re-checked against the scripts.

## Note on generated content

This knowledge base was generated from the code and documentation at the time of the run. It intentionally avoids volatile metrics (line counts, file sizes, test counts). Update the affected files when those structural facts change.
