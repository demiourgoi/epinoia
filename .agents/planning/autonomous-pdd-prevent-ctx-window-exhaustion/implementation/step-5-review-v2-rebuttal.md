# Step 5 review (round 2) rebuttal

**Verdict addressed:** `Verdict: fix 1`. Both findings accepted and fixed;
none rejected.

## Must fix 1 — the pitfall taught a per-config bound the Manager does not enforce

Accepted. The review is right, and the failing case it gives (defaults,
`max_design_review_rounds = 5`, `max_review_rounds_per_reviewer = 3`: the
advanced config authors `v1`-`v5`, instance 1 retired after round 3, instance
2 writing `v4`/`v5`) is exactly what rule 3 does — the counter is per config,
retirement resets it, and a fresh instance continues the same loop. So a
limit bounds **one instance**, never one loop.

### What changed

The pitfall (`skills/autonomous-pdd/SKILL.md`, "Instance respawn limits are
parameters") now states the instance model and the continuation explicitly:

> Each limit bounds one **instance**, never one loop: when an instance has
> served its limit, the Manager retires it and a fresh instance of the same
> config continues that loop, so the loop budget is what bounds the total
> number of rounds. Under the default `max_review_rounds_per_reviewer` of 3,
> a 5-round design loop is served by an advanced-reviewer instance for rounds
> 1–3 and by a fresh instance for rounds 4–5.

The old clause ("each reviewer config serves at most
`max_review_rounds_per_reviewer` of them") is gone, and the review's
"two budget sets" nit is fixed in the same entry's sibling troubleshooting
section: the drift guard "cannot use two parameter sets".

### The wider sweep the review asked for

The review asked for "any other sentence teaching a per-loop cap, in
SKILL.md, README.md, or the knowledge base". Four more places used the config
— not the instance — as the unit, or stopped short of saying the loop
continues; all are fixed so the two manuals and the knowledge base teach one
model:

| File | Before | After |
| --- | --- | --- |
| `SKILL.md` parameters | "maximum review rounds one Reviewer **config** serves" | "one Reviewer **instance** serves … spawns a fresh instance of the same config …, which continues the same loop. The basic and advanced reviewers keep separate counters, so each retires on its own." |
| `SKILL.md` parameters | Coder entry did not say the loop continues | "… spawns a fresh Coder with empty context, which continues the same loop." |
| `README.md` parameter rows | "per Reviewer **config** … before it is respawned" / "per Coder instance before it is respawned" | "per Reviewer **instance** before it is retired and a fresh instance of the same config continues the loop" / "per Coder instance before it is retired and a fresh instance continues the loop" |
| `README.md` "Instance respawn" | "after `max_review_rounds_per_reviewer` review rounds a Reviewer **config** … is replaced" | "once a Coder/Reviewer **instance** has served … it is retired and a fresh instance of the same config takes over the same loop. A limit therefore bounds one instance, not one loop: the loop budgets bound the total, and the loop simply continues across respawns." |
| `.agents/summary/workflows.md` §9.3 | "retires … each Reviewer **config** … after `max_review_rounds_per_reviewer` review rounds" | "retires a Coder/Reviewer **instance** after … spawning a fresh instance of the same config … and continues the same loop; the loop budgets, not the respawn limits, bound the total rounds" |
| `.agents/summary/interfaces.md` env table | "(coding rounds per Coder, review rounds per Reviewer **config**)" | "(rounds one Coder or Reviewer **instance** serves before it is retired; the basic and advanced reviewers count separately)" |
| `.agents/summary/components.md` | "per-config counters" (silent on what the limit bounds) | "per-config counters (a limit bounds one instance, not a loop)" |

`data_models.md` needed no change: it names the two keys as "instance respawn
limits" and states no bound. No other file in the step's scope mentions the
limits.

### Proof that no per-loop cap survives

`rg -n -i 'at most|no more than|capped|cap the|limits the number|serves at
most|config serves|per config|per-config' skills/autonomous-pdd/SKILL.md
skills/autonomous-pdd/README.md
.agents/summary/{interfaces,data_models,workflows,components,codebase_info}.md`
returns five hits, none of them about run parameters: four skill-metadata
character limits and one validator description (`data_models.md`,
`interfaces.md`), and the new, correct `components.md` parenthetical "(a
limit bounds one instance, not a loop)". There are zero hits in `SKILL.md`,
`README.md`, and `workflows.md`. Every respawn-limit sentence now names an
instance as the bounded unit, and every one of them says the loop continues.

## Optional 2 — `codebase_info.md` planning-directory enumeration

Accepted and fixed rather than deferred: it is a one-line change in the same
`.agents/summary/` family the step already edited, which is the condition the
delegation set. `codebase_info.md` now reads "`.agents/planning/` holds …
`2026-11-26-mistral-vibe-cli/`, `autonomous-pdd/`, and
`autonomous-pdd-prevent-ctx-window-exhaustion/` (rough idea, idea honing,
research, design revisions and reviews, implementation plan and step
reviews, summary)". The review's alternative (defer to the run-end
knowledge-base refresh) is now moot; the directory is listed, so a future
reader inventorying `.agents/planning/` sees this branch's artifacts.

## Gates

Re-run after this file was written (the tree includes it):

- `.agents/skills/agent-sop-author/validate-skill.py skills/autonomous-pdd`
  → exit 0, 0 errors / 0 warnings (structural checks plus the Agent Skills
  specification pass). `SKILL.md` is 389 lines, under the suite's 500-line
  assertion.
- `tests/run.sh` (the `make test` recipes; `make` is absent in this sandbox)
  → `test-autonomous-pdd.sh` 836 tests / 0 failures,
  `test-validate-skill.sh` 31 / 0, `test-compute-diff.sh` 33 / 0,
  `test-run-review.sh` 87 / 0; `tests/test-install.sh` 42 of 54 on the
  recorded missing `make` (rc=127) — 1 of 5 suites failed, unchanged from
  every step since step 1. Live `--e2e` suites were not run (no Docker daemon,
  no Docker socket; the environment does carry `MISTRAL_API_KEY`, so Docker
  alone is the blocker — corrected in step 6 review round 3, the claim as
  originally written said no `MISTRAL_API_KEY`).
- `uvx --cache-dir /workspace/.local/uv-cache --from
  'reuse[charset-normalizer]' reuse lint` → exit 0, 287/287 files with
  copyright and licence information, REUSE 3.3 compliant. The plain `uvx
  reuse lint` still cannot start here (`NoEncodingModuleError`: no system
  `file` command), the sandbox gap recorded for steps 1-5.
- No Python changed, so the gates' Python leg is unaffected; nothing in
  `skills/autonomous-pdd/scripts` or the templates was touched by this
  round, so the golden fixtures stay byte-identical and were not
  regenerated.

## Nothing rejected

Both findings are fixed. No text was argued down: the review's diagnosis of
the pitfall matched rule 3 of the rendered Manager protocol
(`manager-prompt.md.tpl` retirement-before-delegation plus the counter reset),
and the correction states the same rule the templates enforce.
