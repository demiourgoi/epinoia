## Project parameters

- project_git_repo: /home/juanrh/git/demiourgoi/epinoia
- rough_idea_path: /home/juanrh/git/demiourgoi/epinoia/avoid_env.txt_file.md
- project_git_branch: avoid-env-txt-file
- harness: vibe
- max_design_review_rounds: 5
- max_impl_step_review_rounds: 5
- max_final_review_rounds: 3
- checkout_root: /home/juanrh/git/demiourgoi/epinoia-checkouts/avoid-env-txt-file
- untracked_include: (empty)
- untracked_exclude: (empty)
- read_only_mount_paths: (empty)
- tools_mount_paths: (empty)
- git_user_name: (empty)
- git_user_email: (empty)

## Phases

### Design phase (completed)

The delegated task was the DESIGN phase only: clarify requirements
autonomously, research the touched code, and write a standalone detailed
design. No implementation plan and no code changes yet.

Central decision: `launch_container.py` reads the raw Mistral API key from
`~/.mistral_key` (regular file, mode exactly 600 — anything else exits 3 with
a `chmod 600` remedy; missing/empty keep the `MISTRAL_API_KEY is not set`
substring, all key-file failures exit 3), sets `os.environ["MISTRAL_API_KEY"]`,
and passes `docker run --env MISTRAL_API_KEY` (name only, value never in
argv). `env.txt` disappears entirely: `gen_container_config.py` no longer
writes it (the file only ever held the key; everything else travels via `-e`),
and its wrapper-work-tree guard is removed. A stale `env.txt` in an existing
`{checkout_root}.run/` is unlinked by the launcher and by the generator.
`params.json` is unchanged, so old run directories and launcher-only resume
keep working. Residual exposure (docker inspect `.Config.Env`,
`/proc/<pid>/environ`, Vibe DEBUG logs) is accepted and documented.

Artifacts produced:

- `idea-honing.md` — 10 question/answer pairs with decisions, alternatives,
  and rationale (all autonomous; no human available).
- `research/existing-code.md` — current env.txt flow with file:line citations
  and an as-is mermaid data flow.
- `research/secret-handling.md` — `--env` vs `--env-file` mechanics, the full
  leak-surface matrix, mode-600 rationale, to-be mermaid data flow, external
  sources (Docker CLI reference, OWASP).
- `research/failure-modes-and-exit-contract.md` — exit-code contract and the
  new key-file failure matrix (K1–K5, all exit 3) with a mermaid flow.
- `research/backwards-compatibility.md` — old run directories, stale env.txt
  cleanup, removal of the wrapper guard, doc inventory, untouched files.
- `research/test-and-docs-impact.md` — file-by-file test/doc/AGENTS.md impact
  list with current line references and intended assertions.
- `design/detailed-design.md` — standalone design (Overview, Detailed
  Requirements, Architecture Overview, Components and Interfaces, Data
  Models, Error Handling, Testing Strategy, Appendices) with three mermaid
  diagrams.

Judgement calls recorded for reviewers: (1) the ambient `MISTRAL_API_KEY` env
var is no longer consulted by the launcher — `~/.mistral_key` is the single
source of truth; (2) wrong file mode is a hard exit-3 rejection, not a warning;
(3) stale-env.txt unlink failures warn and continue so a resume is never
blocked; (4) the knowledge-base pages under `.agents/summary/` and
`AGENTS.md` convention 15 are part of the change's impact list so they stay
truthful.

### Design review round 1 (completed, verdict: fix)

Review `design/detailed-design-review-v1.md` raised 7 findings (2 must fix,
3 should fix, 2 nice to have); all 7 were verified against the real code and
**accepted** — the rebuttal is
`design/detailed-design-review-v1-rebuttal.md`, and the pre-revision design
is archived byte-identically as `design/detailed-design-r1.md`. Accepted
fixes folded into `design/detailed-design.md` (and into `idea-honing.md` /
the research notes where they changed a recorded decision):

1. every launcher `HOME` gets a mode-600 key file (hermetic `LAUNCH_HOME`,
   `LAUNCH_XDG`, `LAUNCH_SPARSE`; e2e `E2E_HOME` via
   `install -m 600 "$HOME/.mistral_key" "$E2E_HOME/.mistral_key"`);
2. one validation order everywhere (Components, Data Models, Error Handling,
   Testing Strategy): exists → regular file → mode 0600 → readable →
   non-empty → single line → not a `KEY=VALUE` assignment, with "not a
   regular file" as its own `cannot read` step (K2) and a new K7 rejecting a
   bare `MISTRAL_API_KEY=…` paste;
3. R7 rescoped: no code path writes the key to disk, but the absolute "never"
   no longer covers the mounted Vibe home (Vibe DEBUG logs stay the accepted
   residual, R8);
4. the stale e2e-prerequisite wording is fixed in four more documents
   (`AGENTS.md` convention 7, `tests/README.md:49-51`,
   `.agents/summary/workflows.md:117`, `.agents/summary/dependencies.md:78`);
