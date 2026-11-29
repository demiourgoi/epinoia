# autonomous-pdd agent skill

We want to implement an _agent skill_ called **`"autonomous-pdd"`** on the directory skills/autonomous-pdd. 

The __goal__ of that skill is implementing the same software development process as the PDD skill skills/pdd, but modified as follows:

- fully unattended: an agent can perform the PDD process starting from a rough idea, without any human intervention. We will use this prompt as the starting point

```
Use the PDD skill. Setup a PDD project for the requirements specified above, and follow the PDD process

Use the requirement ideas as an starting point, but consider them critically, and feel free to consider better alternatives, striving for simplicity, extensibility, correctness and robustness 

Use the ponytail review skill to review the design, and the code implemented on each of the implementation plan steps. You must run at most 3 review rounds, incorporating all the review suggestions, and stopping after 3 rounds or when you get a “ship it” verdict on the review

Create a commit for each phase of the PDD process, and for the code for each implementation step

When you are done send a PR to the repo specified above, with the PDD artifacts and the implementation code

You must complete this task fully unattended, completing it without any additional user input. Every time you don't know something, research to figure out the answer, and use your best judgement 
```

- Assume all agents have access to the following skills: 
  - `skills/pdd` for the PDD process
  - `skills/ponytail-review/SKILL.md` for performing reviews. Please ignore `skills/ponytail-review-pdd`, the agent should not have access to that
  - `skills/codebase-summary` for summarizing the codebase
- Instead of having one agent doing the whole process, assume the skill is running on an agent harness with support for both custom agents and subagents. The `autonomous-pdd` skill runs in the top level agent, that is the only agent that interfaces with the user, and that coordinates the execution of several subagents:
  - `autonomous-pdd` is written as an agent SOP, using the skill .agents/skills/agent-sop-author aka /agent-sop-author
    - Parameters:
      - project_git_repo: local path to a git repository. By default the one that contains the current directory
      - rough_idea_path: Path to rough idea as a markdown file.
      - project_git_branch: name of an existing or new branch in the git repo, to use for the project. This is used as the PDD project_name parameter
      - read_only_mount_paths: path to one or local directories (separated with ","). This might contain a parent path of the git repo. This is useful for giving access to the agents to other related git repos, like e.g. dependencies of the project we are working on project_git_repo
      - harness: which coding agent CLI harness to use. Defaults to "vibe" for Mistral vibe CLI. Currently only "vibe" is supported
      - max_design_review_rounds: positive integer, default to 5
      - max_impl_step_review_rounds: positive integer, default to 5
      - max_final_review_rounds: positive integer, default to 3
    - Steps
      1. Make sure a git worktree for {project_git_repo} and {project_git_branch} exists, creating it if needed. We will work on that git worktree for the rest of the SOP.
        - Copy to the worktree directory any file in the repo working copy that is not added to git
      2. Create Project Structure: as specified on skills/pdd/SKILL.md, but extended with creating {project_dir}/summary.md and recording all the SOP parameters in a "## Project parameters" section at the start of the document. Save this setup in a git commit with message "PDD project setup for {project_git_branch}"
        - We'll ask all agents to read {project_dir}/summary.md and use it as context
      3. Launch a docker container for the Manager agent: more instructions below
      4. Print the docker container name, and commands to show the container logs, to log into the container to interact with the harness session inside the container 

- To launch the docker container 
  - See https://docs.docker.com/reference/cli/docker.md for a reference on docker. Use the `docker` CLI for all interactions with docker. 
  - Create a suitable Dockerfile on skills/autonomous-pdd/assets/Dockerfile using a secure, open source and lightweight base image. That image should have preinstalled: mistral vibe CLI, opencode, uv (`curl -LsSf https://astral.sh/uv/install.sh | sh`), sdkman (`curl -s "https://get.sdkman.io" | bash`), nvm (`curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.41.0/install.sh | bash`, also run after `nvm install --lts && nvm use --lts`)  
  - Build the docker image if not built locally already
  - To launch the docker container
    - Use {project_git_branch} as container name, using a suffix `-1`, `-2` etc if already in use
    - Launch container with `-d --it` so we can see the agents progress in the container logs 
    - Do NOT use `--rm` so the container persists.
    - Use the right format setting for {harness} CLI so the container logs are easy to read
    - Mount as read-only any standard built tool directory like `~/.mpmrc` or `~/.m2/settings.xml`
    - Mount as read-only all paths in {read_only_mount_paths}
    - Mount as read-only the directories corresponding to {harness}, to make the agent skills and custom agents available in the container  
    - Mount the git worktree as read-write

- Assume `docker`, {harness}, and `rg` are installed

