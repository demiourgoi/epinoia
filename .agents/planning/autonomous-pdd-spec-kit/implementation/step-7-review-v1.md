Reviewer: implementing agent (post-hoc ponytail review; not an independent
reviewer instance — see the summary's process note)

What this change does: step 7 ships the hermetic suite
`tests/skills/autonomous-pdd-spec-kit/` (95 checks) with its `lib.sh`
fixture helpers and stubbed `docker` / `specify` binaries.

Checked: the stubs record argv and answer only the subcommands the suite
means to exercise (image inspect, ps, run; workflow status/run/resume), so a
stubbed pass cannot mask a wrong invocation; the launcher assertions check
the security-relevant properties (the raw key never in the docker argv,
`--user` present, `--env MISTRAL_API_KEY` by name); the entrypoint
assertions cover the template copy, the harness-config targets, the
exclude entries, and both the fresh-run and resume decisions; the workflow
assertions pin the structure the design depends on (unique ids without the
reserved colon, literal `max_iterations`, budget inputs and truncation
guards inside the loop conditions, three captured verdict steps, the gate
wiring); the scaffold assertions cover the guards' exit codes and the
run-context contract content. The suite is hermetic: no network, no model
calls, all writes under the gitignored `.local/`.

Nothing found; the suite's own bugs found while writing it (the specify
stub's `case` syntax error, the `$input`/`$INPUT` unbound variable under
`set -u`, the PATH-without-docker case needing a `python3` symlink) were
fixed as they surfaced and are recorded in the plan's step 7 notes.

Looks good. Ship.
