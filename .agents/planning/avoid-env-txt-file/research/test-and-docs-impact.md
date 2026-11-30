# Research: file-by-file test and documentation impact

All paths exist in the current checkout of branch `avoid-env-txt-file`; line
numbers refer to it. "Intended assertions" describes what the updated tests
must check after the change.

## 1. tests/skills/autonomous-pdd/test-autonomous-pdd.sh (hermetic, `make test`)

| Location (current) | Current assertion | New assertion |
| --- | --- | --- |
| Group "gen_container_config.py: run directory layout", lines 753-786 | `assert_exists "$GC_RUN/env.txt"`, `assert_missing "$GC_RUN/vibe/env.txt"`, `assert_mode 600 "$GC_RUN/env.txt"`, content grep `^MISTRAL_API_KEY=fixture-key-123$` (766-770) | Replace with: `assert_missing "$GC_RUN/env.txt"` even when `MISTRAL_API_KEY` is set; `assert_missing "$GC_RUN/vibe/env.txt"` stays; params.json assertions unchanged. The `env MISTRAL_API_KEY=...` prefix may stay or go — the generator must ignore it either way; add one run *without* the var proving identical output. |
| Group "gen_container_config.py: env.txt only with MISTRAL_API_KEY", lines 1029-1049 | keyed run writes env.txt; unkeyed run warns `MISTRAL_API_KEY is not set` and removes stale env.txt (1038-1049) | Rename to "generator never touches the key": keyed run writes **no** env.txt and prints no key warning; unkeyed run also exits 0 with no warning; a pre-planted stale `env.txt` is removed by regeneration; the key value never appears anywhere under `$GC_RUN` (keep the `grep -rq 'secret-value'` style check, now over the whole run dir). |
| Group "gen_container_config.py: env.txt placement in a wrapper work tree", lines 1051-1086 | exit 2 `is not ignored there`, stale removal, ignored case exits 0 with env.txt | Delete the guard assertions. Replace with: in the same wrapper repo, the generator now **exits 0**, writes `params.json`, writes **no** `env.txt` — with and without `*.run/` in the wrapper's `.gitignore`. |
| Launch fixture setup, lines 1130-1211 | `LAUNCH_ENV=(env -u MISTRAL_API_KEY … )` and every launch run adds `MISTRAL_API_KEY="fixture-key"`; gen runs use `env MISTRAL_API_KEY="fixture-key"` | Write `printf 'fixture-key\n' > "$LAUNCH_HOME/.mistral_key"; chmod 600 …`; drop `MISTRAL_API_KEY` from `LAUNCH_ENV` and from the run commands (they are inherited-env independent now). Gen-config fixture runs drop the `env MISTRAL_API_KEY=…` wrapper (or keep one to prove it is ignored). |
| Every launcher HOME gets a key file (round-1 finding 1) | only `LAUNCH_HOME` was considered | Also write mode-600 `.mistral_key` into `$LAUNCH_XDG` (lines 1468-1481) and `$LAUNCH_SPARSE` (lines 1526-1537), whose launcher runs assert `assert_rc 0`; the `LAUNCH_NO_DOCKER`/`LAUNCH_NO_GIT` runs exit at the binary check before the key load and need none. In the e2e suite the launcher runs under `HOME="$E2E_HOME"` (test-e2e-autonomous-pdd.sh:65,95, fresh `mktemp` home), so after the real-home prerequisite check add `install -m 600 "$HOME/.mistral_key" "$E2E_HOME/.mistral_key"`. |
| Group "launch_container.py: docker run construction", line 1242 | `assert_file_grep "--env-file $LAUNCH_RUN/env.txt" "$LAUNCH_LOG"` | `assert_file_grep -- '--env MISTRAL_API_KEY' "$LAUNCH_LOG"` **plus** `assert_file_not_grep 'fixture-key' "$LAUNCH_LOG"` (key value never in docker argv) and `assert_file_not_grep -- '--env-file' "$LAUNCH_LOG"`. All `-e PDD_*`/`-e GIT_*`/mount assertions unchanged. |
| Group "launch_container.py: fail-fast environment checks", lines 1330-1336 | unset env var → exit 3 + `MISTRAL_API_KEY is not set` + no `run ` in log | Same shape, new trigger: a dedicated keyless `HOME` → exit 3, `MISTRAL_API_KEY is not set`, no docker `run`. Add cases in the validation order exists → regular file → mode → readable → non-empty → single line → not a `KEY=VALUE` assignment (round-1 findings 2 and 5): `.mistral_key` as a directory → exit 3 + `cannot read` + `not a regular file`; mode 644 → exit 3 + `mode 600`; empty file → exit 3 + `MISTRAL_API_KEY is not set`; two-line file → exit 3 + `single line`; a bare `MISTRAL_API_KEY=fixture-key` line → exit 3 + `raw key only`. Each asserts `assert_file_not_grep '^run ' "$LAUNCH_LOG"`. |
| New group after the fail-fast group | — | Stale `env.txt` case: `printf 'MISTRAL_API_KEY=stale\n' > "$LAUNCH_RUN/env.txt"`, launch → exit 0, `assert_missing "$LAUNCH_RUN/env.txt"`, stderr notes the removal, docker log has `--env MISTRAL_API_KEY` and no `fixture-key`. |
| Doc assertions, lines 1797-1814 | README/SKILL contain the key page; README contains `git work tree` (wrapper error) and `off disk` (removing env.txt after a run) | Keep the `chat.mistral.ai/code/extensions` assertions for README, SKILL.md and references; replace the wrapper/`off disk` ones with: `assert_file_grep '\.mistral_key' README + SKILL.md + references`, `assert_file_grep 'mode 600'`/`chmod 600`, and `assert_file_not_grep 'env\.txt'` on `skills/autonomous-pdd/SKILL.md`, `skills/autonomous-pdd/README.md`, **and** `skills/autonomous-pdd/references/references.md` (round-1 finding 7 — pin all three skill documents). Keep the two `never exists inside the container` / `stays out of docker inspect` not-grep guards — the honesty contract stays. |
| Misc gen guard runs, lines 1102, 1109, 1116, 1192, 1301, 1319, 1353, 1490, 1510 | `run_split env MISTRAL_API_KEY="fixture-key" "$GEN_CONFIG" …` | Drop the `env MISTRAL_API_KEY=…` wrapper (generator no longer reads it); assertions unchanged. |

