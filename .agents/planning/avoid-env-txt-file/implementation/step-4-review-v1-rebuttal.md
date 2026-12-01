# Step 4 review round 1 — rebuttal

All four findings are accepted. Nothing is rejected.

## Must fix

### 1. The documents still claim the run directory can never hold the key — **Accept**

The finding is right and the documents convict themselves: README `:218-219`
("`~/.mistral_key` is its only home, so there is nothing to clean up after a
run"), README `:228` ("the directory holds no secret at all") and SKILL `:243`
("no regeneration and no cleanup is needed") sat a few lines below the sentence
that says Vibe's DEBUG logs in the *mounted* run home may capture the request
headers, and that home is `{checkout_root}.run/vibe/`. R7 says the absolute
"never contains the key" holds for the generator's output and explicitly
excludes the mounted Vibe home, so the text promised exactly the residual this
change exists to make visible.

Changed (both documents, in the API-key-boundary sections and the run-directory
paragraphs):

- the claim is now scoped to the code: "No script in this skill writes the key
  into the docker argv or into a file in the run directory, and the launcher
  mounts no key file"; the run-directory paragraph says "The layout holds no key
  file" instead of "holds no secret at all".
- "nothing to clean up" / "no cleanup is needed" became "The run directory is
  not secret-free, though — its mounted `vibe/` home is where Vibe writes — so
  before you share or archive a run, delete `{checkout_root}.run/`, or at least
  its `vibe/` session logs." (README) and the equivalent sentence in SKILL.md.
- the honest replacement for the on-disk claim is now explicit: "`~/.mistral_key`
  is the only intentional on-disk copy of the key" (R7's own wording), followed
  by the rotation note.
- the `docker inspect .Config.Env`, `/proc/self/environ` and "Do not describe
  the key as unreadable inside the container" sentences are unchanged, as the
  review asked; SKILL's step-3 prose now says the value "never enters the
  docker argv and no script writes it into a file in the run directory".

I also took the review's suggestion to pin the honest wording, so an edit
cannot re-inflate the claim: the doc-guard loop asserts
`only intentional on-disk copy` and `before you share or archive` in SKILL.md
and README.md, and forbids `holds no secret`, `nothing to clean up` and
`no cleanup is needed` in both.

## Should fix

### 2. Nothing forbids the old `export MISTRAL_API_KEY=…` example — **Accept**

Correct: the guards covered `source ~/.mistral` but not the copied example line
the old SKILL.md opened with, so a partial revert that restored it would have
passed every assertion. Added `assert_file_not_grep 'export MISTRAL_API_KEY'`
inside the per-document loop; no document contains that string today (the
README's "no `MISTRAL_API_KEY` is exported" does not match it), so the guard
passes now and fails if the old example returns.

## Nice to have

### 3. The `git work tree` not-grep forbids a legitimate sentence — **Accept**

Fair: a checkout inside another git work tree is supported now, so the phrase
itself is no legitimate prohibition. The guard was narrowed to the refusal
wording that actually must not return — `is not ignored there|does not ignore
it` and `move the checkout outside any` — which drops the over-broad ban and
still catches either half of the deleted troubleshooting entry. (`.gitignore`
alone could not be used as the review floated: SKILL.md step 2 legitimately
tells the operator that non-PDD paths must respect `.gitignore`.)

### 4. Two README assertions are duplicated by the loop — **Accept**

Dropped `assert_file_grep 'chat\.mistral\.ai/code/extensions' "$SKILL_DIR/README.md"`
and `assert_file_grep 'Advanced' "$SKILL_DIR/README.md"`: the loop's
`chat\.mistral\.ai/code/extensions` and `\*\*Advanced\*\*` checks cover the README
and are stricter (they require the literal bolded button, and all three
documents instead of one), so nothing is lost.

## Verification

Hermetic suite `/workspace/tests/run.sh`: `test-autonomous-pdd.sh: 767 tests, 0
failures` (753 before; net +14 = +3 `export MISTRAL_API_KEY` guards, +3 from
splitting the over-broad work-tree guard, +10 honesty guards, −2 duplicated
README assertions), `test-validate-skill.sh` 31/0, `test-compute-diff.sh` 33/0,
`test-run-review.sh` 87/0, `tests/test-install.sh` 54 tests / 42 failures, all
`rc=127` from the absent `make` (pre-existing). `validate-skill.py` over
`skills/autonomous-pdd`: 0 errors, 0 warnings, Agents Skills spec validation
passed; SKILL.md is 374 lines (< 500). Gates: `uvx ruff check` "All checks
passed!", `uvx ruff format --check` "10 files already formatted", `uvx mypy
--python-version 3.11` "Success: no issues found in 10 source files" (no Python
changed in this round).
