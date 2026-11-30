What this change does: Step 7 — the user-facing surface and wiring. The
real `SKILL.md` (353 lines, replacing the Step 1 placeholder), the
`README.md` manual, `references/references.md`, the MIT `LICENSE` sidecar,
and `scripts/setup.py`, which installs the skill plus the harness
templates and calls the image build. The suite grew to 703 checks, and
the real skill validator now runs as part of it.

This review also carries forward the API-key leak audit performed between
Steps 6 and 7: one finding from it is open against this code and is
finding 1 below.

## Design compliance (checked against R1, R4, and the `agent-sop-author` rule)

- **`SKILL.md`**: the full SOP structure — Overview, the R2 parameter
  table with the four acquisition directives, four numbered R3 steps with
  RFC 2119 constraints that delegate every deterministic action to
  `scripts/` (and explicitly forbid hand-cloning, hand-docker, and
  parameter improvisation), the pitfalls (dirty source, slash branches,
  parameters govern, launcher-only resume, the API-key boundary, the
  live mount), two examples, and troubleshooting. 353 lines, under the
  500 limit. `validate-skill.py` reports 0 errors and 0 warnings — I ran
  it myself.
- **The Step 6 MUST binding is honored**: both the SKILL.md pitfall
  ("The API key boundary") and the README's "API key boundary" section
  state the corrected wording exactly — never a file inside the
  container, still a process env var visible in `docker inspect
  .Config.Env` and readable from `/proc/self/environ`, allowlists and
  instructions rather than cryptography. The old "never exists inside
  the container" claim is absent, and the suite guards against its
  return. The README's "Run directory" section states the unmounted
  `env.txt`/`params.json` sibling layout.
- **`README.md`** carries every R1 requirement: what it is, setup with
  the key page, the parameter table with "parameters govern", a manual
  run, how it works (image, agents table, review loops with the
  floor(n/2) split and the judgment fallback, state and resume), and
  the How-to section whose "Updating the Vibe CLI" subsection is the
  required four-step procedure (bump `VIBE_VERSION` → `build_image.py`
  → `make test-e2e` → commit).
- **`references/references.md`**: the Docker CLI and Vibe doc links R1
  names, plus the per-topic Vibe references and the key page.
- **`setup.py`**: `-g` → `~/.agents/skills/` + `~/.vibe/`, local →
  `TARGET_DIR/.agents/skills/` + `TARGET_DIR/.vibe/`; only `vibe`
  accepted; guards against `-g` with `TARGET_DIR`, a missing target, the
  skill's own repository as target, and a source/destination overlap;
  idempotent re-install; the build failure path states that the files
  are installed and the build must be fixed. The recorded deviation —
  harness templates installed under `.vibe/autonomous-pdd/` as sources
  rather than as active config — is correct: they are `.tpl` files with
  runtime placeholders, and the per-run generator owns the active
  config.
- **Wiring and compliance**: the Makefile `SKILLS` entry and the
  `test-install.sh` mirror were already in place; `make install`
  installs the complete skill (I ran `tests/test-install.sh`: 54/54);
  every new file is REUSE-annotated; the MIT `LICENSE` sidecar matches
  the sibling skills; the metadata version `0.1.0` equals
  `build_image.py`'s `VERSION`, pinned by a test.
- **Key acquisition** is documented where the operator needs it (the
  extensions page → Advanced → export), and the SOP forbids writing the
  key into a file or a committed command line.

## Findings

**Must fix:** none.

**Should fix:**

