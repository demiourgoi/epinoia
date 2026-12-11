# Developer guide

## Agent skills

The skills in `.agents/skills` are for developing in this repo. The skills in `skills` are artifacts.

### Skills based on [Strands agents SOPs](https://github.com/strands-agents/agent-sop)

`skills/pdd` and `skills/codebase-summary` are modified derivatives, and
so is `.agents/skills/agent-sop-author` (it now generates agent skills
instead of `.sop.md` SOP files). All remain licensed under Apache-2.0 —
see [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).


### Skills based on [ponytail](https://github.com/DietrichGebert/ponytail)

`skills/ponytail-review` is the upstream `ponytail-review` agent skill copied
verbatim (byte-identical, MIT-licensed), shipped as an installable artifact.
`.opencode/agents/ponytail-review-readonly.md` is a custom opencode agent
derived from a modification of that same skill: the skill body became the
agent's system prompt with a hard read-only restriction, and section 3 ("Check
before you report") was kept verbatim. Its read-only permissions live in
`.opencode/opencode.json` (`agents.ponytail-review-readonly.permissions`),
which also ships the agent. `.vibe/agents/ponytail-reviewer.toml` is the
equivalent vibe agent: it references the skill by name and restricts itself to
read-only tools (`enabled_tools`/`disabled_tools`). `skills/ponytail-review-pdd`
is the skill that launches the opencode agent to review PDD artifacts; its
tests live in `tests/skills/ponytail-review-pdd`. See
[THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md) for attribution.

## How To

### How to create a skill

1. Ask `/agent-sop-author` to create the skill, providing a list of parameters, a list of steps, and some positive and negative examples.
    - The skill is generated directly in the Agent Skills format: a `skill-name/` directory with a `SKILL.md` (frontmatter plus SOP prompt body) and deterministic logic in `scripts/`.
    - It is also useful to consolidate an existing agent thread into a skill.
2. Validate procedural skills with `.agents/skills/agent-sop-author/validate-skill.py --procedural <skill-dir>` (e.g. `skills/my-skill`).

For non-procedural skills, omit `--procedural`; validation then checks generic
frontmatter and Agent Skills specification compliance without imposing the SOP
body structure.

Remember to favor deterministic scripts in `scripts/` over prose instructions in the SKILL.md, when possible.

### How to run the tests

`make test` runs the Python quality gates for the skill scripts (ruff's
linter and formatter check, and mypy, all through `uvx`) and then every
hermetic test suite in `tests/`; suites are any `test-*.sh` files and new
ones are picked up automatically. `make format` applies ruff's formatter, and
`tests/run.sh` runs only the suites. `make test-e2e` additionally runs the
live opencode smoke tests, which need opencode authentication and spend a few
cents of tokens; full LLM reviews are deliberately not automated because they
cost real reasoning money. See [tests/README.md](tests/README.md) for details.

### How to install the skills and agent config into a project

From the project to install into, run:

    make -C /path/to/epinoia install

`TARGET_DIR` defaults to the caller's `$PWD`, so this installs into the
current project. You can also name the target explicitly:

    make -C /path/to/epinoia install TARGET_DIR=/path/to/project

This copies every skill from `skills/` into `TARGET_DIR/.agents/skills/`
(where Zed discovers project skills). The opencode agent and config go to the
**git root** of `TARGET_DIR` (`.opencode/`), or to `TARGET_DIR` itself when it
is not inside a git repository: opencode discovers `.opencode/` directories
from its working directory up to the filesystem root, and the review script
runs opencode at the repository root, so the files must live there to be found
(an install inside a subdirectory of a repository is invisible to them). The
vibe agent and config go to `TARGET_DIR` itself (`.vibe/`), because vibe runs
from the project directory and loads the closest `.vibe/` walking up from it.
Existing files are overwritten; other files in the target are left untouched.
The opencode agent's `LICENSE` sidecar travels with it, so attribution stays in
place.

### How to run Mistral Vibe in a Docker sandbox

