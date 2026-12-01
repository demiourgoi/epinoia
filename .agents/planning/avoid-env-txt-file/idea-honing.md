# Idea honing — avoid env.txt

Requirements clarification for the rough idea "avoid env.txt" (read the Mistral
API key from `~/.mistral_key` in `launch_container.py` and pass
`docker run --env MISTRAL_API_KEY` instead of `--env-file …/env.txt`).

No human is available in this run, so every question is answered autonomously
from the rough idea, the repository code, and the research notes; each answer is
marked **(researched)** when it comes from reading the code/tests and
**(assumed)** when it is a judgement call the reviewers can revisit.

## Q1. Does the change make sense? What exactly is the risk being removed?

**Decision: yes.** Today `gen_container_config.py` writes the live
`MISTRAL_API_KEY` to `{checkout_root}.run/env.txt` (mode 600) and
`launch_container.py` passes it to docker via `--env-file`
(`skills/autonomous-pdd/scripts/gen_container_config.py:251-270`,
`skills/autonomous-pdd/scripts/launch_container.py:419-424, 462-463`). The run
directory sits beside the checkout, so a copyable secret file lives next to the
tree agents work in; the generator even needs a special guard
(`check_env_placement`, gen_container_config.py:216-248) to refuse leaving it
in an unignored wrapper work tree. Removing the file removes the whole class of
"secret file near agents" accidents (committed by `git add -A`, copied, backed
up, read by a wrapper repo). **(researched)**

## Q2. What happens to env.txt — does it disappear, shrink, or stay?

**Decision: env.txt disappears entirely.** The file only ever contained a
single line, `MISTRAL_API_KEY=<key>` (gen_container_config.py:270); every other
container env var already travels as an explicit `-e KEY=VALUE` flag built by
`run_env()` and `identity_env()` in the launcher. So there is nothing to keep
in the file. After the change:

- `gen_container_config.py` never reads or writes `MISTRAL_API_KEY` and writes
  no `env.txt`; the run directory contains only `vibe/` (mounted) and
  `params.json` (host-only).
- `write_env_file`, `write_private_file`, `check_env_placement`, and the
  git-based wrapper guard in the generator are deleted.
- The launcher no longer requires `run_dir/env.txt` to exist.

**Alternatives considered:** (a) keep `env.txt` for "params and other
variables" — rejected, because no other variable was ever in it and inventing
content would be unrequested scope; (b) keep writing it as a fallback —
rejected, because a leftover secret on disk must be justified, and it cannot
be: its only content is the key. **(researched + decided)**

## Q3. Where does the launcher get the key from — file only, or file with an ambient-env fallback?