Not changed: verdict/create_project/scaffold groups, golden-file group (the
fixtures cover only `vibe/`), build_image/Dockerfile/run_manager/setup groups,
container-name and identity groups.

## 2. tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh (live, `--e2e`)

| Line(s) | Current | New |
| --- | --- | --- |
| 7 | header comment "needs Docker and MISTRAL_API_KEY" | "needs Docker and a mode-600 ~/.mistral_key" |
| 27 | cleanup `rm -f "$E2E_RUN/env.txt"` | delete the line (nothing to clean; the run dir holds no secret anymore) |
| 42-44 | `[[ -z "${MISTRAL_API_KEY:-}" ]]` → FAIL | Check the real `~/.mistral_key` exists, is a regular file, mode 600, non-empty; FAIL message names `chmod 600 ~/.mistral_key` and the key page. Then, because the launcher runs under `HOME="$E2E_HOME"` (line 95), `install -m 600 "$HOME/.mistral_key" "$E2E_HOME/.mistral_key"` (round-1 finding 1) |
| 141-142 | `assert_exists "$E2E_RUN/env.txt"`, `assert_mode 600 …` | `assert_missing "$E2E_RUN/env.txt"` "the run directory holds no key file" |
| env dump (~168-176) | `docker inspect … Config.Env` grepped for `^PDD_` | additionally assert `^MISTRAL_API_KEY=` is present in the dump — proves `--env MISTRAL_API_KEY` reached the container (and documents the accepted docker-inspect exposure) |

