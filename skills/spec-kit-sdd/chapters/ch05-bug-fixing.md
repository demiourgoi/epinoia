# Chapter 5: Bug Fixing

## Core Idea
The bundled, opt-in **bug** extension separates repair work into **assess → fix → test**, with each bug living in its own directory under `.specify/bugs/<slug>/` containing one Markdown report per stage. Only the fix stage edits source code, and bug fixing is an independent entry point — you do not need to run the SDD feature workflow first.

## Frameworks Introduced
- **The assess → fix → test triage process**: `/speckit.bug.assess -> /speckit.bug.fix -> /speckit.bug.test`, three agent skills invoked separately in your agent's chat.
  - When to use: when existing behavior is broken and you need an evidence-based diagnosis, a scoped repair, and verification against the original report. Use SDD (Ch 4) for new features and assessment (Ch 6) for evaluating ideas instead.
  - How: install with `specify extension add bug` at the initialized project root; assess the report read-only into `assessment.md`; fix the assessed cause into `fix.md` (the only stage that edits source); test by re-running the reproduction into `test.md` with a `verified`/`partial`/`failed` verdict.
- **Slug-based per-bug workspaces**: the three commands share a single handle — the **slug**, the per-bug directory name under `.specify/bugs/`.
  - When to use: always; supply it as `slug=<name>` on each command so all three stages read and write the same bug directory.
  - How: slugs are normalized to lowercase kebab-case; if omitted, `/speckit.bug.assess` asks for one (or generates a unique one in automated mode); if an assessment already exists for a slug, an interactive run asks before overwriting while an automated run refuses and picks a new unique slug. Why it works: one handle per bug keeps diagnosis, change record, and test evidence traceable together for a reviewer.
- **Extension hooks**: each bug command exposes `before_bug_<command>` and `after_bug_<command>` hooks for other extensions.
  - When to use: when another extension must react around a bug stage.
  - How: pre-hooks run after slug resolution and prerequisites (assessment creates the bug directory first); post-hooks run after the report is written and before completion is reported. Hooks are prompts run in the same session; they reuse the resolved `BUG_SLUG` and `BUG_DIR` (and, for post-hooks, the written report) from the conversation, and no variables are injected. An unintelligible pasted report stops without writing an assessment or running post-hooks — though before-hooks may already have run. With no hooks registered, the workflow proceeds as before.

## Key Concepts
- **Slug**: the per-bug directory name under `.specify/bugs/`, shared by all three commands; normalized to lowercase kebab-case.
- **`assessment.md`**: the read-only diagnosis report — whether the report is a real bug, the suspected code paths, and a proposed remediation; written by `/speckit.bug.assess`, which never modifies source code.
- **`fix.md`**: the change record written by `/speckit.bug.fix`, the only bug command that edits source code; it stays within the files listed in the assessment unless new evidence requires expanding scope.
- **Deviations from Assessment**: the logged section where scope expansions beyond the assessed files must be recorded rather than silently made.
- **`test.md`**: the verification report written by `/speckit.bug.test`, which is read-only with respect to source code.
- **Verdict**: the test outcome — `verified`, `partial`, or `failed`; verdicts are never over-claimed, so an unexercised reproduction downgrades the overall result to `partial`.
- **Agent skills, not terminal commands**: the `/speckit-bug-*` invocations run in your agent's chat; the terminal command `specify extension add bug` only installs the extension.

## Mental Models
- Use the bug process when existing behavior is broken; use the SDD pipeline (Ch 4) when the work is a new feature, and idea assessment (Ch 6) when you are deciding whether a change is worth pursuing.
- Think of the slug as the single handle that ties symptom → diagnosis → change → evidence together in one directory a reviewer can trace.
- Think of the test verdict as evidence grading, not a pass/fail formality: a passing test suite alone is not enough if the original reproduction was never exercised.
- Use `assess` as a read-only filter: do not proceed with an unsupported diagnosis or a report that is not a bug.

## Anti-patterns
- **Proceeding to fix on an unsupported diagnosis**: review the assessment and proposed remediation first; a report that is not a real bug should stop the process.
- **Silently expanding the repair scope**: if new evidence requires work outside the assessed scope, the deviation must be recorded under **Deviations from Assessment**, not absorbed quietly.
- **Editing source code in the test stage**: `/speckit.bug.test` records evidence; it does not edit source code to make a failing test pass.
- **Over-claiming verification**: if the assessment listed a reproduction that was not actually exercised, the result must be downgraded to `partial` rather than reported as `verified`.
- **Treating a green test suite as sufficient**: verification must exercise the original reproduction from the bug report, not just the existing suite.
- **Running the stages as terminal commands**: these are agent skills invoked in the agent's chat; the terminal only installs the extension.