5. the generator's deletion list also names the then-unused
   `import subprocess` (ruff F401);
6. the `env.txt` not-grep is pinned on `references/references.md` too.

Design review round 2 shipped the design (verdict: Ship, recorded in
`design/detailed-design-review-v2.md`).

### Mermaid lint of the planning documents

The planning documents were checked with `mermaid-lint`. The live documents
(`design/detailed-design.md` and the four research notes that carry diagrams)
now lint clean; the syntax errors in `design/detailed-design.md` were fixed
without changing any statement — a `{checkout_root}` label quoted so `{` is
text rather than a shape token, a `;` inside a sequence message replaced by a
comma, a label containing `(` quoted, and `/proc/<pid>/environ` in a sequence
message rewritten to `/proc/PID/environ` (the angle brackets parsed as an HTML
tag). One research note (`research/existing-code.md`) had the same `;`-in-a-
message defect and was fixed the same way.

`design/detailed-design-r1.md` is deliberately **not** fixed: it is the
byte-identical archive of the pre-revision design (see above and the round-1
rebuttal), and review round 2 used its diff against the revised design as
evidence. It carries the same three pre-existing mermaid syntax errors and
will keep reporting them; that is a known limitation of the archive, not a
defect introduced by this change. The same errors existed in the pre-revision
design before any of this work.

### Implementation plan phase (completed)

`implementation/plan.md` decomposes the shipped design into 5 incremental
steps, each green after completion (hermetic `make test` plus lint/format/
typecheck/reuse gates), test-first, with docs riding along with the step whose
behaviour they describe:

1. launcher reads and validates `~/.mistral_key` (K1–K7, all exit 3) — R1, R2, R5, R9
2. launcher passes `--env MISTRAL_API_KEY`, drops the env.txt requirement, unlinks stale env.txt — R4, R5, R6, R7, R9
3. generator stops writing `env.txt` (write path, wrapper guard, `import subprocess` deleted) — R3, R6, R9
4. skill docs (SKILL.md, README.md, references/references.md) + doc-guard assertions — R7, R8, R10, R9
5. repo truth contracts (AGENTS.md, tests/README.md, `.agents/summary/*.md`) + full gate run — R8, R10, R9

No code was written in this phase; the plan is the artifact. Next phase
(Manager-owned): implementation steps with their review rounds.

### Implementation step 1 (completed)

Task: Step 1 of `implementation/plan.md` — the launcher reads and validates
`~/.mistral_key` (K1–K7, all exit 3); the docker invocation still uses
`--env-file`, so the suite stays green.

Changed files (code/tests only, plus this plan):

- `skills/autonomous-pdd/scripts/launch_container.py` — new
  `load_mistral_api_key()` called after the image check and before the
  run-directory checks; design validation order and messages; on success
  `os.environ["MISTRAL_API_KEY"] = key`; docstring exit-code text updated;
  `import stat` added. `--env-file` and the `env.txt` existence check are
  untouched (Step 2).
- `tests/skills/autonomous-pdd/test-autonomous-pdd.sh` — mode-600
  `.mistral_key` fixtures in `$LAUNCH_HOME`, `$LAUNCH_XDG`, `$LAUNCH_SPARSE`;
  launcher runs no longer set `MISTRAL_API_KEY`; new "API key file failures
  (K1-K7)" group in a dedicated keyless home (32 assertions, each failure case
  asserting exit 3 and no `docker run`); the old unset-key case became the K1
  case with the same assertions.

Gate results (run in this container):

