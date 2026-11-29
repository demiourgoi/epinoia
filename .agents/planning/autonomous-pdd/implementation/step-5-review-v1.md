What this change does: Step 5 — `scripts/launch_container.py`, which
verifies the image, derives a Docker-safe container name from the branch,
starts the container detached with the R5 mounts and the R6 env vars, and
prints the operator report with the publish commands. The R6
run-directory/mount/env mapping was extracted into a shared
`run_config.py` imported by both the Step 4 generator and the launcher, so
the printed env table and the `docker run` invocation cannot drift. The
suite grew to 559 checks around a stubbed `docker` that records argv.

## Design compliance (checked against R5, R3 step 4, the error table)

- **Image check**: `docker image inspect autonomous-pdd:latest`, exit 3
  with the absolute `python3 …/scripts/setup.py` command — tested, and
  tested to run before anything else.
- **Container name**: invalid characters become `-` (`feature+login`
  launches as `feature-login`), and the branch parameter itself is never
  modified — the report still pushes `feature+login`. Docker's
  two-character and alphanumeric-start rules are handled with a `pdd-`
  prefix (`a` → `pdd-a`); taken names suffix `-1`, `-2` from
  `docker ps -a`. All tested.
- **Mounts** (R5): workspace rw at `/workspace`; read-only references at
  `/ro/{basename}` with the generator's own `_2`/`_3` mapping (shared
  module — no drift possible); `~/.npmrc`, `~/.gitconfig`, `~/.cargo`,
  `~/.gradle` ro, silently skipped when missing; `tools_mount_paths` ro
  with the recorded home-relative mapping, missing entries skipped; `~/.m2`
  rw when present (the skip-when-missing deviation is recorded and avoids
  Docker creating a root-owned host directory — correct); the run
  directory's `vibe/` rw at `/home/agent/.vibe`. The argv for every flag
  is asserted against the stub log.
- **Env**: `--env-file` for `MISTRAL_API_KEY` (unset → exit 3 before
  `docker run`, tested); `-e` the R6 vars from `run_config.run_env` —
  the empty `PDD_RO_PATHS` follows the rule pinned in Step 4 round 1
  (empty value, tested); identity via the Step 2 helper.
- **Report** (R3 step 4): container name, image, `docker logs -f`,
  `docker exec -it … bash`, the PR summary path, the live-mount caution,
  and the publish commands — all three design cases plus a sensible
  fourth (a clone with no origin at all gets an add-one hint), with
  `shlex.quote` on every interpolated path and branch.
- **stdout discipline**: only the report on stdout; docker's stderr is
  passed through to stderr; failures print no report (asserted). Exit
  codes match the notes (2 parameter/mount/generated-config problems,
  3 docker/image/identity/key failures).
- **The `run_config.py` extraction**: the generator's output is
  unchanged — the golden files still match a fresh render — and the
  module carries no side effects, with both importers disabling bytecode
  writes first. Both new files are REUSE-annotated.

## Findings

**Must fix:** none.

**Should fix:**

