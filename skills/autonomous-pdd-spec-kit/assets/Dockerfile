# Reproducible image for unattended spec-kit-driven PDD runs.
#
# Build context: the repository's skills/ directory (same as the base
# image's), so this skill's baked files and the sibling autonomous-pdd tree
# are reachable:
#   docker build -f skills/autonomous-pdd-spec-kit/assets/Dockerfile \
#       -t autonomous-pdd-spec-kit:v0.1.0 \
#       -t autonomous-pdd-spec-kit:latest skills/
# scripts/build_image.py passes exactly these arguments.
#
# Layer order: the pinned specify CLI, the baked workflow/personas/entrypoint,
# then the spec-kit template project (specify init + integrations + workflow
# install), then the versions stamp. Everything network-bound happens here,
# at build time; the run itself needs only the model API.

FROM autonomous-pdd:latest

ENV DEBIAN_FRONTEND=noninteractive \
    LANG=C.UTF-8 \
    LC_ALL=C.UTF-8

# The only pinned tool in this layer. Install-last keeps a
# SPECIFY_CLI_VERSION bump cheap.
ARG SPECIFY_CLI_VERSION=0.15.1
RUN uv tool install specify-cli==${SPECIFY_CLI_VERSION}

# The baked workflow package, personas, entrypoint, and harness configs.
# The base image already provides /opt/skills (pdd, ponytail-review,
# codebase-summary, lint-markdown), uv, Vibe, opencode, and Node/npx.
COPY autonomous-pdd-spec-kit/workflow /opt/workflow
COPY autonomous-pdd-spec-kit/personas /opt/skills/autonomous-pdd-spec-kit/personas
COPY autonomous-pdd-spec-kit/scripts/run_workflow.py /opt/skills/run_workflow.py
COPY autonomous-pdd-spec-kit/assets/vibe-config.toml /opt/harness/vibe-config.toml
COPY autonomous-pdd-spec-kit/assets/opencode.json /opt/harness/opencode.json

# The template spec-kit project: initialized at build time so the run needs
# no catalogs and no network. Vibe is the default integration (coder and
# architect steps); opencode is multi-installed for the reviewer steps, with
# the ignore-file fix so its glob tool sees `.specify/**`. The workflow is
# installed from the baked package, never from a catalog. The integration and
# workflow commands act on the current project, so each RUN cds into the
# template first. /opt is root-owned in the base image, so the template
# directory is created as root and handed to the unprivileged agent user
# before the agent-owned specify steps run.
USER root
RUN mkdir -p /opt/specify-template && chown agent:agent /opt/specify-template
USER agent
RUN specify init /opt/specify-template --integration vibe
RUN cd /opt/specify-template \
      && specify integration install opencode \
      --integration-options="--configure-ignore-file"
RUN cd /opt/specify-template \
      && specify workflow add /opt/workflow --dev

# Validates the pins and records the frozen tool versions for post-mortems.
RUN { specify --version; vibe --version; opencode --version; } \
      >> /opt/harness-versions.txt

WORKDIR /workspace

ENTRYPOINT ["python3", "/opt/skills/run_workflow.py"]