`mistral-vibe/` contains a [Docker Sandboxes
kit](https://docs.docker.com/learn/content/mistral-vibe-sandbox/) for running
Mistral Vibe in an isolated microVM. The kit restricts outbound network access
to the Mistral endpoints listed in `vibe.yaml` and injects the API key through
a host-managed proxy.

With Docker Sandboxes `sbx` 0.45.0 or later installed and signed in, store
your Mistral API key as the host secret expected by the kit and paste it when
prompted:

    sbx secret set mistral

From the repository root, run Vibe against the current project with:

    sbx run --name mistral-vibe ./mistral-vibe .

The first path is the kit directory; the final `.` is the project directory to
make available in the sandbox. The default Vibe version is set by
`args.version.default` in `mistral-vibe/vibe.yaml` and passed to
`mistral-vibe/vibe.dockerfile` as the `VIBE_VERSION` build argument.

### How to setup Zed for an EdenAI model

On `~/.config/zed/settings.json` add an entry 

```json
    "openai_compatible": {
      "EdenAI": {
        "api_url": "https://api.eu.edenai.run/v3",
        "available_models": [

        ],
      },
    },
```

This is using the [EdenAI EU endpoint](https://www.edenai.co/docs/v3/data-governance/eu-endpoint). Then filter for Europe region in the [model list](https://app.edenai.run/models?regions=eu&q=deepseek).  
Install the config generation skill with `cp -r skills/edenai-zed-config ~/.agents/skills/`, and add to `available_models` the configuration generated in a Zed thread for:

> /edenai-zed-config for the model YOUR_MODEL_ID

### How to publish the aletheia wheel to PyPI

Aletheia's Vibe plugin invokes its hooks with
`uvx --from epinoia-aletheia aletheia <hook>`, so the plugin only works
against a published release: `make publish` builds and uploads the
aletheia wheel to PyPI. It runs the aletheia quality gates first
(`make -C aletheia check test`) and never publishes an untested wheel.

Before publishing:

1. **Bump the version** in `aletheia/pyproject.toml` and in
   `aletheia/src/aletheia_mcp/plugin/plugin.json` (they move together),
   then run `uv lock` in `aletheia/` so the lock file records the new
   version. Every release must be a fresh version — PyPI rejects
   re-uploads.
2. **Build the GUI** if the web UI changed (`make -C aletheia webui`)
   and commit the rebuilt `webui/dist`; the wheel ships the committed
   bundle.
3. **Authenticate to PyPI.** `uv publish` needs either a PyPI API token
   (`UV_PUBLISH_TOKEN=...`, or `uv publish --token ...`) for the
   `epinoia-aletheia` project, or PyPI trusted publishing configured for
   the repository (OIDC from CI; outside CI use the token). The
   distribution is `epinoia-aletheia` because `aletheia` is taken on
   PyPI.

Then, from the repository root:

    make publish

After the upload, verify the plugin resolves the new release:
`uvx --from epinoia-aletheia aletheia --version` in a clean environment
(`uv cache clean epinoia-aletheia` if an old version is cached).

### How to add third-party content or code (verbatim or modified)

Use the `update-third-party-notices` skill
(`.agents/skills/update-third-party-notices/SKILL.md`) whenever third-party
content or code is reused in this repository, verbatim or modified — for
example when the planned custom opencode agent based on a modified ponytail
agent skill is added. The skill runs the full compliance workflow: verify
the upstream license (stop on copyleft), add the `LICENSES/<SPDX-ID>.txt`
text, keep verbatim files byte-identical, add `LICENSE` sidecars and the
`license` frontmatter field for modified derivatives, update
`THIRD-PARTY-NOTICES.md` and `REUSE.toml`, and validate with
`uvx reuse lint`.

## References

- [Mistral Vibe CLI docs](https://docs.mistral.ai/vibe/code/cli/install-setup)
  - [Agents](https://docs.mistral.ai/vibe/code/cli/agents). See also [agents configuration reference](https://docs.mistral.ai/vibe/code/cli/configuration-reference#agent-files)
  - [Built-in tools](https://github.com/mistralai/mistral-vibe#features): it claims a `grep` tool that does not exist on vibe 3.1.0
  - [Permissions](https://docs.mistral.ai/vibe/code/safety-approvals-permissions#tool-permissions)
