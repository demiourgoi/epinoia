# Tests

Test suites for the things in this repository. Run them all with:

```bash
make test          # Python quality gates + all suites
tests/run.sh       # suites only
```

`make test` also runs the Python quality gates for the skill scripts:
`uvx ruff check`, `uvx ruff format --check`, and `uvx mypy` over
the skills' `scripts/` directories (`skills/autonomous-pdd/scripts`,
`skills/autonomous-pdd-spec-kit/scripts`, `skills/lint-markdown/scripts`; the
`uvx` tools download on a cold cache;
their caches live under the gitignored `.local/`). `make format` applies
ruff's formatter. The test suites themselves stay hermetic.

## Layout

- `run.sh` — entry point that discovers and runs every suite in this tree
- `lib.sh` — shared assertion helpers (`assert_grep`, `assert_rc`, `finish`, ...)
- `skills/<skill>/` — suites for one skill, with a local `lib.sh` fixture

A suite is any `test-*.sh` file anywhere under `tests/`. It sources the
assertion helpers (usually through its local `lib.sh`), runs checks with the
`assert_*` helpers, and ends with `finish`, which prints a per-suite summary
and makes the suite exit non-zero on any failure.

Suites whose basename starts with `test-e2e` are live end-to-end tests:
they run real `opencode` sessions, need authentication, and spend model
tokens. They are skipped by default and only run with `--e2e`:

```bash
test-e2e
make test-e2e # or: tests/run.sh --e2e (hermetic + e2e)
tests/run.sh --e2e-only   # just the e2e suites
```

The e2e suites are cheap smoke tests (tiny prompts, cheapest model). Full
reviews are deliberately not automated — a real review spends serious
reasoning money; the full `run-review.sh` execution path is covered
hermetically by a stubbed-opencode test, and a real review can be exercised
by running the skill itself. The e2e model defaults to
`mistral/zai-glm-5-3-flash` and can be overridden with the `E2E_MODEL` and
`E2E_REASONING_EFFORT` environment variables, for example:

```bash
E2E_MODEL=mistral/zai-glm-5-3 E2E_REASONING_EFFORT=max tests/run.sh --e2e-only
```

The `autonomous-pdd` e2e suite is heavier: it builds the image and runs a
real PDD Manager session in a container, so it needs Docker and a mode-600
`~/.mistral_key` (the launcher reads the raw key from there) and spends model
tokens for the whole session. Its wall-clock bound defaults to 3600 seconds
and can be set with `E2E_TIMEOUT_SECS`; the container is kept for inspection
by default (`E2E_KEEP_CONTAINER=0` removes it). It fails loudly when a
prerequisite is missing.

## Conventions

- Hermetic suites must not touch the network, spend tokens, or modify
  anything outside the test workspace.
- Suites rebuild their own fixture repositories (see the per-suite
  `setup_repo`) inside the repository's gitignored `.local/` and leave them
  there for inspection after a run.
- When adding a new suite, only the `test-*.sh` file name convention is
  required; `run.sh` picks it up automatically.