1. **A clone-sourced identity that lives outside `~/.gitconfig` never
   reaches the container** (`skills/autonomous-pdd/scripts/launch_container.py:L249-256`)
   - **What this is:** `identity_env` passes `GIT_AUTHOR_*`/
     `GIT_COMMITTER_*` only for fields whose source is `parameter`.
     When a field resolves from the host config (source `clone`), the
     launcher passes nothing, assuming the container can re-resolve it.
   - **Problem:** That assumption holds only for `~/.gitconfig` (mounted
     ro) and the clone's local config (inside the mounted workspace). It
     fails for every other scope git reads: `~/.config/git/config` (the
     XDG location git documents), `/etc/gitconfig`, or a
     `GIT_CONFIG_GLOBAL` pointing elsewhere. Reproduced: with
     `user.name = XDG User` in `~/.config/git/config`, the launcher
     resolves the identity, passes no `GIT_*` env vars, does not mount
     `~/.config`, and git inside the container resolves no identity —
     so the Manager's first `git commit` fails mid-run, unattended.
     That is the exact failure R3 step 1's exit-3 machinery exists to
     prevent. The design's own sentence points the other way: the values
     are "passed into the container as `GIT_AUTHOR_*`/`GIT_COMMITTER_*`
     env vars — **regardless of whether a `~/.gitconfig` exists**". Note
     the suite pins the risky behavior (its fixture resolves identity
     from an external `GIT_CONFIG_GLOBAL` and asserts `GIT_AUTHOR_NAME`
     is absent).
   - **Fix:** Drop the `!= "clone"` conditions: always pass both resolved
     fields. When they match the mounted config the env vars are
     redundant and harmless; when the host identity came from XDG,
     system, or a redirected global config, they are the only thing
     keeping the run alive. Update the two affected assertions (the
     per-field mix test becomes a positive assertion; the main
     construction test gains the four `GIT_*` argv checks), and add a
     fixture with the identity in the XDG location.
   - **If we skip it:** A run on any XDG-config or system-config host
     launches cleanly and dies at the first commit, hours in, with
     nobody inside the container to fix it.

**Nice to have:**

2. **A missing `git` crashes with a traceback**
   (`skills/autonomous-pdd/scripts/launch_container.py:L346-347,L234-236`)
   - **What this is:** The launcher checks `shutil.which("docker")` but
     not `git`; `resolve_git_identity` and `publish_lines` shell out to
     git directly.
   - **Problem:** On a host with docker but no git,
     `subprocess.run(["git", …])` raises an uncaught `FileNotFoundError`
     — a traceback and exit 1 instead of the contract's exit codes. The
     SOP flow cannot reach this (steps 1–2 need git), but the same crash
     class was fixed in `create_project.py` and `scaffold_pdd.py`.
   - **Fix:** One line beside the docker check:
     `if shutil.which("git") is None: die(3, "git is required")`.
   - **If we skip it:** An impossible-in-practice input still produces a
     traceback instead of a hint.

3. **Parameter drift between the generator (3a) and the launcher (3b)
   is invisible** (`skills/autonomous-pdd/scripts/launch_container.py:L364-400`)
   - **What this is:** The launcher requires the run directory to exist
     but never checks that the operator passed it the same parameters the
     generator rendered with.
   - **Problem:** The budgets are baked into the rendered agent
     instructions AND passed as `PDD_MAX_*` env vars by the launcher.
     Generate with `4/3/2`, launch with the `5/5/3` defaults, and every
     agent reads two different budget sets mid-run, unattended. The same
     applies to the branch and the read-only paths. The error hint says
     "with the same parameters", but nothing verifies it.
   - **Fix:** Have `gen_container_config.py` write its parameter set into
     the run directory (one small file), and have the launcher compare
     the fields it also holds — branch, the three budgets, the read-only
     paths — exiting 2 on a mismatch.
   - **If we skip it:** A copy-paste slip between two SOP steps produces a
     quietly inconsistent unattended run.

## Verification

- Ran the suite myself: 559 checks, 0 failures — the stubbed-docker
  cases cover the full invocation, name sanitization/suffixing/padding,
  the fail-fast checks, the identity cases, the three publish cases, and
  the skip semantics; the golden files confirm the generator's output is
  unchanged by the extraction.
- Ran the quality gates myself: ruff check, ruff format --check, and
  mypy — clean on all seven source files.
- Hand probe (finding 1): reproduced the XDG-identity end to end — no
  `GIT_*` argv, no `~/.config` mount, no identity resolvable in the
  container.
- `make test` (full) and `uvx reuse lint` are reported green in the
  implementation notes; not re-run in this review.

Verdict: fix 1 first.
Not checked: a real `docker run` against the Step 6 image (no image
exists yet; Step 8 verifies it), and `uvx reuse lint` was not re-run.
