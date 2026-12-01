# Data Models

<!-- tags: data-models, schemas, file-formats -->

Epinoia has no application data store. Its "data models" are the file formats that agents and scripts exchange: skill frontmatter, agent configuration, PDD artifacts, review outputs, run configuration, and compliance metadata.

## Skill definition (`SKILL.md`)

| Field | Required | Constraints |
| --- | --- | --- |
| `name` | Yes | Kebab-case; matches the directory name; at most 64 characters |
| `description` | Yes | At most 1024 characters; states what the skill does and when to use it |
| `license` | No | SPDX identifier or reference to a bundled license file |
| `compatibility` | No | Environment requirements, at most 500 characters |
| `metadata` | No | String map (for example `version`, `tags`) |
| `allowed-tools` | No | Space-separated pre-approved tools (experimental) |

Required body structure: title, `## Overview`, `## Parameters` (with "Constraints for parameter acquisition"), `## Steps` with numbered `### N.` sections and `**Constraints:**` blocks, and recommended `## Examples` and `## Troubleshooting`. RFC 2119 keywords (`MUST`, `SHOULD`, `MAY`) express requirement strength.

## PDD project

```mermaid
erDiagram
    PROJECT ||--|| ROUGH_IDEA : has
    PROJECT ||--|| IDEA_HONING : has
    PROJECT ||--o{ RESEARCH_NOTE : has
    PROJECT ||--|| DESIGN : has
    PROJECT ||--|| PLAN : has
    PROJECT ||--|| SUMMARY : has
    PLAN ||--o{ STEP : contains
    DESIGN ||--o{ REVIEW : receives
    STEP ||--o{ REVIEW : receives
    PROJECT ||--o{ SUMMARY_REVIEW : receives

    ROUGH_IDEA {
        string path "rough-idea.md"
    }
    IDEA_HONING {
        string path "idea-honing.md"
        string questions "Q/A sections"
    }
    RESEARCH_NOTE {
        string path "research/*.md"
    }
    DESIGN {
        string path "design/detailed-design.md"
        string sections "Overview ... Appendices"
    }
    PLAN {
        string path "implementation/plan.md"
        string checklist
        string working_agreements
    }
    STEP {
        int number "Step N:"
        string objective
        string guidance
        string tests
        string demo
    }
    SUMMARY {
        string path "summary.md"
    }
    REVIEW {
        string path "*-review-revJ.md"
        int revision
    }
    SUMMARY_REVIEW {
        string path "summary-review-revJ.md"
    }
```

The `autonomous-pdd` scaffold creates the same layout under `{checkout_root}/.agents/planning/{branch}/`, with `summary.md` starting with a `## Project parameters` section that records every SOP parameter. The Architect records the codebase-summary paths in a `## Codebase summaries` section. The Manager appends phase records, a `## Respawn log` section (one `- {agent_config} instance {ordinal} retired after {rounds} round(s)` line per retired subagent instance, written below `## Project parameters`), and, at the end, a `## PR summary` section.

## Review artifacts

| Artifact | Path | Producer |
| --- | --- | --- |
| Review report | `design/detailed-design-review-rev{J}.md` | Reviewer agent |
| Review report | `implementation/step-{I}-review-rev{J}.md` | Reviewer agent |
| Review report | `summary-review-rev{J}.md` | Reviewer agent |
| Transcript | Same base as the review, `.log` extension | `run-review.sh` (opencode stdout/stderr) |
| Diff | `{project_dir}/changes-{UUID}.diff` | `compute-diff.sh` |
| Vibe report | `.review.md` in the working directory root | Vibe reviewer agent |

`{J}` is the smallest positive integer for which the review file does not exist. Re-running after fixes therefore produces `rev2`, `rev3`, and so on without overwriting earlier reports.

The autonomous-pdd reviewers use a different, round-based naming convention: `design/detailed-design-review-v{n}.md`, `implementation/step-{m}-review-v{n}.md`, and `summary-review-v{n}.md`, with matching `-rebuttal.md` files written by the Architect or Coder. `{n}` is the next free round number in its own sequence.

## Verdict grammar (`verdict.py`)

The parser reads a review file and prints exactly one word:

| Signal | Result |
| --- | --- |
| A line starting at column zero with `Verdict: Ship…` (case-insensitive, markdown `**` tolerated) | `ship` |
| A line starting at column zero with `Looks good. Ship.` | `ship` |
| A line starting at column zero with `Verdict: fix…` | `fix` |
| A numbered finding under a `Must fix` heading or group label, when no verdict line is present | `fix` |
| No parseable signal, or a missing/unreadable file | exit 1 |

Precedence: an explicit fix verdict wins over an explicit ship verdict; an explicit verdict wins over the `Must fix` fallback; the fallback wins over `Looks good. Ship.`. Exit 2 is a usage error. The Manager's judgment fallback applies only to exit 1 and is recorded in `summary.md`.

## Commit message grammar (autonomous-pdd)

| Message | Phase |
| --- | --- |
| `PDD project setup for {branch}` | Host-side scaffold commit |
| `PDD design for {branch}` | Design phase |
| `PDD design review round {n}` | Each design review round |
| `PDD implementation plan for {branch}` | Implementation plan |
| `PDD implementation step {m}` | Each implementation step |
| `PDD code review step {m} round {n}` | Each per-step code review round |
| `PDD final review round {n}` | Each final review round |
| `PDD summary update` | Summary/open-findings updates |

