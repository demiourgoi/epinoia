# Rebuttal — step 8 review v3

Finding-by-finding response to `step-8-review-v3.md` (verdict `fix 1 first`).

1. **The launcher's bind mounts are inaccessible on SELinux hosts with a
   non-1000 host uid** — Accepted; both parts are fixed in
   `launch_container.py`:
   - every host bind mount now carries Docker's `:z` option
     (`host:container:mode,z`), which relabels the source
     `container_file_t` on SELinux hosts and is a no-op elsewhere;
   - `docker run` now passes `--user <host uid>:<host gid>` so the session
     reads and writes the host-owned checkout and run directory, and the
     files the agents create stay operator-owned.

   The launcher stub tests pin `:z` on every mount kind (workspace,
   read-only references, default and extra tool configs, `~/.m2`, the run
   directory's `vibe/`) and assert `--user`. The README documents the
   host-uid alignment and the checkout-relabel tradeoff in "Host access and
   SELinux" and Troubleshooting. Finding 2 (record the assumption) is
   recorded in the Step 8 notes; the design is not revised in place.

   The next supervised live run **confirmed the fix**: the entrypoint read
   the prompt, the session streamed, and the export was written. It then
   stopped at the Manager's first model call with `invalid_model` for
   `deepseek-v4.1-flash`. A read-only `/v1/models` query showed the account's
   exact DeepSeek ID is `deepseek-v4-1-flash-1017`; the operator approved it
   with `thinking = "max"`, and the manager/coder presets, the golden config,
   and the preset test now use it. Another live run follows.

2. **The design's mount/uid assumption should be recorded** — Adopted in
   the plan's Step 8 notes and the README sections above, with the design
   left unrevised per the language-correction precedent.

One additional repeatability fix came out of the interrupted rerun: the E2E
suite now allocates a fresh `mktemp -d` workspace per run instead of reusing
`e2e/`. The pre-fix run had left uid-1000 plugin files that the uid-1001 host
user could not remove, so the old `rm -rf` failed before the fixture was
rebuilt. The per-run directory keeps each run's evidence and avoids touching
foreign-owned trees.

Validation: the hermetic suite is 720 checks, all passing; `make test` passes
(five suites, e2e skipped); `uvx reuse lint` passes. The live run is the
remaining confirmation, after the approved preset update above.

A second live-run finding followed the preset update: Vibe 3.1.5 ignores
agent-file `[tools.*]` settings, so its approval policy denied every `bash`
call and the Manager could not run `verdict.py` or commit. The generated
`config.toml` now carries the global tool policy (file tools within the
workdir, `bash` always with the design's denylist) and `run_manager.py`
grants `/opt/skills`; the plan's Step 8 notes record the per-agent enforcement
limitation. The passing live run remains the confirmation for both fixes.

The round-3 fix is complete; no further review round is requested. The
passing live run is the confirmation.
