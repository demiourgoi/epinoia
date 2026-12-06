# References

## Docker

- Docker CLI reference: <https://docs.docker.com/reference/cli/docker.md>
- `docker build`: <https://docs.docker.com/reference/cli/docker/build-legacy/>
- `docker run`: <https://docs.docker.com/reference/cli/docker/container/run/>

## Mistral Vibe CLI

- Vibe CLI documentation index: <https://docs.mistral.ai/llms/vibe/code/llms.txt>
- Configuration reference (tool policy, `active_model`):
  <https://docs.mistral.ai/llms/vibe/code/cli/configuration-reference/llms.txt>
- Programmatic mode (`vibe -p`, the form the workflow adapter dispatches):
  <https://docs.mistral.ai/llms/vibe/code/cli/work-with-cli/llms.txt>

## Mistral API key

- API key page: <https://chat.mistral.ai/code/extensions> — open it, click
  **Advanced**, and copy the Mistral key.
- Store the raw key in `~/.mistral_key` as one line, created with an editor so
  it never reaches the shell history, then run `chmod 600 ~/.mistral_key`.
  Nothing is sourced or exported: `launch_container.py` reads the file itself
  and passes the variable by name (`--env MISTRAL_API_KEY`).

## spec-kit

- Spec Kit documentation: <https://github.github.io/spec-kit/>
- Workflows overview (run, gates, resume):
  <https://github.github.io/spec-kit/workflows/overview.html>
- Developing workflows: <https://github.github.io/spec-kit/workflows/developing.html>
- Workflow expressions (the `{{ }}` language, `contains`, `from_json`,
  interpolation and shell safety): <https://github.github.io/spec-kit/workflows/expressions.html>
- Built-in step types (`prompt`, `shell`, `if`, `do-while`, `gate`, capture
  fields, `max_iterations`):
  <https://github.github.io/spec-kit/workflow-steps/overview.html>
- Vibe integration (multi-install safety, workflow dispatch, model
  selection via `VIBE_ACTIVE_MODEL`):
  <https://github.github.io/spec-kit/integrations/vibe.html>
- opencode integration (workflow dispatch with `-m`, hidden
  `.specify/**` paths and `--configure-ignore-file`):
  <https://github.github.io/spec-kit/integrations/opencode.html>
- Spec Kit repository: <https://github.com/github/spec-kit>

## opencode

- opencode documentation: <https://opencode.ai/docs/>
- Configuration (providers, permissions):
  <https://opencode.ai/docs/config/>
