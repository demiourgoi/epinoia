# Step 2 review — round 3 rebuttal

Rebuttal to `step-2-review-v3.md` (`Verdict: fix 1`). The one finding is
accepted and fixed; nothing is rejected. Round 1's three optional findings
stay open, as that review (and this one) excluded them from the fix list.

## Finding 1 — the respawn-sentence count was case-sensitive

**Accepted.** The fourth occurrence count, added in round 2, is now
case-insensitive:

`tests/skills/autonomous-pdd/test-autonomous-pdd.sh:1091`

```sh
assert_eq 1 "$(grep -ciE 'respawn the coder after' "$RENDERED")" \
```

The review proposed `[Rr]espawn the Coder after`; I applied the same idea
one step wider, because the character class covers only two of the four
spellings a second home can take. `grep -i` covers all of them with a
smaller pattern:

| form of the duplicated sentence | proposed `[Rr]…Coder` | shipped `-i` |
| --- | --- | --- |
| `Respawn the Coder after …` (new sentence, the review's case) | caught | caught |
| `respawn the Coder after …` (lowercase continuation) | caught | caught |
| `Respawn the coder after …` (lower-cased proper noun) | missed | caught |
| `RESPAWN THE CODER AFTER …` (heading capitals) | missed | caught |

The comment above the counts
(`tests/skills/autonomous-pdd/test-autonomous-pdd.sh:1075-1084`) now states
why the pattern is case-insensitive: the bullet it would be appended to ends
with a period, so the natural prose form of that mistake opens a new
sentence. The other three counts and the labelled-bullet count keep their
exact-case patterns on purpose — they pin their anchor text verbatim; only
the unlabelled clause count is the catch-all, so it is the one that must be
blind to spelling.

No template changed, so the golden fixtures are untouched and still match a
fresh render byte for byte.

## Proof that the fixed guard fails for the reason it claims

Suite: `tests/run.sh` → `test-autonomous-pdd.sh` **761 tests, 0 failures**
with the final pattern, including all six
`… homes the respawn sentence once` assertions. That is also the "no
legitimate current text trips it" check: with `-i` every one of the six
rendered files counts exactly 1.

Mutations (template mutated, suite run, template restored; `git diff` on the
template empty afterwards, fixtures untouched, so the mutated file's golden
comparison fails as well in each run):

1. **Capitalized duplicate — the review's failing case.** The design's
   sentence appended as a new sentence after `final {{max_final_review_rounds}}
   rounds.` in `manager-prompt.md.tpl` (`Respawn the Coder after
   {{max_coding_rounds_per_coder}} coding round(s) and each Reviewer config
   after …`). Result: `761 tests, 2 failures` — the golden comparison plus
   `manager-prompt.md homes the respawn sentence once (got '2', want '1')`.
   Every other assertion passed, including
   `manager-prompt.md homes the Respawn limits bullet once` and both
   `renders the … respawn limit` greps — so the round-2 hole the review
   demonstrated is closed and no other guard is doing the work.
2. **Lower-case duplicate** (the round-2 mutation's form, re-run against the
   shipped pattern): same appended text with a lower-case `respawn`.
   Result: identical — `761 tests, 2 failures`, the same
   `manager-prompt.md homes the respawn sentence once (got '2', want '1')`
   plus the golden comparison, and the other five files' counts still pass.
3. **Spellings the review's proposal would still miss**, checked with the
   real pattern semantics (`re.IGNORECASE`, i.e. `grep -i`) on the freshly
   rendered clean `manager-prompt.md`: clean file = 1; adding
   `Respawn the coder after …` = 2; adding `RESPAWN THE CODER AFTER …` = 2;
   adding a heading `## Respawn the Coder after …` = 2. (Python's `re`
   stands in for `grep -i` here: this session's approval callback denies
   `grep`/`bash` invocations outside the suite, which is also why the two
   end-to-end cases above went through the suite rather than a shell grep.)

## Gates after the fix

- `tests/run.sh` (the `make test` recipe; `make` is absent in this sandbox):
  `test-autonomous-pdd.sh` **761 tests, 0 failures**; `test-validate-skill.sh`
  31/0, `test-compute-diff.sh` 33/0, `test-run-review.sh` 87/0; the only
  failing suite remains `test-install.sh` (42/54, `make: command not found`,
  the recorded sandbox gap).
- `uvx ruff check`, `uvx ruff format --check`, `uvx mypy --python-version
  3.11` over `skills/autonomous-pdd/scripts`: clean (no Python changed this
  round).
- Fresh `gen_container_config.py` render with the golden argument set:
  byte-identical to `tests/skills/autonomous-pdd/fixtures/golden-run/`
  (`filecmp`: no differing, extra or missing entries).

No review file was edited; the change touches only the test suite and the
plan/summary artifacts.
