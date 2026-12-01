# Generated per-run Vibe configuration for the autonomous-pdd skill.
# The aliases below are referenced by the generated agent files
# (active_model); the skills are baked into the image at /opt/skills.
# The three review budgets travel as PDD_MAX_*_ROUNDS env vars, not here.

# Maximum logging for every agent: the log is session-wide, not per agent,
# and DEBUG is the most verbose documented level. The log lands in
# /home/agent/.vibe/logs/vibe.log, i.e. {checkout_root}.run/vibe/logs/vibe.log
# on the host.
log_level = "DEBUG"

# Model presets. Every model used by an agent runs at its full context
# window and at the highest thinking level its provider accepts (the Vibe
# model catalog's per-model reasoning list); a level outside that list is a
# hard 400 from the API (reasoning_effort max is not supported for this
# model). Catalog facts: all three models expose 1,048,576 tokens; supported
# levels are high (Mistral Large 4), high|max (GLM 5.3), and high|max
# (DeepSeek v4.1 Flash). The auto-compact threshold sits well below the
# the window and above the largest output budget, so a 1M context can still
# emit its full response.

skill_paths = ["/opt/skills"]
max_subagents = 4
max_concurrent_subagents = 1

# Manager: orchestrates the workflow; the only agent allowed to commit.
[[models]]
name = "deepseek-v4-1-flash-1017"
provider = "mistral"
alias = "manager"
thinking = "max"
max_context_length = 1048576
auto_compact_threshold = 900000

# Architect: codebase summary, design, plan.
[[models]]
name = "mistral-large-4-0"
provider = "mistral"
alias = "architect"
thinking = "high"
max_context_length = 1048576
auto_compact_threshold = 900000

# Advanced reviewer: design, late code, and final reviews.
[[models]]
name = "zai-glm-5-3"
provider = "mistral"
alias = "reviewer-advanced"
thinking = "high"
max_context_length = 1048576
auto_compact_threshold = 900000

# Basic reviewer: early per-step code review rounds.
[[models]]
name = "mistral-large-4-0"
provider = "mistral"
alias = "reviewer-basic"
thinking = "high"
max_context_length = 1048576
auto_compact_threshold = 900000

# Coder: implementation steps and review fixes.
[[models]]
name = "deepseek-v4-1-flash-1017"
provider = "mistral"
alias = "coder"
thinking = "max"
max_context_length = 1048576
auto_compact_threshold = 900000

# Effective tool policy. The agent files carry no [tools.*] block: Vibe 3.1.5
# ignores agent-file allow/deny lists and lets an agent-level permission only
# narrow the session's, so a "permission = ask" there would silently turn
# every shell call into a headless denial. This block is the single policy
# for every agent; the subagents' enabled_tools narrow the tool set. The
# container is the trust boundary; the denylist keeps the dangerous git and
# shell operations blocked for every agent.
[tools.read_file]
permission = "always"
outside_workdir = "deny"

[tools.write_file]
permission = "always"
outside_workdir = "deny"

[tools.edit]
permission = "always"
outside_workdir = "deny"

[tools.skill]
permission = "always"

[tools.todo]
permission = "always"

[tools.agents_spawn]
permission = "always"

[tools.bash]
permission = "always"
denylist = [
  # remote operations and branch changes belong to the human on the host
  "git push",
  "git fetch",
  "git pull",
  "git remote",
  "git clone",
  "git branch",
  "git checkout",
  "git switch",
  "git worktree",
  "git tag",
  # history-destroying or history-rewriting commands
  "git reset",
  "git rebase",
  "git merge",
  "git clean",
  "git restore",
  "git stash",
  "git cherry-pick",
  "git revert",
  "git am",
  "git apply",
  "git rm",
  "git commit --amend",
  # directory-escape forms; the shell must stay in the working directory
  "git -C",
  "git --git-dir",
  "git --work-tree",
  "cd",
  "pushd",
  # destructive shell commands
  "rm",
  "rmdir",
  "shred",
  "dd",
  "mkfs",
  "fdisk",
  "mount",
  "umount",
  "chmod",
  "chown",
  "chgrp",
  "sudo",
  "su",
  "kill",
  "pkill",
  "reboot",
  "shutdown",
  "systemctl",
  "service",
  # file slicing belongs to read_file (offset/limit), not the shell
  "sed",
  "awk",
]
