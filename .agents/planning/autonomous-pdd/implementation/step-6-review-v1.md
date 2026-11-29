What this change does: Step 6 — the reproducible image. `assets/Dockerfile`
(bookworm-slim, root apt layer, fixed `agent` user, per-user uv → sdkman →
nvm + LTS Node → opencode, the three base skills plus `verdict.py` and
`run_manager.py` baked at `/opt/skills`, then the pinned Vibe install and
the versions stamp as the last layers), `scripts/build_image.py` (context
`skills/`, two tags, the ARG as the single pin), and
`scripts/run_manager.py` (the entrypoint: `chdir(PDD_CHECKOUT)`, one
`--add-dir` per `PDD_RO_PATHS` entry, `execvp` into the streaming Vibe
session). The suite grew to 648 checks, and the notes report a real
build.

## Design compliance (checked against R5, and the image itself)

- **The image exists and matches every demo claim — I inspected it.**
  `docker image inspect` shows user `agent`, ENTRYPOINT
  `[python3 /opt/skills/run_manager.py]`, WORKDIR `/workspace`;
  `/opt/skills` holds exactly `codebase-summary`, `pdd`,
  `ponytail-review`, `run_manager.py`, `verdict.py` — `ponytail-review-pdd`
  is absent; the versions stamp reads `vibe 3.1.5`, `1.19.6` (opencode),
  `v26.13.1` (node); the container runs as `uid=1000(agent)`.
- **R5 recipe**: bookworm-slim, the package list plus the two recorded
  additions (`libatomic1` for Node's `libatomic.so.1`, and the
  `~/.local/bin:~/.opencode/bin` PATH without which the Vibe layer
  failed) — both legitimate and documented; `USER agent` before the
  per-user installs and never back to root (asserted); the Vibe pin is
  the Dockerfile `ARG` with no duplicate flag on the build script
  (`--build-arg` covers one-offs, per R5); install-last ordering is
  pinned by the new `assert_line_after` helper (uv < sdkman < nvm <
  opencode < mistral-vibe); the versions stamp follows it.
- **Entrypoint**: exactly R5's flags — `--agent pdd-manager --trust`,
  `--output streaming`, one `--add-dir` per `PDD_RO_PATHS` entry (empty →
  none, per the pinned Step 4 contract, tested), `--output-dir`
  `/home/agent/.vibe` (directory, so `export.json` lands in the mounted
  run dir), `--prompt-file` from the mounted Vibe home, `--max-turns 400`
  (the design names the flag; the value is a recorded interpretation with
  a sensible resume story). `execvp` replaces the entrypoint process, so
  Vibe's exit codes propagate (tested) and `docker logs -f` streams from
  the first message. The `PDD_CHECKOUT` indirection instead of a
  hardcoded `/workspace` is a recorded, reasonable deviation that keeps
  R6 the single contract and makes the script hermetically testable.
- **build_image.py**: `skills/` context, the skill's Dockerfile, tags
  `autonomous-pdd:v0.1.0` + `:latest` (the `latest` name shared with the
  launcher via `run_config.DEFAULT_IMAGE` — no drift), stdout carries
  only the two tags with build progress on stderr, pre-flight
  `check_installation` over exactly the five COPY sources, exit codes per
  the notes.
- **Compliance**: the Dockerfile and both scripts are REUSE-annotated;
  the standalone `run_manager.py` (only it and `verdict.py` are baked) is
  a recorded, correct consequence of the image's contents.

## Findings

**Must fix:** none.

**Should fix:**

1. **The design's env.txt security claims are overstated — one of them
   is false** (design R5/R6; reaches `README.md` in Step 7)
   - **What this is:** R5/R6 say the API key, passed via
     `--env-file`, "never exists inside the container", that "no agent
     can read or copy it into a commit", and that "it stays out of
     `docker inspect` metadata".
   - **Problem:** I probed it. `--env-file` values **do** appear in
     `docker inspect .Config.Env` (a probe container started with
     `--env-file` shows the variable; count = 1). The key is also,
     necessarily, a process environment variable inside the container —
     Vibe cannot call the API otherwise — so "never exists inside the
     container" means "never exists as a *file*", which is the part the
     unmounted env.txt actually delivers. The agents' inability to read
     it is bounded by the bash allowlist (no `env`/`printenv`/`cat`),
     which is real but not airtight: `rg` is allowlisted by prefix and
     can read `/proc/self/environ`. None of this is a code bug — the
     implementation follows the design's mechanism, and the alternatives
     (mounting env.txt in, fetching from a vault) are worse or out of
     scope. The problem is the record: an operator reading R5/R6 believes
     a security property that does not hold, and **Step 7's README must
     not repeat it**.
   - **Fix:** One paragraph in the plan (a step 6 note or a deviation
     record) stating the real boundary: the key is a container process
     env var (Vibe requires it), visible in `docker inspect` to anyone
     who already has Docker access (which independently allows
     `docker exec env`), not present as any file inside the container,
     and kept out of the agents' commits by the allowlist and
     instructions rather than by cryptography. Step 7's README describes
     it in those terms. No code change.
   - **If we skip it:** The README ships the design's overstated claim,
     and a future reader "fixes" the mechanism without knowing the
     boundary they actually have.

**Nice to have:**

2. **`check_installation` has no test** (`skills/autonomous-pdd/scripts/build_image.py:L66-74`)
   - **What this is:** The pre-flight that dies with exit 3 when a COPY
     source is missing.
   - **Problem:** Every other guard in the skill has a fixture; a broken
     install (a target project missing the `pdd` skill) fails untested
     code.
   - **Fix:** One fixture: point `build_image.py` at a directory tree
     missing one COPY source (or temporarily hide one) and assert
     exit 3 with the missing path named.
   - **If we skip it:** The guard exists but could regress silently.

## Verification

- Ran the suite myself: 648 checks, 0 failures — build invocation and
  failure paths, Dockerfile content and layer order, and the entrypoint's
  flag composition, empty mount list, missing-vibe, unusable-checkout,
  and exit-code propagation.
- Ran the quality gates myself: ruff check, ruff format --check, and
  mypy — clean on all nine source files.
- Inspected the real image: user, entrypoint, workdir, the exact
  `/opt/skills` contents (no `ponytail-review-pdd`), the versions stamp,
  and `uid=1000(agent)` — all as the notes claim.
- Probed the `--env-file` visibility claim (finding 1).
- `make test` (full) and `uvx reuse lint` are reported green in the
  notes; not re-run in this review.

Verdict: fix 1 first.
Not checked: the streaming session against the real Vibe CLI inside the
container (Step 8's E2E territory); `uvx reuse lint` was not re-run.
