# Design review round 1 — avoid env.txt in autonomous-pdd

Reviewed change: `design/detailed-design.md` (the whole document, round 1; no
earlier revision or rebuttal). Touched files it proposes:
`skills/autonomous-pdd/scripts/launch_container.py`,
`skills/autonomous-pdd/scripts/gen_container_config.py`,
`skills/autonomous-pdd/SKILL.md`, `skills/autonomous-pdd/README.md`,
`skills/autonomous-pdd/references/references.md`, `AGENTS.md`,
`.agents/summary/*.md`, `tests/skills/autonomous-pdd/test-autonomous-pdd.sh`,
`tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh`.

What this change does: it removes the on-disk `env.txt` key file from the
autonomous-pdd run flow. The launcher reads the raw Mistral key from
`~/.mistral_key` (mode exactly 600), exports `MISTRAL_API_KEY` in its own
process environment, and passes `docker run --env MISTRAL_API_KEY` (name only)
so the key value never appears in any argv; the generator stops writing
`env.txt` entirely and its wrapper-work-tree guard is deleted.

What I verified: the design against `rough-idea.md` and all ten idea-honing
decisions, against the five research notes, and against the real code —
`launch_container.py` (the env check at :398-403, the run-directory checks at
:408-424, `docker_args` at :455-463), `gen_container_config.py`
(`write_env_file`/`write_private_file`/`check_env_placement`/`run_git` at
:202-270), `run_config.py`, `create_project.py`, `SKILL.md`, `README.md`,
`references/references.md`, `AGENTS.md` conventions 7/15, both test suites in
full (1924 + 275 lines), `lib.sh`, the golden fixtures, and every
`.agents/summary/` page that mentions `env.txt` or `MISTRAL_API_KEY`. The
design matches the rough idea's scope (no invented features, no unrelated
refactors), keeps the exit-code contract (2 = caller errors, 3 = runtime
prerequisites including all key-file failures), keeps the
`MISTRAL_API_KEY is not set` stderr substring, keeps `params.json`
byte-compatible, and its file-by-file impact list is accurate for the files it
names. Two self-contradictions in the design block it, detailed below.

## Must fix

1. **Three launcher fixture homes never receive a key file, so the design's own tests cannot pass** (design §Testing Strategy, hermetic and e2e bullets; idea-honing Q9)
   - **What this is:** The launcher will read the key from
     `Path.home() / ".mistral_key"`, and the design relies on `HOME` for test
     injection (§Appendices, Technology Choices). The design gives the
     hermetic suite one fixture key file, in `LAUNCH_HOME`, and the e2e suite
     only a prerequisite check of the operator's real `~/.mistral_key`.
   - **Problem:** Three other homes also launch the launcher. In the hermetic
     suite, `$LAUNCH_XDG` (test-autonomous-pdd.sh:1472-1481, asserted
     `assert_rc 0 "an XDG-scoped identity launches the container"` at :1478)
     and `$LAUNCH_SPARSE` (:1529-1537, asserted
     `assert_rc 0 "the sparse-home launch exits 0"` at :1535) are separate
     fixture homes containing no `.mistral_key`. In the e2e suite the launcher
     runs under `HOME="$E2E_HOME"` (test-e2e-autonomous-pdd.sh:95, launch at
     :147, asserted `assert_rc 0` at :155), a fresh `mktemp` home holding only
     the gitconfig. Implemented as written, each of those launches dies with
     exit 3 ("`…is missing`") before the identity, mount, and report
     assertions run, so the specified `assert_rc 0` assertions fail.
   - **Fix:** The design must state that every `HOME` the launcher runs under
     carries a mode-600 key file: in the hermetic fixture write
     `.mistral_key` into `$LAUNCH_HOME`, `$LAUNCH_XDG`, and `$LAUNCH_SPARSE`;
     in the e2e suite, after the prerequisite check, copy the verified
     operator key into the fixture home (for example
     `install -m 600 "$HOME/.mistral_key" "$E2E_HOME/.mistral_key"`), because
     the prerequisite check of the real home never reaches the launcher, which
     resolves `Path.home()` to `$E2E_HOME`. The per-case failure fixtures then
     vary that file: a keyless home for the missing-file case, mode 644,
     empty, a directory, two lines.
   - **If we skip it:** the hermetic suite and the e2e suite fail at their
     first launch assertion, so the implementation step cannot meet the test
     contract the design itself sets in R9.

