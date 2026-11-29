## Review round 2 (ponytail format)

**What this design does:** It still specifies `skills/autonomous-pdd` exactly as before — supervised host SOP (clone, scaffold, launch) plus an unattended Vibe Manager container orchestrating Architect/Reviewer/Coder through bounded review loops. Round 1's gaps are closed; two edge cases remain, neither blocking.

### Must fix

None.

### Should fix

1. **`--output-dir` is passed a file path, but Vibe expects a directory** (`detailed-design.md` R5 "Entrypoint", `run-manager.sh` contract)
   - **What this is:** The entrypoint runs `vibe ... --output-dir /home/agent/.vibe/export.json`.
   - **Problem:** Per the research (`research/vibe-cli.md`), `--output-dir DIR` *writes* `export.json` inside the given directory. A path ending in `.json` either fails or makes Vibe create a directory named `export.json`. Concrete case: first run with `--output-dir` errors or produces `export.json/export.json`.
   - **Fix:** Use a directory: `--output-dir /home/agent/.vibe/export`.
   - **If we skip it:** Post-mortem export (token usage, stop reason, subagent statuses) is missing or misplaced on every run.

2. **The resume contract breaks after a mid-phase crash** (R8 "Resume" + Error Handling + R3 step 1 "Existing `{checkout_root}`")
   - **What this is:** Resume is defined as "re-run `launch-container.sh` with the same parameters"; R3 step 1 requires an existing checkout to be clean, else exit 2.
   - **Problem:** The Manager commits only at phase/round/step boundaries. If the session dies mid-round (exactly the exit 2/3 case the error table anticipates), the checkout has uncommitted files and a full SOP rerun stops at exit 2 instead of resuming. Concrete case: API failure while the Coder is mid-step → operator cannot resume without hand-committing first.
   - **Fix:** Define the resume path precisely: resume re-runs only steps 3–4 (`launch-container.sh`), not step 1; or `create-project.sh` accepts a dirty tree when `{checkout_root}.run/` exists and the branch matches, with the Manager committing pending work first.
   - **If we skip it:** The promised manual resume works only for crashes between phases; mid-phase crashes need manual git surgery.

### Nice to have

3. **The design still names `{project_dir}` files in its layout listings** (R9 bullet and the Data Models tree name `rough-idea.md`, `idea-honing.md`, `research/*.md`), while the base PDD skill forbids referencing local project files in a standalone design, and the rebuttal claims those references were dropped. The names appear only as directory-layout descriptions, which arguably must name them — but either relax the rebuttal claim or describe the layout generically.
4. **`{project_git_branch}` with a slash yields a nested `project_dir`** (`.agents/planning/feature/login`) — harmless, but worth one line in R3 step 2 so nobody is surprised.

**Verdict: Ship.** Round 1's must-fix items are verifiably fixed; fold should-fix 1 and 2 into the implementation plan.

**Not checked:** Whether `vibe --agent <name> --prompt ...` combines in programmatic mode (the research documents the two flags separately); the live `vibe config schema` for the generated `config.toml`; an actual image build. opencode is still unavailable in this environment, so this round was again performed by applying the `ponytail-review` methodology directly, cross-checked against the repo.
