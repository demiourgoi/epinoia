# Generated per-run Vibe configuration for the autonomous-pdd skill.
# The aliases below are referenced by the generated agent files
# (active_model); the skills are baked into the image at /opt/skills.
# The three review budgets travel as PDD_MAX_*_ROUNDS env vars, not here.

skill_paths = ["/opt/skills"]
max_subagents = 4
max_concurrent_subagents = 1

# Manager: orchestrates the workflow; the only agent allowed to commit.
[[models]]
name = "deepseek-v4.1-flash"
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
name = "deepseek-v4.1-flash"
provider = "mistral"
alias = "coder"
thinking = "max"