1. **`env.txt` can be committed by an unrelated repository holding the
   checkout** (`skills/autonomous-pdd/scripts/gen_container_config.py`,
   `write_env_file`)
   - **What this is:** The run directory is `{checkout_root}.run/` — a
     sibling of the checkout. The design's guarantee ("a host sibling of
     the checkout, outside the repo, and never committed") implicitly
     assumes the default `{repo}-checkouts/{branch}` layout, where the
     sibling sits outside every repository.
   - **Problem:** With a custom `--checkout-root` inside any git work
     tree (for example `~/myrepo/checkouts/x` where `~/myrepo` is a
     repo), `env.txt` — mode 600, containing the live API key — is
     written inside that work tree, untracked and not ignored.
     Reproduced: the generator runs cleanly, `git status` shows the run
     directory as untracked, `git check-ignore` confirms nothing ignores
     it, so a `git add -A` in that repo stages the key. Nothing in the
     generator, the launcher, the SOP, or the README checks or warns
     about this; the failure is silent and the file holds a live
     credential. The skill's whole key-boundary story is "the key never
     leaks into commits"; this is the one unguarded path.
   - **Fix:** In `gen_container_config.py`, beside `write_env_file`:
     if `git -C <run_dir> rev-parse --is-inside-work-tree` succeeds and
     `git -C <run_dir> check-ignore env.txt` fails, exit 2 with the
     remedy — add `env.txt` or `*.run/` to that repository's
     `.gitignore`, or move the checkout outside any work tree. The check
     passes for a deliberate, gitignored placement, so it never blocks a
     knowing operator. Add a fixture (checkout inside a wrapper repo →
     exit 2; the same with a `.gitignore` entry → exit 0). The README's
     "Run directory" section and the SKILL.md troubleshooting gain one
     line naming the error.
   - **If we skip it:** One unusual-but-reasonable `--checkout-root`
     puts a live API key one `git add -A` away from a public commit,
     with no warning anywhere.

**Nice to have:**

2. **`env.txt` cleanup and rotation are not documented**
   (`skills/autonomous-pdd/README.md`, "API key boundary")
   - **What this is:** The key persists in the run directory's
     `env.txt` until the next keyless regeneration removes it.
   - **Problem:** The README explains how the key is passed but not how
     to get it off disk after a run, or that rotating = regenerating
     (the unset run deletes the old file, a new-key run overwrites it).
   - **Fix:** One paragraph in the README: after the run, remove
     `{run_dir}/env.txt` if you want the key off disk; rotating the key
     means regenerating with the new key exported.
   - **If we skip it:** Operators leave live keys on disk indefinitely
     without knowing the file is there or what removes it.

3. **Re-installing over an older skill leaves its removed files behind**
   (`skills/autonomous-pdd/scripts/setup.py:L105-129`)
   - **What this is:** `shutil.copytree(dirs_exist_ok=True)` merges into
     an existing destination; it never deletes.
   - **Problem:** Upgrading from a future version that renamed or
     removed a script leaves the stale file in the installed tree, where
     an agent following old paths can still run it.
   - **Fix:** Either remove the existing `autonomous-pdd` destination
     directory before copying (it is wholly owned by the installer), or
     note the merge semantics in the README's update section.
   - **If we skip it:** A future upgrade ships a mixed-version skill
     with no error.

## Verification

- Ran the suite myself: 703 checks, 0 failures — the shipped documents,
  `SKILL.md` under 500 lines, the real validator (0/0), the
  metadata/`VERSION` equality, the corrected key wording guards, and
  the `setup.py` install/guard/failure cases.
- Ran the real skill validator myself: 0 errors, 0 warnings.
- Ran `tests/test-install.sh` myself: 54/54 — `make install` ships the
  complete skill tree.
- Ran the quality gates myself: ruff check, ruff format --check, and
  mypy — clean on all ten source files.
- Finding 1 was reproduced against the current scripts during the key
  audit (checkout inside a wrapper repo; `env.txt` untracked and not
  ignored).
- `make test` (full), the demo install, and `uvx reuse lint` (235
  files) are reported green in the implementation notes; not re-run in
  this review.

Verdict: fix 1 first.
Not checked: a live container run end to end (Step 8's E2E territory);
`uvx reuse lint` was not re-run.
