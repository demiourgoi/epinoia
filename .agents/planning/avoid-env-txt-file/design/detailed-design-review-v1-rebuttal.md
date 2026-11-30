# Rebuttal — design review round 1 (avoid env.txt)

Review: `design/detailed-design-review-v1.md` (verdict: fix, 2 must fix,
3 should fix, 2 nice to have). Every finding was re-verified against the real
code and tests before deciding. Result: **7 accepted, 0 rejected.** The
pre-revision design is archived byte-identically as
`design/detailed-design-r1.md`.

## Finding 1 — Must fix: three launcher fixture homes never receive a key file — **Accept**

Verified: `test-autonomous-pdd.sh:1468` (`LAUNCH_XDG="$LAUNCH_DIR/xdg-home"`)
and `:1526` (`LAUNCH_SPARSE="$LAUNCH_DIR/sparse-home"`) are distinct fixture
homes whose launcher runs assert `assert_rc 0` (`:1478`, `:1535`), and the e2e
suite runs the launcher under `HOME="$E2E_HOME"` (`test-e2e-autonomous-pdd.sh:65,95`,
launch asserted `assert_rc 0` at `:155`) with a `mktemp` home holding only the
gitconfig. Since the launcher resolves `Path.home()/".mistral_key"`, each of
those launches would die with exit 3 before its identity/mount/report
assertions. The design now names every HOME the launcher runs under —
hermetic `LAUNCH_HOME`, `LAUNCH_XDG`, `LAUNCH_SPARSE`, and e2e `E2E_HOME` —
and states how each gets a mode-600 key file (fixture write in the three
hermetic homes; `install -m 600 "$HOME/.mistral_key" "$E2E_HOME/.mistral_key"`
in the e2e suite after the real-home prerequisite check), with the failure
fixtures varying the file in a dedicated keyless home.

## Finding 2 — Must fix: non-regular key file handled inconsistently — **Accept**

Verified: the Components bullet lumped "not a regular file" into the mode
check while the Error Handling matrix and the Testing Strategy pinned a
directory to the `cannot read` message; a directory with mode 0755 would exit
with the mode message under one section and `cannot read` under the others, so
no implementation satisfies all three. The design now uses one validation
order everywhere (Components, Data Models, Error Handling, Testing Strategy,
R2): **exists → regular file (`stat.S_ISREG`, else `cannot read …`) → mode
exactly 0600 → readable (`OSError` → `cannot read …`) → non-empty after
strip → single line**.

## Finding 3 — Should fix: R7's "mounted Vibe home never contains the key" is denied by the design's own residual list — **Accept**

Verified: the generated `config.toml` pins `log_level = "DEBUG"` (asserted by
the existing suite) and the knowledge base already records that Vibe DEBUG
logs may capture request details (`.agents/summary/review_notes.md:36`), and
Authorization headers carry the key, so an absolute "never" for the mounted
Vibe home is false. R7 is rescoped: no code path in this change writes the key
to disk and the only intentional on-disk copy is `~/.mistral_key`; the absolute
"never" is kept only for the paths this change controls (generator output,
docker argv, checkout, image layers, git history); Vibe's own DEBUG logging
stays the accepted, documented residual under R8. This also matches the
existing honesty guards (`assert_file_not_grep 'never exists inside the
container'` in the test suite).

## Finding 4 — Should fix: four documents stating the e2e prerequisite stay stale — **Accept**

Verified: `AGENTS.md:101` (convention 7), `tests/README.md:50-51`,
`.agents/summary/workflows.md:117`, and `.agents/summary/dependencies.md:78`
all say the autonomous-pdd e2e suite requires `MISTRAL_API_KEY`. After the
change the suite checks a mode-600 `~/.mistral_key` and never reads the
variable, so those lines would be false the same way convention 15 would be.
All four are added to the R10 impact list with the wording "Docker and a
mode-600 `~/.mistral_key`", and the design's earlier claim that convention 7
"stays true" is corrected (convention 7 must be reworded like convention 15).

## Finding 5 — Should fix: the single-line check misses the bare `MISTRAL_API_KEY=…` paste — **Accept**

Verified: current `README.md` tells the operator to put
`export MISTRAL_API_KEY=<key>` in `~/.mistral.env`; a migration paste of
`MISTRAL_API_KEY=AbCd…` (no `export`) is one non-empty line and passes the
design's validation, then fails as a 401 inside the unattended run. The
design now rejects the known-bad shape explicitly: a line matching
`^(export\s+)?MISTRAL_API_KEY\s*=` exits 3 with the existing "raw key as a
single line" message. Added identically to Components, Data Models, the Error
Handling matrix, and the Testing Strategy.

## Finding 6 — Nice to have: name the now-unused `subprocess` import — **Accept**

Verified: in `gen_container_config.py`, `import subprocess` (line 32) is used
only by `run_git` (lines 202-204), which the change deletes, so leaving the
import fails `ruff` (`make lint`). "and the now-unused `import subprocess`" is
added to the generator's deletion list.

## Finding 7 — Nice to have: pin the `env.txt` not-grep on `references.md` too — **Accept**

`skills/autonomous-pdd/references/references.md` is in the R10 impact list but
had no pinned assertion; the Testing Strategy now adds
`assert_file_not_grep 'env\.txt'` on it alongside `SKILL.md` and `README.md`.

## Changes made in the revision

- `design/detailed-design.md`: R2/R7/R9/R10 updated; Components, Data Models,
  Error Handling, and Testing Strategy now share the identical validation
  order and failure matrix; the generator deletion list includes
  `import subprocess`; the Testing Strategy names every launcher HOME and how
  each gets its key file; the impact list gains the four stale-prerequisite
  documents. Required sections and all three mermaid diagrams intact; the
  document remains self-contained.
- `idea-honing.md`: Q4 (validation order + `KEY=VALUE` rejection), Q8 (impact
  list + four documents), Q9 (all fixture homes) updated.
- `research/failure-modes-and-exit-contract.md`: matrix re-split per finding 2
  and the `KEY=VALUE` row added.
- `research/test-and-docs-impact.md`: fixture-home table and the four extra
  documents added; `references.md` not-grep pinned.
- `research/backwards-compatibility.md`: documentation inventory extended with
  the four stale-prerequisite lines.