2. **The design contradicts itself on what a non-regular key file does** (design §Components and Interfaces, `launch_container.py`, second bullet, vs §Error Handling matrix rows 2-3, vs §Testing Strategy)
   - **What this is:** The new `load_mistral_api_key()` validates
     `~/.mistral_key`. The Components section lumps "not a regular file" into
     the mode check ("`os.stat` not a regular file, or `S_IMODE != 0o600` →
     `…must have mode 600…`"), while the Error Handling matrix puts "not a
     regular file" under the `cannot read …` message, and the Testing
     Strategy pins the directory case to `cannot read`.
   - **Problem:** Concrete case: `~/.mistral_key` is a directory (mode 0755).
     Implemented per the Components bullet, the launcher exits 3 with
     "`must have mode 600 (got 0755)`", and the specified test "`.mistral_key`
     as a directory → `cannot read`" fails. The design cannot be implemented
     so that all three sections hold at once; R2's "regular file + mode"
     wording is the root of the divergence.
   - **Fix:** Pick the matrix's split and make every section agree: check
     exists → regular file (`stat.S_ISREG`; otherwise exit 3 with the
     `cannot read …` message) → mode exactly 0600 (exit 3, mode message) →
     read (`OSError` → exit 3, `cannot read`) → non-empty → single line. R2's
     check order becomes "exists → regular file → mode → readable → …".
   - **If we skip it:** the implementer must guess between two specified
     behaviours, and whichever they pick, one of the design's three sections
     and its pinned test assertion is wrong.

## Should fix

3. **R7 promises the mounted Vibe home can never hold the key, which the design itself denies** (design §Detailed Requirements R7 vs §Error Handling, "Residual risks")
   - **What this is:** R7 states "The run directory, the live checkout, the
     mounted Vibe home, image layers, and git history never contain the key."
   - **Problem:** The design's own residual-risk list says "Vibe DEBUG logs in
     the mounted run directory may capture request headers" — request headers
     carry the key, and the generated config pins `log_level = "DEBUG"`
     (asserted by the existing test suite). Concrete case: Vibe logs an
     Authorization header into `{run_dir}/vibe/logs/…`; the key is then on
     disk inside the mounted Vibe home and R7's "never" is false. A doc or
     test written from R7 ("no key anywhere under the run dir") would be
     untruthful or flaky — the exact overstated-key-claim class the current
     doc guards (`assert_file_not_grep 'never exists inside the container'`)
     exist to prevent.
   - **Fix:** Scope R7 to what the change guarantees: "No code path in this
     change writes the key to disk; the only intentional on-disk copy is
     `~/.mistral_key`. Vibe's own DEBUG logging remains the accepted,
     documented residual (R8)." Keep the absolute "never" only for the paths
     this change controls: the generator's output, the docker argv, the
     checkout, image layers, and git history.
   - **If we skip it:** the README/SKILL rewrite can inherit a false security
     promise, which R8 and the existing honesty guards are meant to prevent.

4. **Four documents that state the e2e prerequisite stay stale** (design R10 and idea-honing Q8 vs `AGENTS.md:101`, `tests/README.md:50-51`, `.agents/summary/workflows.md:117`, `.agents/summary/dependencies.md:78`)
   - **What this is:** The design updates AGENTS.md convention 15 and five
     `.agents/summary/` pages, claims convention 7 "stays true (the e2e suite
     still needs the key, now via `~/.mistral_key`)", and lists
     `tests/README.md` and the workflows/dependencies knowledge-base pages as
     untouched.
   - **Problem:** All four say the autonomous-pdd e2e suite requires
     `MISTRAL_API_KEY` (the exported variable). After the change the suite
     checks a mode-600 `~/.mistral_key` and never reads the variable, so
     "need … `MISTRAL_API_KEY`" is false in the same way convention 15 would
     be. Concrete case: an operator follows AGENTS.md convention 7 or
     tests/README.md, exports the variable, runs `make test-e2e`, and fails
     the prerequisite. The knowledge-base pages the design does list are
     refreshed precisely so no page documents the old flow; these are missed.
   - **Fix:** Add all four to the R10 impact list and use the same wording as
     the e2e header comment: "Docker and a mode-600 `~/.mistral_key`". One
     line per file.
   - **If we skip it:** the repo's truth contracts (AGENTS.md conventions, the
     generated knowledge base) keep describing the removed prerequisite.

5. **The single-line check misses the un-exported `KEY=VALUE` paste error it exists to catch** (design §Components, `load_mistral_api_key()` bullets; §Data Models, `~/.mistral_key` content rule)
   - **What this is:** The design rejects multi-line files and `export`
     statements so an operator's old habit cannot poison the key.
   - **Problem:** Concrete case: the operator pastes `MISTRAL_API_KEY=AbCd…`
     — the exact line the current README tells them to put in
     `~/.mistral.env`, minus the `export` word. It is one non-empty line, so
     it passes validation and becomes the key value; the container starts,
     and the run fails only when Vibe's first API call returns 401
     mid-session, with no launcher-side hint. The check as specified catches
     the `export …` form and the two-line form but not this one.
   - **Fix:** Reject the known-bad shape explicitly: a line matching
     `^(export\s+)?MISTRAL_API_KEY\s*=` exits 3 with the existing
     "put the raw key in it as a single line" message. Nothing else changes.
   - **If we skip it:** the most likely migration mistake survives validation
     and surfaces as a confusing auth failure deep inside an unattended run.

## Nice to have

6. **Name the now-unused `subprocess` import in the generator's deletion list** (design §Components, `gen_container_config.py`)
   - **What this is:** The design deletes `run_git()`, which is the only user
     of `import subprocess` in `gen_container_config.py` (line 32; its sole
     call site is `run_git` at :202-204 — verified by search).
   - **Problem:** An implementer following the deletion list literally leaves
     an unused import; ruff flags it and `make lint` fails on the first run,
     costing a round trip the design could have prevented.
   - **Fix:** Add "and the now-unused `import subprocess`" to the deletion
     list.
   - **If we skip it:** the quality gate catches it, but only after a failed
     lint run.

7. **Pin the `env.txt` not-grep on `references.md` too** (design §Testing Strategy, doc guards; R10)
   - **What this is:** R10 says "No skill document may reference `env.txt`
     after the change", and the doc guards assert that for `SKILL.md` and
     `README.md` only.
   - **Problem:** `references/references.md` is in the R10 impact list but no
     test pins its `env.txt` absence, so a leftover reference there would ship
     unnoticed.
   - **Fix:** Add the same `assert_file_not_grep 'env\.txt'` on
     `skills/autonomous-pdd/references/references.md`. One line.
   - **If we skip it:** a stale reference could survive in the one skill
     document nobody greps.

Not checked: nothing material — this is a design review; no code was run or
modified.

The design is faithful to the rough idea and its exit-code, message, and
compatibility contracts check out against the code, but findings 1 and 2 are
self-contradictions in the design's own testing and error-handling contract
that must be resolved before implementation.

Verdict: fix
