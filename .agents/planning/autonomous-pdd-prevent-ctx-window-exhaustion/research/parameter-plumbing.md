# Research: parameter and configuration plumbing of an autonomous-pdd run

The exact chain from a host CLI flag to a rendered in-container template
placeholder, with file:line references (verified against the checkout at
research time), and the checklist of every place the two new parameters
(`max_coding_rounds_per_coder`, default 2; `max_review_rounds_per_reviewer`,
default 3) must be threaded.

## The chain (as it exists today for `max_design_review_rounds`)

```mermaid
sequenceDiagram
    participant H as Host agent / operator
    participant SC as scaffold_pdd.py
    participant GC as gen_container_config.py
    participant RC as run_config.py (shared)
    participant LC as launch_container.py
    participant DK as docker run
    participant RM as run_manager.py (entrypoint)
    participant V as vibe session
    participant T as rendered templates in {checkout}.run/vibe/

    H->>SC: --max-design-review-rounds 5 (scaffold_pdd.py:70)
    SC->>SC: render_summary writes "- max_design_review_rounds: 5" into<br/>{checkout}/.agents/planning/{branch}/summary.md (scaffold_pdd.py:87-107)
    H->>GC: --max-design-review-rounds 5 (gen_container_config.py:123)
    GC->>GC: values["max_design_review_rounds"] for {{placeholders}} (gen_container_config.py:355-364)
    GC->>T: render config.toml.tpl, agents/*.tpl, manager-prompt.md.tpl
    GC->>RC: run_env(...) emits PDD_MAX_DESIGN_REVIEW_ROUNDS=5 (run_config.py:53-73)
    GC->>GC: prints env-var table (gen_container_config.py:273-320)
    GC->>GC: writes {checkout}.run/params.json {"max_design_review_rounds": 5, …} (gen_container_config.py:398-404)
    H->>LC: same flags (launch_container.py:86-88)
    LC->>LC: check_generated_parameters compares flags vs params.json, refuses drift (launch_container.py:270-300)
    LC->>DK: docker run -e PDD_MAX_DESIGN_REVIEW_ROUNDS=5 … (via run_env, launch_container.py:437-446)
    DK->>RM: entrypoint reads PDD_CHECKOUT/PDD_RO_PATHS (run_manager.py:66-71)
    RM->>V: vibe --agent pdd-manager --prompt-file …/manager-prompt.md (run_manager.py:44-63)
    V->>T: reads rendered agent files; {{max_*}} placeholders already substituted by GC
```

Data-flow view of where a parameter value can live at each stage:

```mermaid
flowchart LR
    A[host CLI flag<br/>--max-*-rounds] --> B[summary.md<br/>## Project parameters]
    A --> C[params.json<br/>drift guard]
    A --> D[env var PDD_MAX_*<br/>docker run -e]
    A --> E[template placeholder {{max_*}}<br/>rendered into agents/ + manager-prompt.md]
    B & C & D & E --> F[in-container Manager/subagents<br/>read summary.md + rendered prompts]
    G[env.txt MISTRAL_API_KEY<br/>mode 600, unmounted] --> H[docker --env-file]
```

## Exact touch points (file:line)

| Stage | File | Lines |
| --- | --- | --- |
| CLI flags (add `--max-coding-rounds-per-coder`, `--max-review-rounds-per-reviewer`, `type=positive_int`, defaults 2 and 3) | `scripts/scaffold_pdd.py` | `parse_args` 70-72; `render_summary` values list 87-107 |
| same | `scripts/gen_container_config.py` | `parse_args` 123-125; `values` dict 355-364; `env_var_table` 273-320; `params` dict 398-404 |
| same | `scripts/launch_container.py` | `parse_args` 86-88; `check_generated_parameters` given-dict 282-288; `run_env(...)` call ~437-446 |
| env-var contract (add `PDD_MAX_CODING_ROUNDS_PER_CODER`, `PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER`) | `scripts/run_config.py` | `run_env` 53-73 |
| not touched (create_project.py takes no budgets) | `scripts/create_project.py` | `parse_args` 116-122 |
| templates: add `{{max_coding_rounds_per_coder}}` / `{{max_review_rounds_per_reviewer}}` | `harness/vibe/manager-prompt.md.tpl` (budgets at 20-24), `harness/vibe/agents/pdd-manager.toml.tpl` (budgets ~24-27, workflow mermaid), `pdd-architect.toml.tpl`, `pdd-coder.toml.tpl`, `pdd-reviewer.toml.tpl` (budgets in Basic context) | rendered per run; unknown placeholders are rejected by `render_template` (`gen_container_config.py:186-208`) |
| validation rule | all three scripts | `positive_int` (>= 1, else exit 2 via argparse) — same as existing budgets |
| golden fixtures that must be regenerated | `tests/skills/autonomous-pdd/fixtures/golden-run/{config.toml,manager-prompt.md,agents/*.toml}` | compared byte-for-byte by `test-autonomous-pdd.sh:781-789` |
| tests asserting the plumbing | `tests/skills/autonomous-pdd/test-autonomous-pdd.sh` | summary.md lines 611-638; params.json 771-778; env table 966-977; drift guard 1367-1384; template structure 905-963 |
| e2e | `tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh` | env dump grep, commit grammar, export.json |
| docs that must stay in sync | `skills/autonomous-pdd/SKILL.md` (Parameters, Steps 2-3 command lists), `skills/autonomous-pdd/README.md` (Parameters table), `.agents/summary/interfaces.md` (env var table ~265-267, script rows 42-44), `.agents/summary/data_models.md` (params.json fields ~138), `AGENTS.md` (rules 14-19 if the run contract changes) | |

## Checklist: threading the two new parameters

1. `scaffold_pdd.py`: two `add_argument` entries + two `render_summary`
   values → they appear in `summary.md` `## Project parameters`.
2. `gen_container_config.py`: two `add_argument` entries; two `values[...]`
   entries (template placeholders); two rows in `env_var_table`; two keys in
   `params`.
3. `run_config.py`: two entries in `run_env` (`PDD_MAX_CODING_ROUNDS_PER_CODER`,
   `PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER`).
4. `launch_container.py`: two `add_argument` entries; two fields in the
   `given` dict of `check_generated_parameters`; they flow into `run_env`.
5. Templates: `manager-prompt.md.tpl` + all four agent templates render the
   values and instruct the Manager when to respawn each agent config.
6. Docs: SKILL.md, README.md, `.agents/summary/interfaces.md`,
   `.agents/summary/data_models.md`.
7. Tests: hermetic assertions for defaults, validation, params.json, env
   table, drift guard, golden fixtures; e2e env-dump assertions.

Compatibility notes: all additions are optional-with-default, so old
invocations keep working; `params.json` gains fields, so pre-change run
directories are refused by the drift guard until `gen_container_config.py` is
re-run (the documented resume path); the commit grammar and the generated
config structure are unchanged.