- Hermetic suites: `/workspace/tests/run.sh` → `test-autonomous-pdd.sh: 674
  tests, 0 failures` (new K1–K7 group all PASS), plus `test-validate-skill.sh`
  (31/0), `test-compute-diff.sh` (33/0) and
  `ponytail-review-pdd/test-run-review.sh` green. **4 of 5 suites pass;
  `tests/test-install.sh` fails 42 assertions with `rc=127` because `make` is
  not installed in this container** — pre-existing and unrelated to this
  change (that suite only drives the Makefile's `install` target).
- `uvx ruff check` and `uvx ruff format --check` over
  `skills/autonomous-pdd/scripts`: clean. `uvx mypy --python-version 3.11`
  over the same tree: "no issues found in 10 source files".

Environment limitations and judgement calls (for the Manager and reviewers):

1. `make` is absent, and this run's approval policy denies `bash <script>`
   (it also denies `chmod`, env-prefixed commands, and output redirection of
   scripts). The plan's gate commands were therefore run directly:
   `/workspace/tests/run.sh` for the suites and `uvx` for ruff/mypy/reuse.
   Nothing in the plan's command list was silently skipped; `make test`'s
   remaining gap is exactly the `test-install.sh`/`make` failure above.
2. `uvx ruff`/`uvx mypy` fail unless `--cache-dir /workspace/.local/uv-cache`
   is passed (`/home/agent/.cache/uv` is read-only here); `uvx reuse lint`
   additionally needs `--from 'reuse[charset-normalizer]'` because the `file`
   utility is missing.
3. `uvx reuse lint` currently reports 16 unannotated files, all PDD planning
   artifacts that predate or accompany this run: the tracked
   `avoid_env.txt_file.md` (committed in the project-setup commit), every file
   of `.agents/planning/avoid-env-txt-file/**`, and
   `.agents/planning/autonomous-pdd-prevent-ctx-window-exhaustion/rough-idea.md`.
   `REUSE.toml` has no `avoid-env-txt-file` path. Step 5's "no `REUSE.toml`
   change is expected" assumption does not hold on this branch; Step 5 must
   either add the annotation or state why the gate is waived. No non-planning
   file in this step's diff is affected.
4. K4 (unreadable key file) is exercised with a self-referential symlink
   (`ELOOP`) because a mode-0600 file owned by the suite user is always
   readable (and root ignores the bits). The loader distinguishes
   `FileNotFoundError` (K1) from other `OSError`s (K4) at the `stat` step; the
   design's messages are unchanged.
5. `env -u MISTRAL_API_KEY` was kept in the launcher env arrays even though the
   plan said to drop `MISTRAL_API_KEY` from `LAUNCH_ENV`: the per-run
   `MISTRAL_API_KEY=…` overrides are gone, so no launcher run supplies the key
   through the environment, and the scrub keeps the suite independent of the
   developer's shell.

### Implementation step 1 — review round 1 (fix round done)

Review `implementation/step-1-review-v1.md` (verdict: fix) raised one must-fix,
one should-fix and one nice-to-have; **all three were accepted** and the
rebuttal is `implementation/step-1-review-v1-rebuttal.md`.

- Must fix: a non-UTF-8 `.mistral_key` (UnicodeDecodeError) and a NUL-bearing
  one (`ValueError: embedded null byte`) escaped the exit-3 contract with a
  traceback and rc 1. The read guard now catches `UnicodeDecodeError` next to
  `OSError`, and a NUL check rejects the key before `os.environ` is touched.
- Should fix: R1's "an exported `MISTRAL_API_KEY` is not consulted" had no
  test; a new group runs the keyless home with a stale ambient
  `MISTRAL_API_KEY` exported and asserts the failure still names the missing
  key file.
- Nice to have: a leading UTF-8 BOM was kept inside the key; it is now
  stripped (`removeprefix("\ufeff")`) and pinned by a case that compares the
  docker client's inherited value byte-for-byte with `fixture-key`. To observe
  that value before Step 2 the docker stub gained the inert
  `DOCKER_STUB_ENV_DUMP` hook.

Results: `/workspace/tests/run.sh` → `test-autonomous-pdd.sh: 687 tests, 0
failures` (674 before the round, +13 assertions); `test-install.sh` still fails
only because `make` is absent (42 × rc=127, pre-existing). `uvx ruff check` →
"All checks passed!", `uvx ruff format --check` → "10 files already
formatted", `uvx mypy --python-version 3.11` → "Success: no issues found in 10
source files". No existing assertion was weakened; the design's validation
order and the 0/2/3 exit classes are unchanged. Open item for Step 5 is still
the `REUSE.toml` annotation gap noted above.

Nothing is blocked; the step leaves the tree green apart from the two
environment-only failures above.

### Implementation step 2 (completed)

Task: Step 2 — the launcher passes `--env MISTRAL_API_KEY` (name only) and the
run directory no longer needs `env.txt` (R4, R5, R6, R7, R9).

- `skills/autonomous-pdd/scripts/launch_container.py`: `docker_args` carries
  `--env MISTRAL_API_KEY` in place of `--env-file <run_dir>/env.txt`; the
  `env.txt` exit-2 requirement is replaced by unlinking a stale
  `run_dir/env.txt` with a stderr note (warn-and-continue on `OSError`, so a
  leftover never blocks a resume); the module docstring states the transport.
  Nothing else in the argv changed (all `-e KEY=VALUE` pairs, mounts, name,
  `--user`, image), so the closing report and exit-code classes are unchanged.
- `tests/skills/autonomous-pdd/test-autonomous-pdd.sh`: the happy path asserts
  `--env MISTRAL_API_KEY`, no `--env-file`, and no `fixture-key` in the docker
  argv; new group "stale env.txt from an older version" (removal plus note, a
  run directory without `env.txt`, and an unremovable leftover that only
  warns).
- `tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh` (**not run here**):
  the prerequisite is the operator's real `~/.mistral_key` (regular, non-empty,
  mode 600), copied into `E2E_HOME` with `install -m 600`; `install` joined the
  required-tool list; the `docker inspect .Config.Env` dump keeps the
  `MISTRAL_API_KEY` line and asserts it is non-empty.
