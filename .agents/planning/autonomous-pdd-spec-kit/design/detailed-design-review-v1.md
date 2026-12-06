Reviewer: implementing agent (post-hoc ponytail review; not an independent
reviewer instance — see the summary's process note)

What this change does: it designs the `autonomous-pdd-spec-kit` skill, a port
of `autonomous-pdd` whose in-container Manager session is replaced by a
spec-kit workflow. The design covers the workflow's step graph, the loop
and verdict mechanics, the image layering, the entrypoint, and the host
scripts.

## Must fix

1. **The image build fails on the template directory**
   (`assets/Dockerfile`)
   - **What this is:** the recipe creates `/opt/specify-template` and then
     runs the `specify` steps that write into it.
   - **Problem:** the base image sets `USER agent` before these layers, and
     `/opt` is root-owned, so `mkdir -p /opt/specify-template` fails with
     permission denied and the whole build stops. The design never says
     which user runs the build-time steps.
   - **Fix:** create and chown the template directory as root, then switch
     back to the agent user before the `specify` commands. No other change.
   - **If we skip it:** `docker build` fails on a clean machine; the skill
     has never actually built.

2. **The entrypoint destroys the integration's opencode config**
   (`scripts/run_workflow.py`)
   - **What this is:** `write_harness_configs` copies the baked
     `opencode.json` over the one `specify init` wrote into the checkout.
   - **Problem:** the init-written file carries the integration's own keys
     (the events plugin wiring); replacing it drops them. A future spec-kit
     version that relies on its run-time config would break silently.
   - **Fix:** merge the baked `permission` and `provider` keys over the
     existing file instead of replacing it.
   - **If we skip it:** the skill works today only because nothing reads the
     dropped keys yet; the breakage appears later, far from its cause.

3. **A mid-line mention stops the git exclude entries being appended**
   (`scripts/run_workflow.py`)
   - **What this is:** the idempotence check for `.git/info/exclude` tests
     whether `\n<path>\n` appears anywhere in the file.
   - **Problem:** if the file contains `# keep .specify/ local` (a comment,
     or any line with trailing text), the exact entry `.specify/` is not
     found, so every container start appends the three entries again and the
     file grows without bound.
   - **Fix:** compare stripped lines for exact membership.
   - **If we skip it:** a checkout with a commented exclude file accumulates
     duplicate entries on every resume; harmless until someone reads it.

4. **A missing `specify` binary crashes with a traceback instead of an
   error** (`scripts/run_workflow.py`)
   - **What this is:** the entrypoint calls `specify workflow status` before
     checking anything about the binary.
   - **Problem:** on a broken image, `subprocess.run` raises
     `FileNotFoundError` and the container log shows a Python traceback
     instead of the skill's exit-3 contract.
   - **Fix:** check `shutil.which("specify")` up front and fail with the
     documented message.
   - **If we skip it:** the failure is still a failure, but the operator
     debugs Python instead of rebuilding the image.

## Should fix

5. **A quoted verdict in prose can read as a ship**
   (`workflow/workflow.yml`, `personas/reviewer.md`)
   - **What this is:** the loops branch on `contains('VERDICT: READY')`
     over the whole captured reply, not just its last line.
   - **Problem:** the reviewer is told to end with `VERDICT: READY` or
     `VERDICT: BLOCKED`, but nothing stops the string appearing earlier in
     the reply (for example, quoting the contract back). A BLOCKED review
     whose prose contains the READY token exits the loop as if approved.
     The same holds for `DONE` in the implementation loop, which could end
     the phase with steps left unchecked.
   - **Fix:** make the prompts and the persona require the token to appear
     exactly once, as the final line. The expression language cannot
     anchor to a line, so the prompt is the enforceable place.
   - **If we skip it:** one talkative reviewer can ship unreviewed code in a
     run that is by design unattended.

6. **The scaffold duplicates the container checkout path**
   (`scripts/scaffold_pdd.py`)
   - **What this is:** `render_run_context` receives a project dir built
     from a hardcoded `/workspace` literal; `run_config.py` already owns
     that constant.
   - **Problem:** two sources for one path; if the container path ever
     changes, the run context silently keeps the old one.
   - **Fix:** import `CONTAINER_CHECKOUT` from `run_config`, and drop the
     unused `CONTAINER_SKILLS` constant while there.
   - **If we skip it:** a future path change breaks every step prompt's
     artifact paths.

7. **Function-local imports for stdlib modules**
   (`scripts/setup.py`, `scripts/gen_container_config.py`)
   - **What this is:** `shlex` is imported inside a helper in `setup.py`,
     and `shutil` inside `remove_stale_entries`.
   - **Problem:** nothing needs the laziness; the local import hides the
     dependency and cost a wrapper function.
   - **Fix:** move both to module level and delete the wrapper.
   - **If we skip it:** the code works; the reading tax stays.

## Nice to have

8. **A relative sibling path in the SKILL.md example**
   (`SKILL.md`)
   - **What this is:** Example 1 invokes
     `.agents/skills/autonomous-pdd/scripts/create_project.py` while the
     step text defines `{autonomous_pdd_skill_dir}`.
   - **Problem:** the example only works when the skills tree happens to be
     at that path; the step's placeholder is the documented form.
   - **Fix:** use the placeholder in the example.
   - **If we skip it:** a copied example fails anywhere but the default
     install.

Verdict: fix 1, 2, 3, 4 and 5 first.
Lean: -14 lines possible.
Not checked: a live image build and an unattended run (no Docker daemon or
Mistral key in the review environment).
