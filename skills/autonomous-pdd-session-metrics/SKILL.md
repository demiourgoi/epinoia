---
name: autonomous-pdd-session-metrics
description: Summarise a running or finished autonomous-pdd session from its Docker container log into a markdown report with phase timeline, subagent time allocation, and Mermaid diagrams showing progress. Use for a PDD status check, a performance analysis, or to see which implementation step a session has reached.
license: MIT
metadata:
  version: "1.0.0"
  tags: "pdd, autonomous-pdd, docker, performance, status, metrics, mermaid"
---

# Autonomous PDD Session Metrics

## Overview

This skill turns the output of an `autonomous-pdd` session's Docker container
into a one-page markdown report: how long the session has run, which phase and
implementation step it has reached, how the wall-clock time divides between
the Manager and each subagent, and four Mermaid diagrams (Gantt timeline,
subagent bar chart, time pie chart, and a PDD flow with the current step
highlighted).

The **only** input is the container's log stream (`docker logs`). The report is
therefore harness neutral — it works for a Vibe run and for an opencode run —
because it reads what the Manager prints, not the harness's on-disk session
state. The price of that neutrality is stated in the report itself: token
usage and context size live only in the harness's session files, so those
sections are omitted rather than guessed.

Use it as a **status check** while a session runs, or as a **performance
analysis** after it ends. Re-running the skill overwrites the report with a
fresh snapshot; to keep an older snapshot, copy the file away first.

## Parameters

- **session_name** (required): the PDD session name, which is also the
  `project_git_branch` the session was launched with, for example
  `autonomous-pdd-opencode-support`. It determines both the Docker container
  name and the two host directories (see Step 1).
- **checkout_root** (optional): the session's checkout directory. When absent,
  the skill derives it with the same rule `create_project.py` uses:
  `{repo_parent}/{repo_name}-checkouts/{session_name}`.
- **project_git_repo** (optional): the source repository, used only to derive
  `checkout_root` when it is not given. When absent, the current git root is
  used.
- **container** (optional): an explicit container name, when it differs from
  the derived name (for example a manually renamed container).
- **print_git_hint** (optional, default: "off"): whether to print the
  `git add`/`git commit` commands for the report after writing it.

**Constraints for parameter acquisition:**
- If all required parameters are already provided, You MUST proceed to the Steps
- If any required parameters are missing, You MUST ask for them before proceeding
- When asking for parameters, You MUST request all parameters in a single prompt
- When asking for parameters, You MUST use the exact parameter names as defined
- You MUST NOT ask for `checkout_root` or `project_git_repo` when the default layout applies, because the script derives it and fails loudly if it is wrong

## Steps

### 1. Confirm the session name and derived locations

The session name determines three things; confirm them before running.

| Derived value | Rule |
|---|---|
| Container | `docker ps -a` name equal to `session_name`, else `session_name-{N}` (the launcher suffixes a duplicate name) |
| Checkout | `{repo_parent}/{repo_name}-checkouts/{session_name}` unless `checkout_root` is given |
| PDD project | `{checkout_root}/.agents/planning/{session_name}/` |
| Report | `{PDD project}/pdd-session-metrics.md` |

**Constraints:**
- You MUST pass the session name exactly as it appears in the run's branch
  name, because it is the branch, the project directory, and the container
  stem at once
- You MUST NOT guess a container name, because the script lists the live containers and matches the stem, so a stale session with no container fails instead of reporting a different run's log
- If the user gives a container name that is not derived from the session,
  You MUST pass it as `container`

### 2. Generate the report

Run the script; it captures the container log into a private temporary
directory, parses it, and writes the report.

```bash
python3 scripts/session_metrics.py report --session-name <session_name> [--checkout-root DIR] [--project-git-repo DIR] [--container NAME] [--print-git-hint]
```

**Constraints:**
- You MUST run `scripts/session_metrics.py`, not re-implement its parsing in
  the conversation, because the script is the reviewed source of truth