**Decision: `~/.mistral_key` is the single source of truth.** The launcher
reads the raw key from `Path.home() / ".mistral_key"`, validates it (see Q4),
assigns `os.environ["MISTRAL_API_KEY"] = key`, and lets the docker client
inherit it. An ambient `MISTRAL_API_KEY` in the host shell is neither required
nor consulted (it is overwritten in the launcher's own process environment).

**Rationale:** two accepted sources create drift (which key wins?) and make
the invariant "the key exists only in `~/.mistral_key` and in process
environments" untestable. Key rotation becomes "edit `~/.mistral_key`", which
also makes the launcher-only resume flow work with a fresh key without
regenerating the run directory. The docs stop telling the operator to
`source ~/.mistral.env` and instead say: create `~/.mistral_key` with an editor
(raw key, one line, `chmod 600`). **(decided; supported by research in
research/secret-handling.md)**

## Q4. Failure behaviour: missing / unreadable / empty / wrong-permission key file, and the exit-code contract

**Decision (all exit code 3, stderr prefixed `launch_container.py:`):**

| # | Condition | Exit | stderr message (contract) |
| --- | --- | --- | --- |
| K1 | `~/.mistral_key` does not exist | 3 | `MISTRAL_API_KEY is not set: ~/.mistral_key is missing; create it with an editor (raw key, one line) and chmod 600 ~/.mistral_key` |
| K2 | not a regular file (directory, fifo, …) | 3 | `cannot read ~/.mistral_key: not a regular file; the launcher reads the raw key there with mode 600` |
| K3 | mode is not exactly `0600` (checked before reading) | 3 | `~/.mistral_key must have mode 600 (got 0NNN); run: chmod 600 ~/.mistral_key` |
| K4 | unreadable (OSError on read, e.g. permission denied) | 3 | `cannot read ~/.mistral_key: <os error>; the launcher reads the raw key there with mode 600` |
| K5 | empty after stripping whitespace | 3 | `MISTRAL_API_KEY is not set: ~/.mistral_key is empty; put the raw key in it as a single line` |
| K6 | contains an embedded newline/CR after stripping | 3 | `~/.mistral_key must contain a single line (the raw key), not an export statement or multiple lines` |
| K7 | line matches `^(export\s+)?MISTRAL_API_KEY\s*=` | 3 | `~/.mistral_key must contain the raw key only, not a 'MISTRAL_API_KEY=…' assignment; remove the variable name and '='` |

Validation order, identical in the design's Components, Data Models, Error
Handling, and Testing Strategy sections: **exists → regular file → mode →
readable → non-empty → single line → not a `KEY=VALUE` assignment**. (Design
review round 1 findings 2 and 5 fixed an earlier draft that lumped "not a
regular file" into the mode check and missed the bare `MISTRAL_API_KEY=…`
migration paste.)

**The launcher must reject any mode other than 600** — the rough idea requires
it, and a group/world-readable key file is exactly the exposure this change
removes. Mode is checked with `os.stat` (follows symlinks) on the file itself,
before the contents are read; the file must be a regular file. **(decided)**

**Exit-code contract preserved:** the existing classes stay: exit 2 for caller
errors (bad parameters, missing/drifted run directory, missing read-only
mount), exit 3 for runtime prerequisites (docker/git binary, image, git
identity, API key, failed `docker run`). The key-file failures are runtime
prerequisites, so they are exit 3. The missing-key and empty-key messages keep
the exact substring `MISTRAL_API_KEY is not set`, because
`tests/skills/autonomous-pdd/test-autonomous-pdd.sh:1334-1335` asserts
`assert_rc 3` plus `assert_err_grep 'MISTRAL_API_KEY is not set'`; the tests
are updated to drive the failure through `HOME` (no key file) instead of an
unset env var, but the message contract is kept so operators' muscle memory
and any external tooling keep working. **(researched: launch_container.py:17,
398-403; test-autonomous-pdd.sh:1330-1336)**

**Alternatives considered:** warn-only on wrong mode (rejected: silently
accepting a readable-by-others key file defeats the purpose); accepting 0400
as well (rejected: one documented mode is simpler to test and to document);
using exit 2 for key-file problems (rejected: they are not caller/parameter
bugs, and the existing contract puts "unset MISTRAL_API_KEY" in exit 3).
**(decided)**

## Q5. How exactly is the key handed to docker?

**Decision:** after loading and validating the key, the launcher sets
`os.environ["MISTRAL_API_KEY"]` and the `docker run` argument vector contains
`--env MISTRAL_API_KEY` (name only, no `=value`) in place of
`--env-file <run_dir>/env.txt`. `subprocess.run` without an explicit `env=`
inherits the launcher's environment, so the docker client resolves the value
and forwards it into the container. The key value therefore never appears in
any process's argv (not in `ps`, not in shell history, not in the docker
invocation log the tests capture). **(researched: launch_container.py:455-463;
rough idea)**

**Alternatives considered:** `--env MISTRAL_API_KEY=<key>` with the value on
the command line — rejected, that is precisely what the rough idea avoids;
`--env-file ~/.mistral_key` — rejected, the file is a raw key, not a
`KEY=VALUE` env-file, and docker would misparse it; passing `env={...}` only
to the docker subprocess without touching `os.environ` — equivalent in
effect, but the rough idea explicitly sets the process environment and it
keeps `run_docker` simple. **(decided)**

## Q6. Backwards compatibility: existing run directories, a stale env.txt, resume, and the wrapper-repo guard

**Decision:**

- `params.json` keeps exactly the same fields, so a run directory generated by
  the old version still passes the launcher's drift guard and resume
  (launcher-only) keeps working.
- The launcher no longer requires `env.txt`; if a stale `{checkout_root}.run/env.txt`
  from an older version exists, the launcher unlinks it during run-directory
  validation and prints a stderr note (`removed stale …/env.txt; the key now
  comes from ~/.mistral_key only`). If the unlink fails it warns and
  continues: a leftover from an older version must not block a resume, and
  the file is host-only, unmounted and mode 600. The generator also removes a
  stale `env.txt` when it regenerates the run directory.
- The generator's wrapper-work-tree guard (`check_env_placement`) is removed
  entirely: no secret file is written beside the checkout anymore, so there is
  nothing to guard; `params.json` is not secret. The generator now exits 0 in
  wrapper repositories.

