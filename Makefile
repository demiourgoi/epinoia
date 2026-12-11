.DEFAULT_GOAL := help
.PHONY: help install test test-e2e lint format typecheck skill-tests publish

# Directory of this Makefile, so install sources resolve no matter how make
# is invoked (-C or -f).
REPO_DIR := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))

# Default install destination: the caller's directory. make imports PWD from
# the environment and does not rewrite it when -C changes directory, so
# `cd project && make -C this-repo install` installs into project.
TARGET_DIR ?= $(PWD)

# The distributable skills the install target copies into
# TARGET_DIR/.agents/skills/. Every listed directory must exist under
# skills/, so a rename or a missing skill fails the install with an explicit
# error instead of shipping a partial set. Adding a skill means adding it here.
SKILLS := autonomous-pdd autonomous-pdd-session-metrics codebase-summary \
	edenai-zed-config lint-markdown mistral-vibe-cli pdd ponytail ponytail-review \
	ponytail-review-pdd spec-kit-sdd

# Python scripts covered by the quality gates.
PYTHON_SCRIPTS := skills/autonomous-pdd/scripts skills/lint-markdown/scripts

# Skill test entry points run by `make test`. Each skill ships its tests
# beside the code it covers (scripts/tests/test_skill.py); this list is the
# contract that keeps them from being written and never run.
SKILL_TEST_ENTRYPOINTS := skills/autonomous-pdd-session-metrics/scripts/tests/test_skill.py

help: ## Show the available targets
	@echo "Available targets:"
	@grep -E '^[a-zA-Z0-9_-]+:.*?## .*$$' $(MAKEFILE_LIST) \
		| awk 'BEGIN {FS = ":.*?## "}; {printf "  make %-10s %s\n", $$1, $$2}'

# Copy the distributable skills into TARGET_DIR/.agents/skills/ (where Zed
# discovers project skills). The opencode agent plus its config goes to the git
# root of TARGET_DIR, or to TARGET_DIR itself when it is not inside a git
# repository: opencode discovers .opencode directories from its working
# directory up to the filesystem root, and the review script runs opencode at
# the repository root, so those files must live there to be found. The vibe
# agent plus its config goes to TARGET_DIR itself: vibe runs from the project
# directory and loads the closest .vibe/ walking up from it. Existing files are
# overwritten; other files in the target are left untouched.
install: ## Install skills + opencode/vibe agent config (opencode files go to the target's git root)
	@if [ -z "$(TARGET_DIR)" ]; then \
		echo "Error: could not determine TARGET_DIR (PWD is unset or empty); pass it explicitly, for example: make install TARGET_DIR=../my-project" >&2; \
		exit 2; \
	fi; \
	if [ ! -d "$(TARGET_DIR)" ]; then \
		echo "Error: target directory does not exist: $(TARGET_DIR)" >&2; \
		exit 2; \
	fi; \
	AGENT_DIR="$$(git -C "$(TARGET_DIR)" rev-parse --show-toplevel 2>/dev/null || printf '%s' "$(TARGET_DIR)")"; \
	if [ "$$(cd "$$AGENT_DIR" && pwd -P)" = "$$(cd "$(REPO_DIR)" && pwd -P)" ]; then \
		echo "Error: TARGET_DIR is this repository (or resolves to it); choose the project to install into" >&2; \
		exit 2; \
	fi; \
	for SKILL in $(SKILLS); do \
		if [ ! -d "$(REPO_DIR)/skills/$$SKILL" ]; then \
			echo "Error: listed skill directory not found: skills/$$SKILL" >&2; \
			exit 2; \
		fi; \
	done; \
	mkdir -p "$(TARGET_DIR)/.agents/skills"; \
	for SKILL in $(SKILLS); do \
		cp -R "$(REPO_DIR)/skills/$$SKILL" "$(TARGET_DIR)/.agents/skills/"; \
	done; \
	mkdir -p "$$AGENT_DIR/.opencode"; \
	cp -R "$(REPO_DIR)/.opencode/." "$$AGENT_DIR/.opencode/"; \
	mkdir -p "$(TARGET_DIR)/.vibe"; \
	cp -R "$(REPO_DIR)/.vibe/." "$(TARGET_DIR)/.vibe/"; \
	echo "Installed skills:         $(SKILLS)"; \
	echo "Installed skills into:    $(TARGET_DIR)/.agents/skills"; \
	echo "Installed opencode agent: $$AGENT_DIR/.opencode"; \
	echo "Installed vibe agent:     $(TARGET_DIR)/.vibe"

# Python quality gates for the skill scripts. uvx fetches the tools on a cold
# cache (network on first run); caches live under the gitignored .local/ tree.
lint: ## Check the Python scripts with ruff (linter and formatter)
	@mkdir -p .local
	uvx ruff check --cache-dir .local/ruff-cache $(PYTHON_SCRIPTS)
	uvx ruff format --check --cache-dir .local/ruff-cache $(PYTHON_SCRIPTS)

format: ## Format the Python scripts with ruff
	@mkdir -p .local
	uvx ruff format --cache-dir .local/ruff-cache $(PYTHON_SCRIPTS)

typecheck: ## Type-check the Python scripts with mypy
	@mkdir -p .local
	MYPYPATH=$(subst $(eval) ,:,$(PYTHON_SCRIPTS)) uvx mypy --python-version 3.11 --cache-dir .local/mypy-cache $(PYTHON_SCRIPTS)

# Skill tests, then the Python gates and the hermetic shell suite (no model
# calls; the uvx tools download on a cold cache).
skill-tests: ## Run the Python tests of every skill (hermetic)
	@for entry in $(SKILL_TEST_ENTRYPOINTS); do \
		echo "== $$entry"; \
		python3 "$$entry" || exit 1; \
	done

test: skill-tests lint typecheck ## Run the skill tests, Python gates and hermetic suite
	tests/run.sh

# The same gates plus the live opencode smoke tests: tiny prompts on the
# cheapest model, but they need opencode authentication and spend a few
# cents. Override the model with the E2E_MODEL and E2E_REASONING_EFFORT
# environment variables (see tests/README.md).
test-e2e: lint typecheck ## Run the Python gates plus the live smoke tests
	tests/run.sh --e2e

# Build and upload the aletheia wheel to PyPI (see DEVELOPER_GUIDE.md for
# the version bump and the credentials/trusted-publishing prerequisites).
# Runs the aletheia quality gates first: never publish an untested wheel.
publish: ## Build and upload the aletheia wheel to PyPI
	$(MAKE) -C aletheia check test
	cd aletheia && uv build && uv publish