The Manager commits every phase, round, and step; the grammar is the runtime contract used for phase reconstruction on resume.

## autonomous-pdd run directory

```text
{checkout_root}.run/
├── vibe/                    # mounted at /home/agent/.vibe
│   ├── config.toml          # model aliases + global [tools.*] policy
│   ├── manager-prompt.md    # Manager workflow, verdict contract, commit grammar
│   ├── agents/
│   │   ├── pdd-manager.toml
│   │   ├── pdd-architect.toml
│   │   ├── pdd-reviewer-basic.toml
│   │   ├── pdd-reviewer-advanced.toml
│   │   └── pdd-coder.toml
│   ├── logs/                # Vibe session logs (DEBUG level)
│   └── export.json          # Vibe run export (token usage, stop reason)
└── params.json              # host-only parameter record for the drift guard
```

`params.json` records `project_git_branch`, the three review budgets, the two instance respawn limits (`max_coding_rounds_per_coder`, `max_review_rounds_per_reviewer`), and `read_only_mount_paths`. `launch_container.py` compares the invocation against it and refuses a mismatch or a missing field, naming it. The run directory holds no key file: the raw key lives in `~/.mistral_key` (mode 600) and reaches the container as the name-only `--env MISTRAL_API_KEY`. Both scripts unlink an `env.txt` left behind by an older version; when the unlink fails they warn on stderr and continue, so a run is never blocked by a stale artefact.

## Generated Vibe configuration

`config.toml` has `log_level = "DEBUG"`, `skill_paths = ["/opt/skills"]`, `max_subagents = 4`, `max_concurrent_subagents = 1`, five `[[models]]` entries (aliases `manager`, `architect`, `reviewer-advanced`, `reviewer-basic`, `coder`), and one global `[tools.*]` block. Agent files have `agent_type`, `display_name`, `description`, `instructions`, `enabled_tools`, and `active_model`; they deliberately have no `[tools.*]` block.

The templates use `{{placeholder}}` substitution. `gen_container_config.py` rejects a template that uses an unknown placeholder and escapes TOML strings for the agent files.

## opencode agent and permissions

`ponytail-review-readonly.md` frontmatter: `description`, `mode`, `model`. The body is the system prompt and declares the single writable file.

Permissions are an ordered list of entries:

```json
{ "action": "edit|shell|read|glob|grep|webfetch|websearch|external_directory|subagent|execute|question",
  "resource": "<glob or command pattern>",
  "effect": "allow|ask|deny" }
```

## Vibe configuration

Agent file (`.vibe/agents/ponytail-reviewer.toml`): `agent_type`, `display_name`, `description`, `instructions`, `safety`, `enabled_tools`, `active_model`, plus `[tools.bash]` and `[tools.write_file]` blocks with `permission`, `allowlist`, `denylist`, and `outside_workdir`.

Model preset (`.vibe/config.toml`):

| Field | Value in this repository | Meaning |
| --- | --- | --- |
| `name` | `zai-glm-5-3` | Provider model ID |
| `provider` | `mistral` | Built-in Mistral API provider |
| `alias` | `reviewer` | Local alias used by `active_model` |
| `thinking` | `max` | Reasoning level sent to the provider |
| `max_context_length` | `1000000` | Context window used for compaction |
| `auto_compact_threshold` | `800000` | Input-token count that triggers compaction |

## aletheia baseline (subproject)

One in-memory per-process `BaselineStore` keyed by resolved path; an entry exists exactly while its file is under review.

```mermaid
erDiagram
    BASELINE_STORE ||--o{ BASELINE : holds
    BASELINE {
        Path resolved_path "symlinks followed"
        string-or-null content "null = creation marker"
    }
```

`content is null` marks a file planned for creation: its diff is computed against the empty text and rejecting it deletes the file. The `edit` tool result adds `created` (bool), `baseline_registered` (bool), and the review `url`; edit results additionally echo `old_string`/`new_string` (creation results do not echo the whole file).

## Compliance metadata

`REUSE.toml` contains annotation groups. Each group has:

- `path` — one path or an array of paths;
- `SPDX-FileCopyrightText` — one copyright line or an array;
- `SPDX-License-Identifier` — SPDX identifier.

Groups in this repository: original MIT content (including `autonomous-pdd`, its planning artifacts, and its tests), modified ponytail derivative (MIT), verbatim ponytail copy (MIT), modified Strands derivatives (Apache-2.0), and the agentskills specification asset (CC-BY-4.0). `LICENSES/` holds the full texts; `THIRD-PARTY-NOTICES.md` holds human-readable attribution.

## Test harness model

| Symbol | Meaning |
| --- | --- |
| `$OUT_FILE` | Temporary file capturing stdout+stderr of the last `run`/`run_in` call |
| `$RC` | Exit code of the last `run`/`run_in` call |
| `TESTS_RUN`, `TESTS_FAILED` | Counters updated by `ok`/`fail` |
| `WORK_DIR` | Scratch directory under `.local/`; suites create fixtures there and leave them for inspection |
| `finish` | Prints a summary and returns non-zero when any check failed |

Suites signal failure only through `finish`; individual `assert_*` helpers record results and never exit early. The autonomous-pdd suite adds `run_split`/`run_in_split` (separate stdout and stderr in `$OUT_FILE`/`$ERR_FILE`), `assert_out_is`, `assert_err_grep`, `assert_files_eq`, `assert_mode`, `assert_line_after`, and glob-based `assert_matches`/`assert_not_matches`.
