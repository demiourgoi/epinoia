# Skill tests

When a skill ships deterministic logic in `scripts/`, that logic needs tests,
and the tests belong to the skill so they travel with it: a skill that is
copied into another project must be reviewable and verifiable on its own.

**Rules for skill tests:**

- **python3 + `unittest`.** The skill scripts are python3, and a python test
  can call them exactly as an agent does. The standard library is enough; no
  pytest dependency.
- **Location.** Tests live under `scripts/tests/`, beside the code they cover.
- **One entry point.** `scripts/tests/test_skill.py` is the file a test runner
  invokes. It holds every case when there are few; otherwise it imports the
  sibling `test_*.py` modules in the same directory, so the entry point remains
  the single command to run.
- **Hermetic.** No network, no model calls, and no live service (Docker daemon,
  database, running container): the tests must pass on any machine that can
  run the skill at all.
- **Exercise the command line.** Run the script as a subprocess with real
  arguments and assert on its exit code, stdout, stderr, and any output files.
  Calling internal functions alone tests a contract the skill does not
  document; the documented contract is the CLI one.
- **Self-contained fixtures.** Commit the files the tests read under
  `scripts/tests/fixtures/` and never read files outside the skill directory:
  an installed skill has no source repository beside it.
- **Cover the failure paths** — bad parameters, missing inputs, a missing external tool — as well as the happy path, because those are what an agent hits when a step goes wrong.

**Running the tests:**

```bash
python3 scripts/tests/test_skill.py
```

The entry point must exit non-zero when any case fails (`unittest.main` does
this by default), so a test target can rely on the exit status.

**Note for repositories that ship skills:** wiring the entry point into a
build or CI target (for example a `make test` that iterates a list of skills)
is a property of that repository, not of the Agent Skills format, so record
that hook in the repository's own conventions.
