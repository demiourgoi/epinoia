# References

## Docker

- Docker CLI reference: <https://docs.docker.com/reference/cli/docker.md>
- `docker build`: <https://docs.docker.com/reference/cli/docker/build-legacy/>
- `docker run`: <https://docs.docker.com/reference/cli/docker/container/run/>

## Mistral Vibe CLI

- Vibe CLI documentation index: <https://docs.mistral.ai/llms/vibe/code/llms.txt>
- Agents and subagents: <https://docs.mistral.ai/llms/vibe/code/cli/agents/llms.txt>
- Configuration reference: <https://docs.mistral.ai/llms/vibe/code/cli/configuration-reference/llms.txt>
- Programmatic mode: <https://docs.mistral.ai/llms/vibe/code/cli/work-with-cli/llms.txt>
- Skills discovery: <https://docs.mistral.ai/llms/vibe/code/cli/skills/llms.txt>
- Vibe installation: <https://docs.mistral.ai/llms/vibe/code/cli/llms.txt>

## Mistral API key

- API key page: <https://chat.mistral.ai/code/extensions> — open it, click
  **Advanced**, and copy the Mistral key.
- Store the raw key in `~/.mistral_key` as one line, created with an editor so
  it never reaches the shell history, then run `chmod 600 ~/.mistral_key`.
  Nothing is sourced or exported: `launch_container.py` reads the file itself
  and passes the variable by name (`--env MISTRAL_API_KEY`).

## Base image

- `debian:bookworm-slim`: <https://hub.docker.com/_/debian>
