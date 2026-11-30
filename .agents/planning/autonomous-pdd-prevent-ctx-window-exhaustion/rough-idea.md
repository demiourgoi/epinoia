# Prevent context window exhaustion

For skills/autonomous-pdd we are using the same subagent for many review rounds, and for long tasks. That might exhaust the LLM context window, or start lowering the performance of the LLM as the context fills. That is not really required because we have the PDD artifacts as persistent context the agents can use when starting a new session

We want to modify skills/autonomous-pdd as follows to prevent that:

- We use two instances of the Architect agent, with the same configuration:
  - One for the codebase summary, requirements clarification and research
  - A new one, with fresh context, for creating the detailed design, and performing the review rounds
- We change the Coder for a fresh instance with empty context after {max_coding_rounds_per_coder} implementation steps, that is a new parameter with a default of 2
- Same for reviewers, after  {max_review_rounds_per_reviewer with a default of 3
- For the final review we start with fresh Coder and reviewer, with the same turn limits
- We do not need to refresh the Manager, because the subagents are communicating with him with short messages, and between them using PDD artifacts. 
  - The Manager must rely mostly on the detailed design and the implementation plan to prepare the PR summary at the end

For this to work

- all agents must be instructed to read at least the latest versions of all the following PDD artifacts, if available: idea-honing, detailed design, implementation plan, summary, and also suggest to read research files on demand
- The location of the relevant codebase summaries is added to summary.md
- All Reviewers are asked to read all the previous review rounds for whatever they are reviewing

See .agents/summary/index.md for a summary of this codebase

Evaluate:

- Does this make sense?
- Are those sensible values for the new parameters?
- Can we instead detect
