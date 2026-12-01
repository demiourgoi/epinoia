# Reproducible image for unattended Prompt-Driven Development runs (R5).
#
# Build context: the repository's skills/ directory, so the base skills,
# lint-markdown, and this skill's baked scripts are reachable:
#   docker build -f skills/autonomous-pdd/assets/Dockerfile \
#       -t autonomous-pdd:v0.1.0 -t autonomous-pdd:latest skills/
# scripts/build_image.py passes exactly these arguments.
#
# Tool order: base packages, the fixed unprivileged user, the per-user
# installers (uv, sdkman, nvm + LTS Node, opencode), the baked skills and
# scripts, then the Vibe pin. The Vibe install stays the last install layer:
# bumping VIBE_VERSION then rebuilds only it and the versions stamp, reusing
# every cached layer below.

FROM debian:bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive \
    LANG=C.UTF-8 \
    LC_ALL=C.UTF-8

# python3 runs the baked entrypoint; the rest are harness and skill
# prerequisites (ripgrep backs the agents' search workaround).
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        bash \
        ca-certificates \
        curl \
        git \
        libatomic1 \
        procps \
        python3 \
        ripgrep \
        unzip \
        zip \
    && rm -rf /var/lib/apt/lists/*

# Fixed unprivileged user: the harness state is home-directory based and the
# unattended session must never run as root.
RUN useradd --create-home --home-dir /home/agent --shell /bin/bash agent \
    && mkdir -p /opt/skills /workspace \
    && touch /opt/harness-versions.txt \
    && chown agent:agent /opt/harness-versions.txt /workspace

ENV HOME=/home/agent \
    PATH=/home/agent/.local/bin:/home/agent/.opencode/bin:$PATH
USER agent

# uv first: it installs the pinned Vibe CLI in the last install layer.
RUN curl -LsSf https://astral.sh/uv/install.sh | sh

# sdkman and nvm install per user under $HOME. Node tracks the LTS line and
# is frozen per image; only Vibe is pinned by an ARG.
RUN curl -s "https://get.sdkman.io" | bash
RUN curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.41.0/install.sh | bash \
    && bash -c 'source /home/agent/.nvm/nvm.sh && nvm install --lts && nvm alias default "lts/*"'

# npx (and node/npm) must be callable without sourcing nvm.sh first: agents
# run `npx` directly through the bash tool, and the PATH above does not include
# the nvm bin directory. Point the three names at nvm's shims, which resolve
# the default alias, and fail the build if any is missing. The lint-markdown
# skill depends on this.
RUN bash -c 'set -e; source /home/agent/.nvm/nvm.sh; nvm alias default "lts/*" >/dev/null; NVM_BIN="$(nvm which default | xargs dirname)"; mkdir -p /home/agent/.local/bin; for t in node npm npx; do ln -sf "$NVM_BIN/$t" "/home/agent/.local/bin/$t"; done; command -v npx >/dev/null; npx --version'

RUN curl -fsSL https://opencode.ai/install | bash

# The base skills, read-only; the repo's PDD review-loop skill is
# deliberately absent. lint-markdown is baked because pdd and
# codebase-summary require it. verdict.py is the approval parser the Manager
# runs; run_manager.py is the ENTRYPOINT.
COPY pdd /opt/skills/pdd
COPY ponytail-review /opt/skills/ponytail-review
COPY codebase-summary /opt/skills/codebase-summary
COPY lint-markdown /opt/skills/lint-markdown
COPY autonomous-pdd/scripts/verdict.py /opt/skills/verdict.py
COPY autonomous-pdd/scripts/run_manager.py /opt/skills/run_manager.py

# The only pinned tool. Install-last keeps a VIBE_VERSION bump cheap.
ARG VIBE_VERSION=3.1.5
RUN uv tool install --python 3.14 mistral-vibe==${VIBE_VERSION}

# Validates the pin and records the frozen tool versions for post-mortems.
RUN bash -c 'set -e; source /home/agent/.nvm/nvm.sh; nvm use --lts >/dev/null; { vibe --version; opencode --version; node --version; npx --version; } > /opt/harness-versions.txt'

WORKDIR /workspace

ENTRYPOINT ["python3", "/opt/skills/run_manager.py"]