- You MUST NOT write anything into the checkout or the run directory besides the report itself, because the checkout is live-mounted into the container and the Manager is still committing there
- You MUST NOT pass `--print-git-hint` unless the user asked for the commit commands, because the hint is guidance for a human, not something to act on unprompted
- A non-zero exit means no report was written; You MUST report the exact
  stderr message to the user instead of working around it

### 3. Present the result

**Constraints:**
- You MUST tell the user the report path and the snapshot instant (the
  report's `## Snapshot` section) so a later reader can tell which moment it
  describes
- You MUST mention the current implementation step when the session is
  mid-run
- You SHOULD summarise the headline numbers (span, wait share, current step)
  in one or two sentences
- You SHOULD NOT paste the whole report into the conversation unless the user asks for it, because it is written to disk for them to read
- If the report notes unparseable lines, You MUST mention it and explain that
  it is expected while the session is still writing

### 4. Offer the commit commands

**Constraints:**
- You MUST print the `git add -f` and `git commit` commands when the user asks
  how to commit the report, because PDD artifacts are always committed with
  `git add -f` (the project directory may be gitignored)
- You MUST NOT run those commands, because committing belongs to the user,
  and the Manager owns the session's own history
- You SHOULD recommend a message that names the session and the snapshot, for
  example `PDD session metrics for <session> (snapshot <ISO8601>)`

## Examples

### Example 1: Status check of a running session

**Input:**
- session_name: "autonomous-pdd-opencode-support"

**Expected Behavior:**
The script resolves the container, captures its log, and writes
`.agents/planning/autonomous-pdd-opencode-support/pdd-session-metrics.md` in
the default checkout. The report says, for example, "Current step: 9" and
"the Manager spends 94.9% waiting for subagents". The flowchart highlights
step 9.

### Example 2: Report after the session finished

**Input:**
- session_name: "autonomous-pdd-opencode-support"
- print_git_hint: "on"

**Expected Behavior:**
The report's Snapshot section records the container as `exited` and the final
span; the script prints the `git add -f` / `git commit` commands and does not
run them.

### Example 3: Non-default checkout

**Input:**
- session_name: "my-feature"
- checkout_root: "/srv/work/my-feature"

**Expected Behavior:**
The script writes the report to
`/srv/work/my-feature/.agents/planning/my-feature/pdd-session-metrics.md` and
does not try to derive a checkout path.

## Troubleshooting

### "no Docker container matches session"

The container is gone: the run either never started or was removed with
`docker rm`. Start it with `launch_container.py`, or pass `--container` if it
was renamed. The skill will not fall back to a stale run directory, because
that would report a different session's log.

### "PDD project directory not found"

The derived checkout is wrong. Pass `--checkout-root` with the session's real
checkout, or `--project-git-repo` when the repository is not the current
working directory. The expected path is in the error message.

### The report is smaller than an earlier one

That is normal: the report only carries what the container stream carries.
Token usage and context-size sections are deliberately absent for both
harnesses. Compare the `## Snapshot` spans to see whether the session actually
grew.

### "no timestamped events"

`docker logs` returned no timestamped lines. Check that the container ran the
Manager (its stdout starts with `run_manager.py: starting pdd-manager`) and
that `docker logs --timestamps <container>` is not empty.

### Unparseable lines warning

The last line of a live log can be a partial write. The report counts and
declares them and renders everything up to the last complete event; it is
expected while the session runs and does not affect a finished session.

## Design notes

- **Why the container log and not the harness session files?** The stream is
  the one input both harnesses produce identically. Parsing Vibe's `chunks/`
  and `journal/` would make the report Vibe-only and fragile against format
  changes; the cost is the token and context sections, which the report names
  explicitly rather than fabricating.
- **Why a temporary snapshot?** The checkout is live-mounted into the running
  container. Copying the stream into a private temp directory and analysing
  the copy means the skill can never write into the Manager's working tree by
  accident, and a torn write during analysis is impossible.
- **Why the commit grammar?** The Manager's `PDD ...` commits are the only
  phase signal in the stream, and the Manager's own prompt fixes that grammar,
  so it is stable across harnesses.