## 3. Documentation and knowledge base (no test changes needed beyond the above)

- `skills/autonomous-pdd/SKILL.md` — frontmatter `compatibility`; step 1
  prerequisite; step 3 prose + constraints; resume pitfall; "The API key
  boundary" pitfall (keep the docker-inspect/`/proc` honesty, change the
  mechanism to `--env MISTRAL_API_KEY` from `~/.mistral_key`); troubleshooting
  `MISTRAL_API_KEY is not set` (now: create/fix `~/.mistral_key`, re-run the
  launcher only) and delete the wrapper-repo section; example 1 export line.
- `skills/autonomous-pdd/README.md` — Requirements (replace `~/.mistral.env` +
  `source` with raw-key `~/.mistral_key` + `chmod 600`); Running; "API key
  boundary"; "Run directory" (drop env.txt and the wrapper paragraph); How-to
  "Get a Mistral API key"; Troubleshooting row.
- `skills/autonomous-pdd/references/references.md` — "Mistral API key" section.
- `AGENTS.md` — convention 15 rewritten (run dir = `vibe/` mounted +
  `params.json` host-only; key read from `~/.mistral_key` (mode 600) and passed
  as `--env MISTRAL_API_KEY`; no generator work-tree refusal); convention 7
  (line 101) reworded (round-1 finding 4): the e2e suite needs Docker and a
  mode-600 `~/.mistral_key`, not the exported `MISTRAL_API_KEY`.
- `tests/README.md` (lines 49-51) — the e2e-prerequisite paragraph gets the
  same rewording (round-1 finding 4).
- `.agents/summary/interfaces.md` (42-43, 217, 252, 264),
  `.agents/summary/data_models.md` (122-138),
  `.agents/summary/architecture.md` (88, 109, 121),
  `.agents/summary/components.md` (40),
  `.agents/summary/review_notes.md` (36),
  `.agents/summary/workflows.md` (117) and
  `.agents/summary/dependencies.md` (78) — refresh so no page mentions
  `env.txt` and the live-suite prerequisite lines name `~/.mistral_key`;
  the DEBUG-log note's trust domain becomes `~/.mistral_key`.

## 4. Scripts

- `skills/autonomous-pdd/scripts/launch_container.py` — new
  `load_mistral_api_key()` validating in the order exists → regular file →
  mode 600 → readable → non-empty → single line → not a `KEY=VALUE`
  assignment (K1-K7, all exit 3); `os.environ["MISTRAL_API_KEY"] = key`;
  `--env MISTRAL_API_KEY` replaces `--env-file`; drop env.txt existence check;
  stale env.txt unlink; docstring exit-code text updated.
- `skills/autonomous-pdd/scripts/gen_container_config.py` — delete
  `write_env_file`/`write_private_file`/`check_env_placement`/`run_git` **and
  the then-unused `import subprocess`** (line 32; its only call site was
  `run_git` at 202-204, otherwise ruff F401 fails `make lint` — round-1
  finding 6); unlink stale `env.txt` on regen; docstring updated; never reads
  `MISTRAL_API_KEY`.

## 5. Explicitly untouched

`scripts/run_config.py`, `create_project.py`, `scaffold_pdd.py`, `setup.py`,
`build_image.py`, `run_manager.py`, `verdict.py`, `git_identity.py`,
`assets/Dockerfile`, `Makefile`, `.gitignore`, `skills/autonomous-pdd/.gitignore`,
`REUSE.toml`, `tests/skills/autonomous-pdd/lib.sh`,
`tests/skills/autonomous-pdd/fixtures/golden-run/`, `tests/run.sh`,
`tests/README.md`, and the root `avoid_env.txt_file.md` (historical input).