## Code Examples
```bash
specify extension add bug
```
```text
/speckit-bug-assess "Submitting the login form with an empty password crashes the app instead of showing a validation error." slug=login-crash
/speckit-bug-fix slug=login-crash
/speckit-bug-test slug=login-crash
```
- **What it demonstrates**: installation plus the three-stage flow with a shared slug — assess writes `.specify/bugs/login-crash/assessment.md` (no source edits), fix writes `fix.md` (the only source-editing stage), test writes `test.md` with a verdict. The reference page writes the same commands in `/speckit.bug.*` form; Copilot's default skills mode uses `/speckit-bug-*`, Codex and ZCode use `$speckit-bug-*`, and Kimi uses `/skill:speckit-bug-*`.

## Reference Tables

| Command | Purpose | Output |
| --- | --- | --- |
| `/speckit.bug.assess` | Triage a bug report (pasted text such as a stack trace, or a URL such as a GitHub issue) against the codebase; read-only | `.specify/bugs/<slug>/assessment.md` |
| `/speckit.bug.fix` | Apply the assessed remediation and record exactly what changed; the only command that edits source code | `.specify/bugs/<slug>/fix.md` |
| `/speckit.bug.test` | Re-run the reproduction and any added tests; read-only with respect to source code | `.specify/bugs/<slug>/test.md` |

| Verdict | Meaning | What to do |
| --- | --- | --- |
| `verified` | The verification requirements were exercised successfully | Review the patch and evidence before merging |
| `partial` | Some verification could not be completed | Supply the missing environment or reproduction evidence and test again |
| `failed` | Verification found a remaining problem | Revisit the diagnosis or fix using that evidence, then test again |

| Stage | Edits source code? | Writes |
| --- | --- | --- |
| assess | No — read-only | `assessment.md` only |
| fix | Yes — the only editing stage | `fix.md` |
| test | No — read-only | `test.md` only |

## Worked Example
A login crash, from report to verified fix:

1. **Set up**: install Spec Kit, initialize the repository containing the bug (for existing code, follow the existing-project adoption guide), then run `specify extension add bug` at the project root and launch your coding agent in that directory.
2. **Assess**: `/speckit-bug-assess "Submitting the login form with an empty password crashes the app instead of showing a validation error." slug=login-crash`. You can equally paste a stack trace — `/speckit.bug.assess "TypeError: cannot read properties of undefined (reading 'token') at /auth/callback"` — or a URL: `/speckit.bug.assess https://github.com/example/repo/issues/1234 slug=callback-token`. The agent investigates the code and writes `.specify/bugs/login-crash/assessment.md` without changing source code. Review the diagnosis and proposed remediation before asking for a fix.
3. **Fix**: `/speckit-bug-fix slug=login-crash` (same slug). The agent applies the assessed remediation and records the changes in `.specify/bugs/login-crash/fix.md`. If new evidence forces work beyond the assessed files, the agent records it under **Deviations from Assessment** rather than silently expanding the repair.
4. **Test**: `/speckit-bug-test slug=login-crash`. The agent re-runs the reproduction and relevant tests and writes `.specify/bugs/login-crash/test.md`. If the original crash reproduction was never exercised, the verdict is downgraded to `partial` even if the suite is green; supply the missing evidence and test again. A `failed` verdict sends you back to the diagnosis or fix with that new evidence.
5. **Review**: keep `assessment.md`, `fix.md`, and `test.md` together so a reviewer can trace the repair from symptom to evidence before merging.

## Key Takeaways
1. Bug fixing is an independent entry point: no SDD feature workflow is required first, and assessment (Ch 6) is for ideas, not broken behavior.
2. Install the opt-in extension once per project with `specify extension add bug`; the three stages are agent skills, not terminal commands.
3. One slug per bug ties all three reports together under `.specify/bugs/<slug>/`; interactive runs ask before overwriting an existing assessment, automated runs refuse and pick a new slug.
4. Only `fix` edits source code; `assess` and `test` are read-only with respect to source.
5. Scope expansions must be logged as deviations, and verification verdicts are never over-claimed — an unexercised reproduction means `partial`.
6. A passing test suite is not enough on its own: the original reproduction must be exercised.

## Connects To
- **Ch 04**: the core SDD pipeline is the path for new features; bug fixing runs alongside it, not inside it.
- **Ch 06**: idea assessment decides whether a proposed change is worth pursuing — a different question from repairing broken behavior.
- **Ch 07**: the Spec Kit repository's own bug-assess/bug-fix/bug-test GitHub Actions workflows show the same separation of diagnosis, remediation, and verification with human-controlled handoffs — though they do not yet consume this bundled extension.
- **Ch 13**: the bug extension is a bundled, opt-in extension with `before_bug_*`/`after_bug_*` hooks.
- **Ch 17**: the `bugfix` bundle combines this extension with a resumable workflow and a human review gate.
- **Ch 02**: installation and project initialization are prerequisites.

<!-- Sources: guides/bugfix.md; reference/agentic-bugfix.md -->
