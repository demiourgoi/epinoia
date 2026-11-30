# Generated per-run Vibe configuration for the autonomous-pdd skill.
# The aliases below are referenced by the generated agent files
# (active_model); the skills are baked into the image at /opt/skills.
# The three review budgets travel as PDD_MAX_*_ROUNDS env vars, not here.

skill_paths = ["/opt/skills"]
max_subagents = 4
max_concurrent_subagents = 1

# Manager: orchestrates the workflow; the only agent allowed to commit.
[[models]]
name = "deepseek-v4-1-flash-1017"
provider = "mistral"
alias = "manager"
thinking = "max"

# Architect: codebase summary, design, plan.
[[models]]
name = "mistral-large-4-0"
provider = "mistral"
alias = "architect"
thinking = "high"

# Advanced reviewer: design, late code, and final reviews.
[[models]]
name = "zai-glm-5-3"
provider = "mistral"
alias = "reviewer-advanced"
thinking = "max"
max_context_length = 1000000
auto_compact_threshold = 800000

# Basic reviewer: early per-step code review rounds.
[[models]]
name = "mistral-large-4-0"
provider = "mistral"
alias = "reviewer-basic"
thinking = "max"

# Coder: implementation steps and review fixes.
[[models]]
name = "deepseek-v4-1-flash-1017"
provider = "mistral"
alias = "coder"
thinking = "max"

# Effective tool policy. Vibe 3.1.5 ignores [tools.*] blocks in agent files
# (it logs them as "an agent may not set ... ignored. What runs without
# asking is the approval policy's"), so the enforceable allow/deny list
# lives here, in the generated config. The per-agent blocks remain in the
# agent files as intent documentation; the subagents' enabled_tools narrow
# the tool set. The container is the trust boundary; the denylist keeps the
# dangerous git and shell operations blocked for every agent.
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