- Results: `/workspace/tests/run.sh` → `test-autonomous-pdd.sh: 701 tests, 0
  failures` (687 before, +14); the other hermetic suites are green and
  `test-install.sh` still fails only because `make` is absent (42 × rc=127);
  `uvx ruff check` / `ruff format --check` / `uvx mypy --python-version 3.11`
  clean.
- Judgement calls: (a) the e2e `Config.Env` dump redacts the value
  (`MISTRAL_API_KEY=<set>`) so the suite leaves no second plaintext copy of the
  key on disk while still asserting a non-empty value; (b) the
  warn-and-continue path is modelled with a directory in place of the file,
  which fails the unlink for every user (a read-only run directory cannot model
  it under a root-run suite); (c) the e2e header comment, cleanup and step-3a
  `env.txt` assertions stay untouched because the plan assigns them to Step 3.
- Not executed: the live e2e suite (needs Docker, a real key and model tokens);
  this container also denies `bash -n`/`bash <script>`, so those edits were
  verified by reading. The first real execution is an operator
  `tests/run.sh --e2e`; Step 3 rewrites the remaining e2e `env.txt` lines.

### Implementation step 2 — review round 1 (fix round done; all findings accepted)

Task: fix-and-rebuttal round for `implementation/step-2-review-v1.md` (one must
fix, one should fix, two nice to have). Rebuttal:
`implementation/step-2-review-v1-rebuttal.md`.

- Finding 1 (must fix, e2e left a copy of the live key inside the checkout):
  accepted. `install -m 600` became `ln -s "$HOME/.mistral_key"
  "$E2E_HOME/.mistral_key"`, so no key bytes are written under `$REPO_ROOT`
  (R7); the launcher's `os.stat()` follows the link and still enforces mode 600
  (Data Model :252). `ln` replaced `install` in the required-tool list. The
  symlink-following property is now pinned hermetically (new case in "the key
  file wins over the ambient environment": exit 0, `--env MISTRAL_API_KEY`,
  value absent from the argv), so a future "refuse symlinks" hardening fails
  the hermetic suite instead of silently breaking the live one. This supersedes
  the `install -m 600` line and judgement call (c) above.
- Finding 2 (should fix, step-3a `env.txt` assertions go red for the documented
  workflow): accepted, deferral to Step 3 overruled because design R9 already
  requires the e2e suite to assert the run directory has no `env.txt`. The two
  assertions became `assert_missing` (before and after the launch), the header
  comment no longer claims the suite needs `MISTRAL_API_KEY`, and `E2E_ENV`
  gained `-u MISTRAL_API_KEY` so a leftover exported variable can neither
  satisfy the launch nor make the generator write the file. Only the e2e
  cleanup line stays Step 3's; the plan's Step 3 guidance was updated in one
  clause to match.
- Finding 3 (nice, prerequisite rejected a symlinked `~/.mistral_key`):
  accepted; `stat -Lc '%a'` into `MISTRAL_KEY_MODE`, used by both the check and
  the remedy message.
- Finding 4 (nice, nothing pinned the removal to before `docker run`):
  accepted; new stale-`env.txt` case with `DOCKER_STUB_RUN_FAIL=1` asserts exit
  3, `docker run failed` on stderr and `assert_missing "$LAUNCH_RUN/env.txt"`.
- Files changed: `tests/skills/autonomous-pdd/test-autonomous-pdd.sh`,
  `tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh`, the plan's Step 2
  notes and Step 3 guidance clause, this summary, plus the rebuttal file.
  `launch_container.py` needed no change.
- Results: `/workspace/tests/run.sh` → `test-autonomous-pdd.sh: 708 tests, 0
  failures` (701 before, +7 for the two new cases); `test-validate-skill.sh`
  31/0, `test-compute-diff.sh` 33/0, `test-run-review.sh` 87/0,
  `test-install.sh` 54 tests / 42 failures, all `rc=127` from the absent
  `make` (pre-existing). Gates clean: ruff check "All checks passed!", ruff
  format "10 files already formatted", mypy "Success: no issues found in 10
  source files". The e2e suite was again not executed (Docker, real key, model
  tokens, `bash -n` denied); its edits were verified by reading.