**(researched: gen_container_config.py:216-270; launch_container.py:419-424;
SKILL.md:216-221 resume pitfall; test-autonomous-pdd.sh:1051-1086 wrapper
group)**

## Q7. Can the key still leak? Residual risks

**Decision: the following residual exposures remain and are accepted**, because
the change's threat model is "no copyable key file near the agents' working
tree", not same-uid process introspection:

- `docker inspect <container>.Config.Env` shows `MISTRAL_API_KEY` (it did with
  `--env-file` too — no regression) to anyone with Docker access, who could
  equally `docker exec env`.
- `/proc/<pid>/environ` of the launcher, the docker client, and the container's
  processes exposes the key to the same uid and to root.
- Vibe DEBUG logs in the mounted run-directory `vibe/` subtree may capture
  request headers (pre-existing open question recorded in the knowledge base);
  the key is never written to disk by the new code, but log capture is a Vibe
  behaviour, not something this change can fix.
- Shell history, only if the operator types the key; docs mandate creating
  `~/.mistral_key` with an editor.
- The Vibe home mount (`{run_dir}/vibe` at `/home/agent/.vibe`) never receives
  a key *file* under the new design (the DEBUG-log capture above is the
  accepted residual, not a file this change writes).

Not leaked anymore: the docker command line/argv, the run directory, the
checkout, git commits, and wrapper repos' `git add -A`. **(researched:
SKILL.md:225-233 "The API key boundary" already documents the docker-inspect
and /proc exposure honestly; research/secret-handling.md)**

## Q8. Which tests, docs, and AGENTS.md items change, file by file

**Decision — the impact list (all paths verified to exist):**

1. `skills/autonomous-pdd/scripts/launch_container.py` — new
   `load_mistral_api_key()` (path, regular-file, mode 600, single non-empty
   line checks, exit 3 on each failure, keeps the `MISTRAL_API_KEY is not set`
   substring for missing/empty); `os.environ["MISTRAL_API_KEY"] = key`;
   `--env MISTRAL_API_KEY` replaces `--env-file`; drop the `env.txt` existence
   check; add stale-`env.txt` removal; docstring updated.
2. `skills/autonomous-pdd/scripts/gen_container_config.py` — delete
   `write_env_file`, `write_private_file`, `check_env_placement`, `run_git`,
   and the then-unused `import subprocess` (its only call site was `run_git`,
   gen_container_config.py:32,202-204 — otherwise `make lint` fails on ruff
   F401); remove the stale-`env.txt` cleanup (unlink on regen); docstring no
   longer mentions `env.txt` or reading `MISTRAL_API_KEY`; the generator never
   touches the key.
3. `skills/autonomous-pdd/SKILL.md` — frontmatter `compatibility` (key in
   `~/.mistral_key`, mode 600); step 1 prerequisite text (lines ~58-61);
   step 3 description and constraints (lines ~132, 168, 171); pitfall
   "The API key boundary" (~225); resume pitfall (~220); troubleshooting
   `MISTRAL_API_KEY is not set` (~325-329) and removal of the
   `env.txt is not ignored in a wrapping repository` section (~355-360);
   example 1 `export MISTRAL_API_KEY=...` line (~259).
4. `skills/autonomous-pdd/README.md` — Requirements key section (~20-36,
   `~/.mistral.env` → `~/.mistral_key` raw key); Running `source ~/.mistral.env`
   (~117); "API key boundary" (~211-224); "Run directory" (~228-236); How-to
   "Get a Mistral API key" (~243-250); Troubleshooting row (~304).
5. `skills/autonomous-pdd/references/references.md` — "Mistral API key"
   section (lines 20-22): write the raw key to `~/.mistral_key` (mode 600)
   instead of exporting `MISTRAL_API_KEY`.
6. `AGENTS.md` — convention 15 (line 109) rewritten to stay truthful: the
   run directory holds only `vibe/` (mounted) and `params.json` (host-only);
   the key is read from `~/.mistral_key` (mode 600) by the launcher and passed
   as `--env MISTRAL_API_KEY`; no generator work-tree refusal anymore.
   Convention 7 (line 101) must also be reworded: the e2e suite no longer
   requires the exported `MISTRAL_API_KEY` variable, it requires Docker and a
   mode-600 `~/.mistral_key`.
