What this change does: the context for this round is the supervised live
run itself — `make test-e2e` failed (1 of 7 suites: the autonomous-pdd
e2e). The Manager container started, printed its entrypoint banner, and
died before the first message: Vibe could not read the prompt file, and
then could not write the run export. The suite kept the evidence
(`container.log`, mounts, env dump, the checkout) and every claim below
was reproduced with the built image against that evidence.

## Diagnosis

The failure is a stack of **two independent access problems** between
the host and the container, both verified by probe:

1. **SELinux labels.** This host runs SELinux (in `docker info`'s
   Security Options), and everything under the operator's home — the
   checkout, the run directory, the reference mounts — is labeled
   `user_home_t`. Container processes run under `container_t`, which is
   denied access to that label: even **root inside the container** gets
   `Permission denied` reading the mounted `manager-prompt.md`, and a
   plain `/workspace` read is denied the same way. The banner still
   printed because `chdir` needs only search, which is why the session
   got as far as the prompt before dying.
2. **uid mismatch.** The host user is uid **1001**; the image's baked
   `agent` user is uid **1000**. With the label problem removed
   (mounting with `:z`), reads succeed but writes still fail: the
   mounted `vibe/` home and the checkout are `755`/`644` owned by
   `1001:1001`, so uid 1000 has no write bit anywhere it must write —
   the session cannot write logs, trusted-folder state, or
   `export.json`, and the Manager could never `git commit` in
   `/workspace`.

Both problems are the launcher's mount/uid contract, not the suite's:
the E2E run did exactly what it was built for — the first live run
caught what eight hermetic rounds could not.

## Findings

**Must fix:**

1. **The launcher's bind mounts are inaccessible on SELinux hosts with
   a non-1000 host uid** (`skills/autonomous-pdd/scripts/launch_container.py`,
   `build_mounts`/`docker_args`)
   - **What this is:** The launcher mounts the workspace, the run
     directory's `vibe/`, the read-only references, and the tool
     configs with plain `-v host:container:rw/:ro`, and lets the
     image's `USER agent` (uid 1000) run the session.
   - **Problem:** On this host (SELinux enforcing, host uid 1001) the
     session dies at its first file access — reproduced end to end:
     the prompt read, a `/workspace` read, and the export write all
     return `EACCES`; root inside the container is denied too, which
     is the SELinux signature, and after relabeling, the write paths
     are still denied by the uid mismatch. Beyond the crash, the
     current design has a second defect on any host whose uid is not
     1000: every file the agents write into the live-mounted checkout
     would be owned by uid 1000 on the host, leaving the operator
     unable to modify their own project files without sudo.
   - **Fix (both parts probe-verified against the built image):**
     a. Add `:z` to every host bind mount so Docker relabels the
        content `container_file_t` — verified: prompt and workspace
        reads succeed, the host user keeps full access
        (`unconfined_u` dominates), and `:z` is a no-op on daemons
        without SELinux. (Detecting SELinux and applying `:z` only
        then also works; unconditional is simpler, but relabeling the
        checkout tree mutates host labels — the standard devcontainer
        tradeoff, worth one line in the README either way.)
     b. Launch with `--user $(id -u):$(id -g)`, aligning the session
        with the host user — verified as uid 1001 with `:z` mounts:
        workspace read **and write**, prompt read, and export write
        all succeed, the baked tools stay readable and executable
        (they are 755/644 owned by 1000), and files the agents write
        land owned by the operator. The git identity is unaffected
        (`GIT_AUTHOR_*`/`GIT_COMMITTER_*` are env vars).
     Update the launcher stub tests for the new argv, then re-run the
     live E2E suite — it is the only arbiter for this class of bug.
   - **If we skip it:** The skill does not work on this class of host
     at all (SELinux + non-1000 uid), which includes the repository's
     own development machine.

**Should fix:**

2. **The design's mount/uid assumption should be recorded**
   (`.agents/planning/autonomous-pdd/design/detailed-design.md` R5,
   plan Step 8 notes)
   - **What this is:** R5 specifies the mounts and the fixed `agent`
     user but never states the uid/label alignment assumptions.
   - **Problem:** The gap was invisible precisely because the
     assumption was implicit; the next harness or host variation would
     hit it again.
   - **Fix:** A short note in the plan's Step 8 record (the design is
     not revised in place, per the language-correction precedent):
     the session runs as the invoking host uid, and mounts are
     relabeled with `:z` on SELinux hosts, with the checkout-relabel
     side effect documented in the README's troubleshooting.
   - **If we skip it:** The fix looks arbitrary to the next reader.

## Verification

- Reproduced every claim against the built image with the kept e2e
  evidence: the raw failure (`docker logs`), `ls -Z` showing
  `user_home_t`, the uid-0 and uid-1000 read denials, the `:z`-relabel
  reads succeeding with the host still reading, the residual write
  denial for uid 1000, and the full success matrix for `--user 1001`
  with `:z` (workspace read/write, prompt read, export write).
- The suite's own artifacts were used as-is: `container.log`,
  `container-mounts.txt`, `container-env.txt`, `commits.txt`.
- The hermetic suites are unaffected by this diagnosis (the failure is
  in the launcher's argv, which the hermetic launcher tests currently
  pin — they will need the new flags).

Verdict: fix 1 first, then re-run the live suite.
Not checked: the full Manager session after the fix — the probes prove
file access, not the session; only `MISTRAL_API_KEY=… make test-e2e`
can close Step 8. Note this is the third and final round of the step 8
review target's budget; the launcher fix lands under it, and its
confirmation is the passing live run.