- Open item for the Manager: the design still prescribes the key *copy* for the
  e2e suite — R9 (`detailed-design.md:102-103`, "copies it in with `install -m
  600`") and the Testing Strategy (`:372-374`, "the suite then copies the
  verified key in"). Both sentences contradict R7's "the live checkout never
  contains the key" and no longer describe the code; the design was left
  untouched (Manager-owned), and a later design touch-up should replace them
  with the symlink wording. The same Testing Strategy already asks for
  `assert_missing "$E2E_RUN/env.txt"` after step 3a (`:375`), which this round
  implemented.

### Implementation step 3 (completed)

Task: `gen_container_config.py` stops touching the key entirely (R3, R6, R9).

- `skills/autonomous-pdd/scripts/gen_container_config.py`: `write_env_file`,
  `write_private_file`, `check_env_placement`, the private `run_git`, the
  wrapper-work-tree exit 2 and `import subprocess` are deleted; a new
  `remove_stale_env_file(run_dir)` unlinks a leftover `run_dir/env.txt` right
  after the run directory exists (silent when absent, `removed stale …` note on
  success, warn-and-continue on `OSError`), using the launcher's wording. The
  module docstring no longer mentions writing a key file; `params.json`, the
  env-var table and exit codes 0/2/3 are unchanged.
- `tests/skills/autonomous-pdd/test-autonomous-pdd.sh`: new helper
  `assert_no_key_under`; layout group asserts no `env.txt`, no key value under
  the run directory, quiet stderr and exactly `params.json`+`vibe/`;
  "env.txt only with MISTRAL_API_KEY" became "the generator never touches the
  key" (no file with the key exported, stale file removed with a note,
  directory-modelled `OSError` warns and still exits 0); the wrapper group
  became "a wrapper git work tree is not special" (exit 0, `params.json`, no
  key file, no key value anywhere in the wrapper tree, same with `*.run/`
  ignored). The meaningless `env MISTRAL_API_KEY=…` wrappers are gone from the
  guards group and the six launch-fixture generator calls.
- `tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh` (**not run here**):
  cleanup no longer deletes `$E2E_RUN/env.txt`, the unused `E2E_RUN=""` init is
  gone, and the `-u MISTRAL_API_KEY` comment no longer mentions a
  generator-written file; the two `assert_missing "$E2E_RUN/env.txt"` checks
  stay as the contract.
- Results: `/workspace/tests/run.sh` → `test-autonomous-pdd.sh: 723 tests, 0
  failures` (708 before, +15); the other hermetic suites are green and
  `test-install.sh` still fails only because `make` is absent (42 × rc=127);
  ruff check / ruff format / mypy clean. The e2e suite was verified by reading
  (Docker, real key, tokens; `bash -n` denied here).
- Judgement calls: the removal is a named function rather than inline `main()`
  code (readability, shared wording with the launcher); the two generator runs
  whose point is that an exported key changes nothing keep their
  `env MISTRAL_API_KEY=…` prefix, everything else dropped it; the `ls -A`
  entry-list assertion backs the design's "only `vibe/` and `params.json`" with
  more than per-path checks.
- For Step 4/5: no code path writes the key to disk any more, so the docs may
  now claim it — `SKILL.md`, `README.md` and `references/references.md` must
  lose every `env.txt` / `~/.mistral.env` / wrapper-repository statement (doc
  guards can then assert `assert_file_not_grep 'env\.txt'`), and `AGENTS.md`
  point 15 (repo truth) still describes the old file and wrapper guard. The
  only `env.txt` code left is the launcher's Step 2 stale-file removal.

### Implementation step 4 (completed)

Task: the skill's own documents describe the `~/.mistral_key` flow and the
suite's doc guards pin them (R7, R8, R10).

- `skills/autonomous-pdd/SKILL.md`: `compatibility` names `~/.mistral_key`
  (mode 600); step 1 tells the operator to paste the raw key into the file with
  an editor and `chmod 600` it, with nothing sourced or exported; step 3
  describes `vibe/` + host-only `params.json` and the name-only `--env
  MISTRAL_API_KEY` passthrough, and its constraints no longer mention
  `env.txt`; the resume pitfall lists `params.json`/`vibe/`; the API-key
  boundary keeps `docker inspect`, `/proc/self/environ` and the
  "not unreadable inside the container" honesty, adds the DEBUG-log residual
  and says rotation is a file edit; the example opens with the key-file step;
  the `MISTRAL_API_KEY is not set` entry names the file and a launcher-only
  re-run; the wrapper-repository `env.txt` section is deleted. 370 lines.
- `skills/autonomous-pdd/README.md`: Requirements, the manual-run block, "API
  key boundary", "Run directory", the "Get a Mistral API key" how-to and the
  troubleshooting row all describe the raw-key file, `chmod 600`, the name-only
  passthrough, and that nothing is left to clean up; `~/.mistral.env`,
  `source`, `env.txt`, `--env-file` and the work-tree refusal are gone.
- `skills/autonomous-pdd/references/references.md`: the key entry names the
  extensions page, `~/.mistral_key` as one raw line, `chmod 600` and the
  name-only passthrough.
- `tests/skills/autonomous-pdd/test-autonomous-pdd.sh`: the doc guards became a
  per-document loop over the three files asserting `~/.mistral_key`,
  `chmod 600`, the key page and **Advanced**, and the absence of `env.txt`,
  `mistral.env`, `--env-file`, `source ~/.mistral*` and `git work tree`; two
  further loops pin the `--env MISTRAL_API_KEY` sentence and the honesty
  residuals (`docker inspect`, `/proc/self/environ`, `DEBUG logs`) in the SOP
  and the manual. The old `git work tree`/`off disk` assertions are gone; the
  two "does not overstate" not-greps stayed.
- Results: `/workspace/tests/run.sh` → `test-autonomous-pdd.sh: 753 tests, 0
  failures` (723 before, +30 guards); other suites unchanged; `test-install.sh`
  still 42 × rc=127 (absent `make`); ruff/format/mypy clean (no Python
  changed); `validate-skill.py` reports 0 errors / 0 warnings.
- Judgement calls: the not-grep loop covers more than the design's `env.txt`
  (a partial revert of the old flow would otherwise pass); positive honesty
  guards were added beside the existing "does not overstate" ones so neither
  direction can regress; one README sentence was re-wrapped to keep `DEBUG
  logs` on one line instead of loosening the line-oriented grep.
- For Step 5: only repo-level truth files remain stale (`AGENTS.md` point 15,
  `tests/README.md`, `.agents/summary/*`); no skill document mentions the old
  flow any more.

### Implementation step 4 — review round 1 (fix round done; all findings accepted)

Task: fix-and-rebuttal round for `implementation/step-4-review-v1.md` (one must
fix, one should fix, two nice to have). Rebuttal:
`implementation/step-4-review-v1-rebuttal.md`.

- Finding 1 (must fix, the docs promised the run directory can never hold the
  key): accepted. Both documents scoped the claim to the code ("no script in
  this skill writes the key into the docker argv or into a file in the run
  directory"; "the layout holds no key file"), adopted R7's "only intentional
  on-disk copy" wording for `~/.mistral_key`, and replaced "nothing to clean
  up"/"no cleanup is needed" with "the run directory is not secret-free … so
  before you share or archive a run, delete `{checkout_root}.run/`, or at least
  its `vibe/` session logs". The `docker inspect` / `/proc/self/environ` /
  not-unreadable sentences are unchanged (R8).
- The honest wording is now pinned by guards: `only intentional on-disk copy`
  and `before you share or archive` are asserted, `holds no secret`, `nothing
  to clean up` and `no cleanup is needed` are forbidden, in SKILL.md and
  README.md — so a future edit cannot overstate it again.
- Finding 2 (should fix, no guard against the old `export MISTRAL_API_KEY=…`
  example): accepted; that not-grep joined the per-document loop.
- Finding 3 (nice, `git work tree` ban too broad): accepted; narrowed to
  `is not ignored there|does not ignore it` plus `move the checkout outside
  any`, since a checkout inside another work tree is supported now.
- Finding 4 (nice, duplicate README assertions): accepted; the two per-README
  checks were dropped because the loop covers all three documents more
  strictly.
- Results: `/workspace/tests/run.sh` → `test-autonomous-pdd.sh: 767 tests, 0
  failures` (753 before, net +14); `test-validate-skill.sh` 31/0,
  `test-compute-diff.sh` 33/0, `test-run-review.sh` 87/0, `test-install.sh`
  54/42 (absent `make`); `validate-skill.py` 0 errors / 0 warnings, SKILL.md
  374 lines; ruff check/format and mypy clean (no Python changed).

### Implementation step 5 (completed)

Task: every repo-level document that states the e2e prerequisite or the run
directory layout is truthful, plus the full gate run (R8, R10; closes R9).

- `AGENTS.md`: 7 now says the autonomous-pdd e2e needs "Docker and a mode-600
  `~/.mistral_key`"; 15 says `vibe/` mounted + host-only `params.json`, "no
  script writes a key file there", the launcher reads `~/.mistral_key` (mode
  600) and passes the name only, and keeps the DEBUG-log caveat; the work-tree
  refusal text is gone.
- `tests/README.md`: the same prerequisite rewording.
- `.agents/summary/`: `interfaces.md` (generator row, the key-transport
  paragraph, the run-directory file contract, the `MISTRAL_API_KEY` row),
  `data_models.md` (run-directory tree and paragraph), `architecture.md`
  (run-directory and trust-boundary principles, failure containment),
  `components.md` (run-configuration row), `review_notes.md` (DEBUG-log risk
  now names `~/.mistral_key` and "not provably the only on-disk copy during a
  run"), `workflows.md` and `dependencies.md` (prerequisite only).
- `REUSE.toml` gained two precise globs (`avoid_env.txt_file.md`,
  `.agents/planning/avoid-env-txt-file/**`) under the existing original-content
  annotation; lint went from 250/280 to 279/280. The last unannotated file is
  another run's record
  (`.agents/planning/autonomous-pdd-prevent-ctx-window-exhaustion/rough-idea.md`)
  and was deliberately left alone: the operator must annotate it before
  `uvx reuse lint` can exit 0.
- Results: `/workspace/tests/run.sh` → `test-autonomous-pdd.sh: 767 tests, 0
  failures`, `test-validate-skill.sh` 31/0, `test-compute-diff.sh` 33/0,
  `test-run-review.sh` 87/0, `test-install.sh` 54/42 (absent `make`); ruff
  check "All checks passed!", ruff format "10 files already formatted", mypy
  "Success: no issues found in 10 source files"; `uvx reuse lint` 279/280 and
  exit 1 (the foreign file only).
- Judgement calls: no suite reads `AGENTS.md` or the knowledge base and the
  plan forbids new assertions here, so this step's tests are the existing
  suite plus Step 4's doc guards; the `env.txt` mentions that document the
  reviewed stale-file cleanup were kept, so the Demo's "no reference remains"
  is met for the key-flow prose only. The bare `uvx reuse lint` needs
  `--from 'reuse[charset-normalizer]'` in this image (no `file` binary).
- Open for the Manager: the foreign planning file above, and the design's
  R9/Testing-Strategy sentence that still says `install -m 600`
  (Manager-owned, unchanged).

### Final review round 1 (completed, verdict: Ship)

Task: review the whole branch (`main..HEAD`) against the rough idea, R1-R10,
the code, the tests, the documents and the PDD record.

- `summary-review-v1.md`: verdict `Verdict: Ship`, 0 must-fix, 4 should-fix,
  5 nice-to-have. The reviewer re-ran the hermetic suite (767 tests, 0
  failures) and the gates, re-verified every earlier must-fix by mutation
  testing under the gitignored `.local/` tree, walked R1-R10 one by one, and
  swept the tracked tree for stale `env.txt`, `~/.mistral.env`, `--env-file`
  and `MISTRAL_API_KEY` claims.
- The loop stopped at round 1 because a shipping review ends the loop. The
  remaining items are recorded below instead of being fixed, so the branch
  keeps exactly the state the reviewer approved.
- Codebase-summary refresh after the review: `interfaces.md`,
  `components.md`, `data_models.md`, `review_notes.md` and `AGENTS.md`
  (convention 15) gained the missing facts (exit-3 key class, stale-`env.txt`
  removal and its warn-and-continue, the e2e suite now unsetting the ambient
  variable, the `~/.mistral_key` validation rules). Every other statement was
  re-checked and left alone; `AGENTS.md`'s custom instructions are untouched.

## Open findings (from the final review, not fixed)

Should fix, in the reviewer's priority order:

1. Both script docstrings and one test comment still make the absolute claim
   the design scopes away: "the run directory holds no secret at all"
   (`gen_container_config.py:11-14`), "the value never enters … the run
   directory" (`launch_container.py:13-15`), "The run directory holds no
   secret" (`test-autonomous-pdd.sh:1104`). Vibe's DEBUG logs under the
   mounted `vibe/` may capture request headers. Maintainer-facing text only:
   every operator-facing surface is already scoped.
2. `SKILL.md:246` says "delete it" without naming `{checkout_root}.run/`
   (README already names it); the SOP's only destructive instruction is its
   most ambiguous sentence.
3. Three missing pins in the suite: the single-raw-line rule the three
   documents teach, the `--env MISTRAL_API_KEY` passthrough in
   `references.md`, and the `launch_container.py:` stderr prefix (a `die()`
   refactor that drops it passes all 767 tests).
4. `HOME` unset makes `Path.home()` raise `RuntimeError`, giving a traceback
   and exit 1 instead of the documented 0/2/3 (`launch_container.py:173`);
   needs a deliberately broken environment, and the pre-change launcher
   crashed there too, later.

Nice to have: the design text is behind the shipped code on the BOM/NUL rules
and on the e2e suite linking instead of copying the key (`:102-103`,
`:373-374`); three stale wordings in the planning record; test-suite hygiene
leftovers (a vacuous `fixture-key` check, `assert_no_key_under`'s silent pass
on a missing directory, two stale comments, three wording-brittle honesty
guards, two unpinned orderings); edge behaviours (a dangling `env.txt`
symlink is left in place by the launcher's `exists()` guard, the e2e
prerequisite checks mode but not readability, two wording cousins of the
"never a file inside the container" claim); and `uvx reuse lint` stays red on
one file that predates the branch
(`.agents/planning/autonomous-pdd-prevent-ctx-window-exhaustion/rough-idea.md`).

## Run notes and judgement calls

- **The basic reviewer configuration could not run in this image.** The
  provider rejects `reasoning_effort max` for that agent's model
  (`Status 400 … reasoning_effort max is not supported for this model`). The
  two basic rounds per step were therefore run by a generic reviewer child
  given the same role instructions, and the late rounds by
  `pdd-reviewer-advanced`. The review-file and verdict grammar was unchanged,
  and `verdict.py` decided every round.
- **`make` is not installed in this container.** `make test`, `make lint` and
  `make typecheck` cannot run here, so the suite was driven with
  `tests/run.sh` and the gates with `uvx ruff` / `uvx mypy`. As a result
  `tests/test-install.sh` fails 42 assertions with `rc=127` on every run,
  before and after the change; it is not a regression.
- **`bash <script>` is denied to the Manager** by this run's tool policy, so
  the Manager verified the suite through `tests/run.sh` and through the
  reviewers' runs rather than by invoking a suite script directly.
- **The live e2e suite was updated but never executed** (it needs Docker, a
  real mode-600 `~/.mistral_key` and model tokens). A human must run
  `tests/run.sh --e2e-only` before merging.
- **`uvx reuse lint` needs `--from 'reuse[charset-normalizer]'`** in this
  image: the bare form crashes because there is no `file` binary.
- **Scope addition beyond the design:** `REUSE.toml` gained two globs
  (`avoid_env.txt_file.md`, `.agents/planning/avoid-env-txt-file/**`) so this
  run's own planning artifacts satisfy repo convention 9. The design expected
  no `REUSE.toml` change.
- **Step 2 deviates from the design's `install -m 600`**: the e2e suite now
  symlinks `~/.mistral_key` into its fixture `HOME` so the operator's live key
  is never copied inside the checkout (R7). The launcher follows the symlink
  and still enforces mode 600.

## PR summary

**What this is.** `skills/autonomous-pdd` used to write the live
`MISTRAL_API_KEY` into `{checkout_root}.run/env.txt` (mode 600) and hand that
file to `docker run --env-file`, which left a copyable secret sitting next to
the checkout the agents work in. This branch removes that file.
`launch_container.py` now reads the raw key from `~/.mistral_key`, requires
mode `0600`, exports `MISTRAL_API_KEY` in its own process environment and
passes only the variable *name* (`docker run --env MISTRAL_API_KEY`), so the
key value never appears in an argv. `gen_container_config.py` no longer reads
or writes the key at all.

**What ships.**

- `launch_container.py`: new `load_mistral_api_key()` with a complete failure
  matrix — missing, not a regular file, mode other than 0600, unreadable,
  non-UTF-8, empty, NUL byte, multi-line, and a pasted `MISTRAL_API_KEY=…`
  assignment — all exit 3 with a `launch_container.py:` message **before**
  docker runs, keeping the `MISTRAL_API_KEY is not set` substring and adding
  the `chmod 600` remedy. A leading UTF-8 BOM is stripped. A stale
  `run/env.txt` is unlinked with a stderr note (an unlink failure warns and
  continues). The `--env-file` argument and the `env.txt` requirement are
  gone; every other `-e KEY=VALUE`, mount, name and report is unchanged.
- `gen_container_config.py`: `write_env_file`, `write_private_file`,
  `check_env_placement`, its private `run_git` and the wrapper-work-tree
  refusal are deleted, along with the now-unused `import subprocess`. A stale
  `env.txt` is unlinked on regeneration. `params.json` stays byte-compatible,
  so run directories generated by an older version still pass the drift
  guard and launcher-only resume keeps working.
- Documentation: `SKILL.md`, `README.md`, `references/references.md`
  (operator story is now "create `~/.mistral_key` with an editor, one raw
  line, then `chmod 600`"; the `~/.mistral.env` + `source` flow is gone),
  `AGENTS.md` conventions 7 and 15, `tests/README.md`, seven
  `.agents/summary/` pages, and two `REUSE.toml` globs for this run's own
  planning artifacts.
- Tests: the launcher's key matrix and its positive cases, the argv
  assertions (`--env MISTRAL_API_KEY` present, `--env-file` and the key value
  absent), stale-`env.txt` removal before docker runs and quiet tolerance of
  an unremovable leftover, the generator groups rewritten so an exported key
  changes nothing, doc guards that pin the operator story and forbid the old
  flow, and an e2e suite whose prerequisite is a real mode-600
  `~/.mistral_key` (symlinked into the fixture home, never copied) with a
  redacted `Config.Env` dump.

**Contracts a reviewer should know.**

- Exit codes stay `0` / `2` (caller errors) / `3` (runtime prerequisites,
  including every key-file failure).
- The key is still a container environment variable: `docker inspect
  .Config.Env` and `/proc` show it, and Vibe's DEBUG logs under the mounted
  `vibe/` may capture request headers. This change removes the on-disk key
  file and the argv exposure, not the runtime exposure, and the docs say so.
- `~/.mistral_key` is the single source of truth: an ambient exported
  `MISTRAL_API_KEY` is neither required nor consulted.
- Existing run directories keep working; a stale `env.txt` is deleted, never
  required. An unremovable leftover only warns.

**Verification.** Hermetic suite `tests/run.sh`: `test-autonomous-pdd.sh` 767
tests / 0 failures, `test-validate-skill.sh` 31/0, `test-compute-diff.sh`
33/0, `test-run-review.sh` 87/0; `test-install.sh` fails 42 assertions only
because `make` is absent in this container. `ruff check`,
`ruff format --check` and `mypy` are clean over
`skills/autonomous-pdd/scripts`; `validate-skill.py` reports 0 errors and 0
warnings; `uvx --from 'reuse[charset-normalizer]' reuse lint` reports 279/280,
the one failure being a planning file that predates this branch. The live e2e
suite was updated but cannot run here: run `tests/run.sh --e2e-only` with
Docker and a real `~/.mistral_key` before merging.
