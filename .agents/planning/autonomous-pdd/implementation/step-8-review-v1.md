What this change does: Step 8 — the live end-to-end suite
(`tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh`, discovered
only with `--e2e`) plus the final validation pass. The suite builds the
real image, runs the real SOP scripts against a tiny fixture repo with
review budgets 1/1/1 and two read-only reference mounts, launches the
real Manager container, and asserts the entrypoint session, the PDD
artifact tree, every R9 commit message, `verdict.py`'s decisions, and
the run export. The implementation notes state honestly that the live
run has not happened yet: `MISTRAL_API_KEY` is unset in this
environment, so Step 8 remains open.

## Design compliance (checked against the Testing Strategy and the plan)

- **Discovery and loud prerequisites**: `tests/run.sh` gates
  `test-e2e*` behind `--e2e` (verified in the runner), and the suite
  fails loudly — I ran it in this keyless environment: exit 1 with the
  extensions-page → Advanced pointer, and **no Docker side effects**
  (the tool and daemon checks run first; the key check stops everything
  before the build). No silent skip, exactly as the plan demands.
- **The full SOP, for real**: the suite runs `create_project.py`,
  `scaffold_pdd.py` plus the host commit (mirroring SKILL.md's
  `add -A` + `add -f` pattern), `gen_container_config.py` at 1/1/1
  budgets, and `launch_container.py`, asserting each intermediate
  result (checkout path, commit message, mode-600 `env.txt`, both
  `/ro/*` paths, the report).
- **The two carried "Not checked" items are closed by design**: the
  entrypoint flag smoke checks assert the session started from
  `--prompt-file` + `--agent` with no CLI parse errors in the logs, and
  the multi-`--add-dir` composition is checked three ways — the
  entrypoint banner (`2 read-only dirs`), the container's
  `PDD_RO_PATHS` env, and both mounts. The reviewer artifacts appearing
  also exercises the real Vibe allow/glob engine (the reviewer wrote
  its files through the real `write_file` allowlist).
- **The R9 grammar** is asserted commit by commit: project setup,
  design, design review round 1, implementation plan, implementation
  step 1, code review step 1 round 1, final review round 1, summary
  update — consistent with 1/1/1 budgets (exactly one review round per
  loop).
- **The verdict flow** is asserted for real: every `*review-v*.md`
  (rebuttals excluded) is parsed by `verdict.py`, and at least one must
  ship. The run export must exist, be valid JSON, and record the Vibe
  version.
- **Secret hygiene**: the container env dump is filtered to `PDD_*`
  before touching disk (the key never lands in the dump), `env.txt` is
  removed on exit, and the container is removed unless
  `E2E_KEEP_CONTAINER=1`. The wall-clock bound (`E2E_TIMEOUT_SECS`,
  default 3600) prevents an unbounded hang.
- **Wiring**: registered in `tests/README.md` (with the tunables) and
  REUSE-annotated; reuses the hermetic suite's `lib.sh` helpers as the
  plan asks.

## Findings

**Must fix:** none.

**Should fix:**

1. **The "Manager session exits 0" assertion does not check the
   session's exit code** (`tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh:L171-172`)
   - **What this is:** The suite waits with
     `timeout "$E2E_TIMEOUT_SECS" docker wait "$E2E_NAME"` and asserts
     `RC` is 0.
   - **Problem:** `docker wait` **prints the container's exit code on
     stdout and itself exits 0 regardless**. Probed: a container ending
     in `exit 3` yields `docker wait` stdout `3`, exit status 0. So
     the assertion only proves the wait succeeded — a Manager that dies
     with exit 2 or 3 (API failure, limit reached — precisely the
     failure modes the design's error table names) passes this line.
     The actual exit code lands in `$OUT_FILE` and is never checked.
     The later artifact assertions would probably catch a dead
     session, but the line that claims to assert the exit code does
     not.
   - **Fix:** One assertion after the wait:
     `assert_out_is "0" "the Manager session exits 0"` (stdout holds
     the container's exit code), keeping the existing `assert_rc 0`
     for the wait/timeout command itself. This must land **before**
     the live run — that run is the evidence that closes Step 8, and a
     vacuous assertion weakens exactly that evidence.
   - **If we skip it:** The live run can pass with a session that
     crashed after writing some artifacts, and the suite reports it as
     a clean exit.

**Nice to have:** none.

## The step's own open condition

The notes are explicit: the live run has not been executed
(`MISTRAL_API_KEY` unset here), and "Step 8 therefore remains open
until the live run passes and the final review completes." My review
confirms the honest state: the suite is built and its guard verified,
but the deliverable — `tests/run.sh --e2e-only` passing against the
built image — has not been demonstrated. The remaining action is the
supervised live run: `MISTRAL_API_KEY=… make test-e2e` (or
`tests/run.sh --e2e-only`), after fixing finding 1.

## Verification

- Ran the suite's prerequisite guard myself: exit 1 with the key-page
  pointer, no Docker side effects — matching the notes' claim.
- Probed `docker wait`'s exit-code semantics (finding 1) against a
  real container.
- Verified `tests/run.sh` gates the suite behind `--e2e`.
- The hermetic gates were verified in the Step 7 rounds (719/719,
  validator 0/0, `test-install.sh` 54/54, gates clean) and are
  unchanged by this commit.
- `make test` (full, five suites), the `make install` smoke, and
  `uvx reuse lint` (239 files) are reported green in the notes; not
  re-run in this review.

Verdict: fix 1 first.
Not checked: the live end-to-end run — `MISTRAL_API_KEY` is unset in
this environment; run it supervised after the fix, and close Step 8 on
its passing result together with this review round.