- For all custom agents
  - The instructions of all the agents provide the following basic context:
    - Ask them to read {project_dir}/summary.md, and the PDD skill
    - Indicate all the mounts paths, and whether they are read-only or read-write
  - Define the subagents so they have pre-approved permissions, and in their prompts make clear to them that they run unattend and cannot ask for permissions: "You must complete this task fully unattended,..." etc from above
    - For the permissions take into account that all this is running inside a docker container, so we can be a bit more aggressive. 
    - In particular all agents should be able to use `git` to check for changes.
      - Only the Manager agent will have permissions to create commits
      - `git push` and git branch creation will be explicitly forbidden
  - Inter-agent communication works mostly via artifacts on disk: either PDD artifacts or code. Subagents return minimal text to the subagent
  - All agents have `agent_type = "subagent"`, except the "Manager" that has `agent_type = "agent"`
  - Do not abstract agent instructions into a skill, as those must be dependent on {harness}. In particular I was not able to make the `grep` tool work for Mistral Vibe 3.1.5, see the instructions of .vibe/agents/ponytail-reviewer.toml for a workaround 
  
  - We use the following custom agents. Each of them has instructions created with /agent-sop-author

    - Architect:
      - Tasks: 
        - Start the design:
          1. Make sure a codebase summary for the skills/codebase-summary agent skill is available for the project. For monorepos there could be more than 1 codebase if several components are modified, make sure to read the right ones. Create the codebase/s if missing, using the codebase-summary skill
          2. Interleave "Requirements Clarification" and "Research Relevant Information" as needed
          3. Create Detailed Design: initial version to be reviewed
        - Adress design review: "Adress the design review comments in {project_dir}/design/detailed-design-review-{n}.md. Push back in some suggestion if you consider it so, but provide a justification of your decision". The rebuttal is written to detailed-design-review-v{n}-rebuttal.md, no code should be changed.
        - Do the PDD steps to Develop Implementation Plan and Summarize and Present Results: after the design has been approved: taking into account that {project_dir}/summary.md already exists, and appending at the end of that file
      - Default model: model Mistral Large 4, thinking level high

    - Reviewer: 
      - Task: use skills/ponytail-review (NOT skills/ponytail-review-pdd) to review the design (both the design itself, and its compliance to the rough idea, and the consistency of the idea honing), implementation steps (checking compliance to the plan and idea honing), and a final review of the whole PDD project. Take into account the rebuttal from previous rounds, if any.
        - All reviews are written in markdown files with the following names:
          - Design review: {project_dir}/design/detailed-design-review-v{n}.md
          - Code review: {project_dir}/implementation/step-{m}-review-v{n}.md
          - Final review: {project_dir}/summary-review-v{n}.md
      - Default model: GLM 5.3, thinking level max
        - alternative model: model Mistral Large 4, only for code reviews

    - Coder
      - Tasks: 
        - implement the implementation plan
        - Adresssing code reviews for each implementation step:  "Adress the code review comments for step {m} in {project_dir}/implementation/step-{m}-review-v{n}.md. Push back on a suggestion if you consider it so, but provide a justification of your decision". The rebuttal is written to {project_dir}/implementation/step-{m}-review-v{n}-rebuttal.md, code is changed accordingly.
        - Adress the final review rounds: also provide a rebuttal, and make the required code changes
      - Default model: DeepSeek v4.1 Flash, thinking level Max

    - Manager
      - Task:
        - Launch each of the corresponding subagents and wait for their results. The instructions contain a mermaid diagram for the following workflow:
          - Start with the Architect
          - Launch a Reviewer for GLM 5.3 (the "advanced reviewer"). Make up to {max_design_review_rounds} design review rounds alternating between Architect and Reviewer
          - Ask the Architect to write the implementation plan
          - For each implementation step
            - Launch the Coder
            - Launch another Reviewer for Mistral Large 4, and do `floor({max_impl_step_review_rounds}/2)` code review rounds between that "basic reviewer" and the Coder
            - Do `max_impl_step_review_rounds - floor({max_impl_step_review_rounds}/2)` code review rounds between the advanced reviewer and the Coder
          - Do {max_final_review_rounds} review rounds between the advanced reviewer and the Coder
          - Use the codebase-summary skill to update the codebase summary accordingly
          - Create a new section "## PR summary" at the end of {project_dir}/summary.md with a summary of the changes that can be used to send a code review for the whole PDD project. Comply with repo conventions like PR templates that might be available in the repo 
        - At every step the manager commits in git any new or modified file. The commit message corresponds to the PDD phase, review round, or implementation step. All PDD artifacts, reviews and rebuttals must be committed, irrespective of the .gitignore files in the repo
      - Default model: DeepSeek v4.1 Flash, thinking level Max

  - Note: for all the reviews, the final artifacts have the expected PDD name: e.g. design/detailed-design.md. Older versions have a version qualifier: e.g. design/detailed-design-v1.md. But for example design/detailed-design.md is always the latest version
 
- For developing this skill, use all quality assurance tools on this repo that make sense

- On skills/autonomous-pdd/references/references.md add the following links
  - https://docs.docker.com/reference/cli/docker.md
  - https://docs.mistral.ai/llms/vibe/code/llms.txt

- Assume this skill should work for Mistral Vibe CLI (see https://docs.mistral.ai/llms/vibe/code/llms.txt), but make the skill as much independent from Vibe CLI and any other harness as possible
  - Some things like the custom agent configuration must be specific to vibe CLI. Try to extract as much into into other agent skills as possible. Create any required agent skill to `skills`
- Add a setup script to skills/autonomous-pdd that installs all required files. If `-g` is passed to the script it uses global install path, otherwise local paths
  - Add a `-harness` argument that for now will only support `vibe` (referring to Mistral Vibe CLI) as the only argument. But this setup script should be extensible to support other agent harnesses in the future
  - The setup script also builds the image skills/autonomous-pdd/assets/Dockerfile