7. `.agents/summary/interfaces.md` (lines 42-43, 217, 252, 264),
   `.agents/summary/data_models.md` (lines 122-138),
   `.agents/summary/architecture.md` (lines 88, 109, 121),
   `.agents/summary/components.md` (line 40),
   `.agents/summary/review_notes.md` (line 36),
   `.agents/summary/workflows.md` (line 117) and
   `.agents/summary/dependencies.md` (line 78) — knowledge-base refresh so no
   page documents `env.txt`, and the live-suite prerequisite lines read "Docker
   and a mode-600 `~/.mistral_key`" instead of `MISTRAL_API_KEY`.
8. `tests/README.md` (lines 49-51) — the e2e-prerequisite paragraph gets the
   same rewording: the autonomous-pdd e2e suite needs Docker and a mode-600
   `~/.mistral_key`, not the exported variable.
   page documents `env.txt` anymore.
9. `tests/skills/autonomous-pdd/test-autonomous-pdd.sh` — see the detailed
   per-group list in research/test-and-docs-impact.md: gen groups at
   ~753-786, ~1029-1086; launch fixture at ~1192-1211 and 1242;
   fail-fast group ~1330-1336; doc assertions ~1797-1814.
10. `tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh` — header comment
   (line 7), cleanup `rm -f "$E2E_RUN/env.txt"` (line 27), prerequisite check
   (lines 42-44) becomes a `~/.mistral_key` existence+mode-600 check,
   step-3a assertions (lines 141-142) become `assert_missing "$E2E_RUN/env.txt"`,
   and the container env dump additionally asserts `^MISTRAL_API_KEY=` is
   present (proving the `--env` passthrough reached the container).

**Unchanged on purpose:** `run_config.py` (no env.txt references),
`create_project.py`, `scaffold_pdd.py`, `setup.py`, `build_image.py`,
`run_manager.py`, `verdict.py`, `git_identity.py`, `assets/Dockerfile`
(the key is never baked), `Makefile`, root `.gitignore`,
`skills/autonomous-pdd/.gitignore`, `REUSE.toml` (no new repo files; every
edited file is already annotated), and the golden fixtures
`tests/skills/autonomous-pdd/fixtures/golden-run/` (they cover only the
mounted `vibe/` subtree, which never contained `env.txt`).
**(researched)**

## Q9. How do the hermetic tests drive the new key source?

**Decision:** the launcher resolves `Path.home()`, so every fixture `HOME` a
launcher run uses gets a mode-600 `.mistral_key` with the fixture key written
into it: `$LAUNCH_HOME` (test-autonomous-pdd.sh:1130-1201, shared by the
`LAUNCH_NOID`/`LAUNCH_NAMEONLY` variants), `$LAUNCH_XDG` (:1468-1481), and
`$LAUNCH_SPARSE` (:1526-1537); `MISTRAL_API_KEY` is dropped from `LAUNCH_ENV`.
The e2e launcher runs under `HOME="$E2E_HOME"` (test-e2e-autonomous-pdd.sh:65,95,
a fresh `mktemp` home), so after the prerequisite check of the real home the
suite does `install -m 600 "$HOME/.mistral_key" "$E2E_HOME/.mistral_key"`.
(Design review round 1 finding 1: without this, the XDG, sparse, and e2e
launches die exit 3 before their `assert_rc 0` identity/mount/report
assertions.) Failure cases use a dedicated keyless home and vary the file:
no file (exit 3, `MISTRAL_API_KEY is not set`), `.mistral_key` as a directory
(exit 3, `cannot read` + `not a regular file`), mode 644 (exit 3, `mode 600`),
empty file (exit 3, `MISTRAL_API_KEY is not set`), two lines (exit 3, `single
line`), and a bare `MISTRAL_API_KEY=fixture-key` line (exit 3, `raw key only`) —
validation order exists → regular file → mode → readable → non-empty → single
line → not a `KEY=VALUE` assignment (round-1 findings 2 and 5). The
docker-stub log assertions change from `--env-file $LAUNCH_RUN/env.txt` to
`--env MISTRAL_API_KEY`, plus a new
`assert_file_not_grep 'fixture-key' "$LAUNCH_LOG"` proving the key value is
never in the docker argv. A stale-`env.txt` case asserts the launcher removes
it and still launches. **(researched + decided)**

## Q10. Is any leftover secret on disk justified anywhere?

**Decision: no.** After the change the only on-disk copy of the key is
`~/.mistral_key` itself, in the operator's home, mode 600, outside every
checkout and run directory — that is the rough idea's explicit design. The run
directory, the checkout, the mounted Vibe home, the image, and git history
never hold it. **(decided)**
