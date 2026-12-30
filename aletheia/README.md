# Aletheia

**Aletheia** (ἀλήθεια: unconcealment) gives terminal coding agents the
Zed-style **asynchronous change review** workflow: the agent edits files
with its own built-in tools, you review the live diff in a local web GUI,
and approve or reject per file — without ever blocking the conversation.

Aletheia is **hook-native**: it never replaces the host's `edit` or
`write_file` tools. It ships as a
[Vibe Code CLI plugin](https://docs.mistral.ai/vibe/code/cli/plugins)
whose hooks watch the built-in tools from the side:

1. A `pre_tool` hook snapshots each file the built-in tools are about to
   change (the baseline). The edit itself is the host's own.
2. The agent **edits the files normally**. Changes are on disk, so linters
   and tests see them; the review page always shows the
   [live diff](#live-review). Failed edits are cleaned out of the review
   automatically.
3. Once per turn you get the review URL: a compact **side-by-side diff**
   per file. **Approve** (keep the change), **edit** then approve, or
   **reject** (restore the original content) — per file or all changed
   files at once.
4. A rejection rolls the file back on disk **and** reaches the agent at
   its next turn end as review feedback, telling it which files were
   rejected and rolled back.

```mermaid
sequenceDiagram
    participant U as User
    participant A as Vibe agent (built-in edit)
    participant S as Aletheia review server (loopback daemon)
    U->>A: task
    A->>S: pre_tool hook records the baseline
    A->>A: edits files on disk, runs linters
    A->>U: review URL (once per turn)
    U->>S: reviews live highlighted diffs
    U->>S: approve (adopt) / edit+save / reject (rollback)
    S->>S: rejected files restored on disk, queued as feedback
    S-->>A: post_agent hook denies the turn with the rejection list
```

There is **no MCP server and no extra tool**: the agent's editing
primitives stay the host's own, and nothing is written to your
`config.toml`, `disabled_tools`, or `AGENTS.md`.

## Live review

The review page compares each file's pre-edit snapshot with its current
content, so it never goes stale: you can run linters and tests while the
diff updates. Entries that never drifted (the recorded edit failed or was
denied at the approval prompt) are shown as ignorable — no pointless
reject. Only UTF-8 text files can be reviewed; binaries and directories
are reported as unsupported. The review server listens on loopback only
and is shared by every session on the machine; sessions are keyed by the
root session id, so concurrent agents and their subagents each get their
own review.

## Install

You need `uv` on `PATH` (the plugin's hooks run
`uvx --from epinoia-aletheia aletheia <hook>`). From the project root:

```console
uvx --from epinoia-aletheia aletheia plugin
```

This copies the bundled plugin into `<project>/.vibe/plugins/aletheia/`.
Commit the directory: the repository itself opts the project into
Aletheia, and your teammates get it from the checkout. Vibe loads
project plugins only in
[trusted folders](https://docs.mistral.ai/vibe/code/safety-approvals-permissions#trusted-folders),
which matches Aletheia's trust model. Restart Vibe (or run
`/reload-plugins`) and check with `/hooks` that the four aletheia hooks
are listed.

To run the server manually (it is normally launched lazily on the first
edit and daemonized):

```console
uvx --from epinoia-aletheia aletheia serve
```

## Configuration

| Variable | Default | Meaning |
| --- | --- | --- |
| `ALETHEIA_HOST` | `127.0.0.1` | bind host of the review web GUI |
| `ALETHEIA_PORT_FILE` | `~/.aletheia_port` | where the port is found |

No port needs configuring: the server binds a free port and publishes it
via the port file, which every hook health-checks — a stale file (a
crashed server) is detected and repaired by relaunching, never trusted.

## How a rejection reaches the agent

The `post_agent` hook fires at every turn end. When the server has
pending rejections for the session, the hook denies the turn: Vibe
injects the reason as a retry message listing the rejected files, the
fact that they were rolled back on disk, and the review URL. A rejection
made while the agent is idle is delivered at the next turn end; the
retry budget (3 per turn, shared with `post_llm` hooks) bounds the loop.

## Development

Building, testing, architecture, and contribution notes live in
[DEVELOPER_GUIDE.md](DEVELOPER_GUIDE.md).

## License

MIT — see [LICENSE](LICENSE).
