---
name: lint-markdown
description: Lint a Markdown file for Mermaid diagram errors and Markdown style problems by running mermaid-lint and markdownlint-cli2 through npx. Use after editing or generating a Markdown file, especially one that embeds ```mermaid diagrams, to catch unparseable diagrams, legacy Mermaid syntax, and Markdown formatting issues before presenting the result.
license: MIT
compatibility: Requires npx (shipped with Node.js) on PATH; the linters download on first run, which needs network access.
metadata:
  author: demiourgoi
  version: "1.0.0"
  tags: "markdown, lint, mermaid, diagrams, quality, verification"
---

# Lint Markdown

## Overview

This skill checks a single Markdown file for the two failure modes that
generated documentation tends to have: a Mermaid block that does not parse (a
misspelled diagram type, an invalid arrow, an `%%{init}%%` directive) and
Markdown style defects (heading structure, list indentation, code-fence
issues, line length). It runs two linters through `npx -y`, one
after the other, and reports their findings verbatim:

1. `npx -y @mermaid-lint/cli mermaid-lint <markdown_path>` checks every
   fenced Mermaid block. It errors on a block that does not parse, and its
   warnings flag legacy or non-portable syntax such as `graph` instead of
   `flowchart`.
2. `npx -y markdownlint-cli2 <markdown_path>` checks the document itself, using
   the lint configuration it finds in the project: none is imposed from here.

`scripts/lint_markdown.py` runs both linters in that order, checks for `npx`,
and reduces their exit statuses to a single result. Agents that write Markdown
MUST run it after every write, so a broken diagram never reaches the user or a
review.

## Parameters

- **markdown_path** (required): path to the single Markdown file to lint, for
  example `.agents/summary/architecture.md` or
  `.agents/planning/2026-01-30-auth/design/detailed-design.md`. It must be an
  existing file; a directory is rejected.

**Constraints for parameter acquisition:**
- If all required parameters are already provided, You MUST proceed to the Steps
- If any required parameters are missing, You MUST ask for them before proceeding
- When asking for parameters, You MUST request all parameters in a single prompt
- When asking for parameters, You MUST use the exact parameter names as defined
- You MUST accept exactly one file per run, because findings are reported per
  file and a multi-file run would mix them
- If you hold a list of files, You MUST run the Steps once per file instead of
  joining the paths into one argument

## Steps

### 1. Verify that npx is available

Check that `npx` resolves on PATH. Both linters run through `npx -y`, which
downloads the packages on first use.

**Constraints:**
- You MUST verify that `npx` exists before attempting to lint, because the
  failure mode without it is a confusing `command not found` instead of an
  actionable message
- If `npx` is missing, You MUST report a failure and ask the user to install
  Node.js, which ships `npx`, and to make sure it is on PATH
- If `npx` is missing, You MUST report the failure instead of attempting the
  lint commands, because an unchecked file must not look lint-clean
- `scripts/lint_markdown.py` performs this check itself and exits 2 with the
  install instruction, so running the script satisfies this step

### 2. Run both linters

Run the checker with the path to the file.

```bash
python3 {skill_dir}/scripts/lint_markdown.py <markdown_path>
```

**Constraints:**
- You MUST run `scripts/lint_markdown.py <markdown_path>` as the single
  linting command, because it runs both linters behind the documented
  commands:
  - `npx -y @mermaid-lint/cli mermaid-lint <markdown_path>`
  - `npx -y markdownlint-cli2 <markdown_path>`
- You MUST run the path bare instead of wrapping it in quotes, because a
  shell that inspects the command line can reject quoted paths as
  unresolvable
- You MUST run the command from the target project's root, because
  `markdownlint-cli2` discovers the project's configuration (for example
  `.markdownlint-cli2.jsonc`) by walking up from the linted file, and a run
  from elsewhere loses the project's rules
- You MUST NOT add lint configuration of your own, because the project's
  configuration is authoritative and an agent-local override hides real
  findings
- On exit status 1, You MUST assume the file has findings; on exit status 2,
  You MUST treat the run as failed to complete and report why

### 3. Read the findings and fix the file

The report lists findings as `path:line:column: severity: message`. Fix the
file at the failing line and re-run the checker until it passes.

**Constraints:**
- You MUST fix every parse error in a Mermaid block before doing anything
  else, because an unparseable block breaks the whole document for its reader
- You MUST address warnings, such as `graph` instead of `flowchart`, because
  they are portability and rendering risks; if a warning must stay, You MUST
  say why in the report
- You MUST re-run the checker after the fix, because a fix can introduce a new
  finding
- You MUST report the final state in one or two lines: the file, and either
  that both linters pass or the findings that remain and why
- You MUST NOT regenerate the whole document to silence a finding, because a
  targeted edit keeps unrelated content, manual sections included, intact

## Examples

### Example 1: A design document with a broken diagram

**Input:**
- markdown_path: `.agents/planning/2026-01-30-auth/design/detailed-design.md`

**Command:**

```bash
python3 {skill_dir}/scripts/lint_markdown.py .agents/planning/2026-01-30-auth/design/detailed-design.md
```

**Expected Output:**

```
mermaid-lint: linting /repo/.agents/planning/2026-01-30-auth/design/detailed-design.md
checked 3 diagrams in 1 file — 1 failure, 1 warning
.../detailed-design.md:42:1: warning: prefer-flowchart: use `flowchart` instead of `graph` ...
.../detailed-design.md:57:4: parse error: expected `&`, `:`, `|`, `v`, `default`, or 8 more, found an arrow
markdownlint-cli2: linting /repo/.agents/planning/2026-01-30-auth/design/detailed-design.md
Summary: 0 issues in 0 files
lint-markdown: FAILED, fix the findings above
```

**Expected Behavior:** the agent fixes the arrow expression on line 57,
replaces `graph TD` with `flowchart TD`, re-runs the checker, and reports
that both linters pass.

### Example 2: npx is not installed

**Command:** `python3 {skill_dir}/scripts/lint_markdown.py notes.md`

**Expected Output (exit status 2):**

```
error: npx is required but was not found on PATH. Install Node.js (which ships npx) and make sure it is on PATH, then re-run this command.
```

**Expected Behavior:** the agent reports the failure and asks the user to
install Node.js; it does not claim the file was linted.

## Troubleshooting

### The first run is slow or fails with a network error

`npx -y` downloads `@mermaid-lint/cli` and `markdownlint-cli2` into the npm
cache the first time. A cold cache needs network access and a few seconds.
A failed download makes the script exit 2 with `did not complete`; report it
as a tooling failure, not as a finding in the file.

### mermaid-lint reports `unknown diagram type`

The first line inside the fence is not a diagram keyword. Common causes are a
`%%{init}%%` directive placed on the first line (`mermaid-lint` treats it as
the diagram type), a misspelled keyword such as `grahp`, or prose that
slipped into the block. Move the directive below the keyword line or remove
it, because the host renderer supplies the theme.

### markdownlint-cli2 reports nothing for a file that has problems

Check the file extension (`.md` is linted; other extensions are skipped) and
confirm the command runs from the project root, so the project configuration
is discovered. A project configuration can also disable rules; that is by
design and not something to override.

### Findings you disagree with

Some findings are intentional, such as a long line holding a Mermaid node
label. If a finding must stay, keep it and say why in the report; do not
disable rules for the file, because a disabled rule hides future regressions.
