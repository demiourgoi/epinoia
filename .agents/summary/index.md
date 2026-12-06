# Knowledge Base Index

<!-- tags: index, routing, metadata -->

This directory is the detailed knowledge base for the `epinoia` repository. It is written for AI assistants and developers who need to understand or change the repository without reading every file.

## How to use this knowledge base

- Start here. Each entry below states what the file covers and when to open it.
- For a quick orientation, read `codebase_info.md`, then `architecture.md`.
- For a change, read the file that owns the affected area and cross-check the relevant interfaces and tests.
- Treat these documents as an index into the code: verify claims against the actual files before editing.
- When architecture, layout, commands, or conventions change, update this directory and `AGENTS.md` in the same change.

## Files

| File | Purpose | Open when |
| --- | --- | --- |
| `codebase_info.md` | Identity, stack, directory map, entry points, repository state | You need orientation or a file-layout overview |
| `architecture.md` | Layers, execution surfaces, design principles, failure containment | You need to understand how the pieces fit or why a decision was made |
| `components.md` | Every component, its responsibility, and its key files | You need to find where a behavior lives |
| `interfaces.md` | CLI flags, exit codes, stdout/stderr contracts, agent/config/file interfaces, environment variables | You are changing a command, config, or agent contract |
| `data_models.md` | Skill frontmatter, PDD artifacts, review artifacts, run directory, verdict/commit grammars, permissions, Vibe config, compliance metadata, test harness model | You need the exact shape of a file or record |
| `workflows.md` | Install, PDD lifecycle, PDD review, skill authoring, compliance, tests, Vibe review, aletheia change review, unattended PDD | You need the order of operations or a sequence diagram |
| `dependencies.md` | Required and optional tools, models, container image contents, uvx tooling, third-party inventory, portability notes | You need to know what must be installed or what a change may break |
| `review_notes.md` | Consistency findings, coverage gaps, recommendations | You need to know what is verified, what is not, and what to improve |

## Relationships

```mermaid
graph TB
    IDX[index.md] --> CI[codebase_info.md]
    IDX --> AR[architecture.md]
    IDX --> CO[components.md]
    IDX --> IN[interfaces.md]
    IDX --> DM[data_models.md]
    IDX --> WF[workflows.md]
    IDX --> DE[dependencies.md]
    IDX --> RN[review_notes.md]
    AR --> CO
    AR --> WF
    CO --> IN
    IN --> DM
    WF --> IN
    DE --> CI
    RN --> AR
```

## Question routing

| Question | Read |
| --- | --- |
| What is epinoia, and where is a given file? | `codebase_info.md` |
| Why are opencode files installed at the git root but Vibe files at the target root? | `architecture.md`, `interfaces.md` |
| How does a PDD review run end to end? | `workflows.md` (section 3) |
| What flags does `run-review.sh` accept, and what does it print? | `interfaces.md` |
| Where is the default review model defined? | `interfaces.md`, `dependencies.md` |
| What does a review file or diff file look like? | `data_models.md` |
| How do I add or validate a skill? | `workflows.md` (section 4), `.agents/skills/agent-sop-author/SKILL.md` |
| What is the aletheia MCP server, and how do agents review changes with it? | `codebase_info.md`, `components.md`, `workflows.md` (section 8) |
| How does the aletheia `edit` tool create files, and which built-in tools does it replace? | `interfaces.md`, `components.md` |
| How does `autonomous-pdd` run PDD unattended? | `codebase_info.md`, `architecture.md`, `workflows.md` (section 9) |
| How does `autonomous-pdd-spec-kit` run PDD on a spec-kit workflow? | `workflows.md` (section 10), `components.md`, `interfaces.md` |
| How does `autonomous-pdd` keep subagent contexts bounded? | `workflows.md` (section 9.3), `components.md`, `architecture.md` |
| What does each `autonomous-pdd` script accept and print? | `interfaces.md` |
| What is in `{checkout_root}.run/`, and which parts are mounted? | `data_models.md`, `interfaces.md` |
| How does the Manager decide a review is approved? | `data_models.md` (verdict grammar), `interfaces.md` (`verdict.py`) |
| How do I resume an interrupted autonomous-pdd run? | `workflows.md` (section 9.4), `skills/autonomous-pdd/SKILL.md` |
| How do I resume an interrupted autonomous-pdd-spec-kit run, and where does the workflow keep its state? | `workflows.md` (section 10), `skills/autonomous-pdd-spec-kit/SKILL.md` |
| How do I record third-party content? | `workflows.md` (section 5), `.agents/skills/update-third-party-notices/SKILL.md` |
| Which tests cover a change, and what is missing? | `review_notes.md` |
| What external tools or licenses are involved? | `dependencies.md` |

## Example queries this knowledge base answers

- "Which directory is copied by `make install`, and where does each part land?"
- "How is the reviewer prevented from editing files?"
- "How does `run-review.sh` choose the review revision number?"
- "What happens when `code-uncommitted` has no changes?"
- "Which file is the source of truth for the review model?"
- "Which files must be updated when third-party content is added?"
- "Which test suites run by default, and which spend model tokens?"
- "What does `autonomous-pdd` bake into its Docker image, and how is the Vibe version pinned?"
- "Why does the generated `config.toml` carry the tool policy instead of the agent files?"
- "What happens when a review budget is exhausted without a ship?"
- "What happens when a Coder or Reviewer instance reaches its respawn limit?"
