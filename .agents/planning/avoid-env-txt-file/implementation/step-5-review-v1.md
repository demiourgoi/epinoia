# Step 5 review — round 1

Step 5 (repo-truth documents plus the full gate run) is committed as `f26c9e0`. I diffed all
twelve files, checked every edited sentence against the committed scripts and the Step 4 skill
documents, swept the tracked tree for `env.txt`, `~/.mistral.env`, `--env-file` and
`MISTRAL_API_KEY`, ran the suite, the Python gates, `validate-skill.py` and `reuse lint`, and
verified the REUSE/foreign-file claim against git history.

What I verified, and how:

- **Truth of the edits**: `AGENTS.md` 7/15, `tests/README.md` and the seven knowledge-base pages
  were checked against `launch_container.py` (reads `Path.home()/.mistral_key`, mode `0600`, argv
  `"--env", "MISTRAL_API_KEY"` at :547-548, only `run_dir/vibe` mounted at :303) and
  `gen_container_config.py` (never reads the key; unlinks a stale `env.txt`): no wrong message,
  exit code, path, layout or prerequisite. `AGENTS.md:109` keeps the residual honest: the key is a
  container environment variable, Vibe's DEBUG logs under `vibe/` may capture request headers, and
  an archived run directory must be treated as sensitive — it neither claims unreadability nor hides
  the exposure. It remains useful: run-dir layout, key path/mode, the name-only `--env` contract and
  the residual are all there.
- **Sweep**: `git grep -n` for the four patterns over the tracked tree. The current-truth surfaces
  (`AGENTS.md`, `tests/README.md`, `.agents/summary/*`, `skills/autonomous-pdd/*.md`) contain no
  stale prerequisite or layout claim. The remaining `env.txt` hits are the reviewed stale-cleanup
  text (`gen_container_config.py:14`/`:192`, `launch_container.py:493-505`, `interfaces.md:42`,
  `data_models.md:137`) and historical planning records (`.agents/planning/autonomous-pdd/**` and
  this run's design/plan), which are records rather than current truth. Two current docstrings still
  carry the old absolute claim (finding 1).
- **Knowledge base**: each edit stays within its page's purpose (principles in `architecture.md`,
  contracts in `interfaces.md`, the run-directory tree in `data_models.md`, the component table in
  `components.md`, prerequisites in `workflows.md`/`dependencies.md`, risks in `review_notes.md`).
  `review_notes.md:36` correctly moves the Vibe log into the mounted `vibe/logs/` subtree and says
  the key file is not provably the only on-disk copy during a run.
- **REUSE**: the two new globs (`avoid_env.txt_file.md`, `.agents/planning/avoid-env-txt-file/**`)
  sit in the existing original-content annotation with its MIT license and demiourgoi copyright; no
  other path changed. `uvx --cache-dir … --from 'reuse[charset-normalizer]' reuse lint` reports
  279/280 with only `.agents/planning/autonomous-pdd-prevent-ctx-window-exhaustion/rough-idea.md`
  missing. That file was added by `2dbb978`, an ancestor of this branch's project-setup commit
  `86f5141`, so the failure is pre-existing and outside this branch's diff; the 29 files this branch
  added (28 planning files plus the rough idea) are all covered.
- **Suite and gates**: `/workspace/tests/run.sh` → `test-autonomous-pdd.sh: 767 tests, 0 failures`,
  `test-install.sh` 54/42 all `rc=127` (absent `make`); `uvx ruff check` "All checks passed!",
  `uvx ruff format --check` "10 files already formatted", `uvx mypy --python-version 3.11` "no issues
  found in 10 source files"; `validate-skill.py` 0 errors / 0 warnings.

## Must fix

None.

## Should fix

1. The scripts' own docstrings still make the absolute run-directory claim that R7 excludes and that
   Step 4 removed from the user docs (`skills/autonomous-pdd/scripts/gen_container_config.py:14`;
   `skills/autonomous-pdd/scripts/launch_container.py:13-15`), and the wrapper test repeats it
   (`tests/skills/autonomous-pdd/test-autonomous-pdd.sh:1104`).
   - What is wrong: the generator docstring says "the run directory holds no secret at all"; the
     launcher docstring says "the value never enters the docker argv or the run directory"; the test
     comment says "The run directory holds no secret". The run directory contains the mounted
     `vibe/` home, and `review_notes.md:36` (changed in this step) says Vibe's DEBUG log there may
     capture request headers, so the key value can reach a file in that directory.
   - Why it matters: these are the code's own documentation for the next maintainer, and they assert
     exactly the thing R7 says is not covered — the same sentence Step 4's review round 1 made the
     documents drop. The step's sweep note says "Every hit was classified", but these kept the
     overclaim instead of the scoped truth.
   - Fix: reword to the scoped claim, as the documents do: "the generator writes no key file" and
     "the launcher passes the key by name and writes no key file; Vibe's DEBUG logs under the mounted
     `vibe/` home may capture the request headers". Change the test comment to "holds no key file".

## Nice to have

2. `.agents/summary/architecture.md:88` says "the key stays in the host's `~/.mistral_key` and
   travels by name", which reads as if the value never leaves the host; the same page (:109) and
   `review_notes.md:36` say the launcher and the container hold it in their environments. Say "on
   disk the key lives in `~/.mistral_key`; the launcher holds the value in its environment and only
   the variable name enters the `docker run` argv" so the principle does not contradict the two
   precise lines.
3. The sweep note (`implementation/plan.md:661-667`, and the matching judgement call in
   `summary.md:458-462`) says "Every hit was classified" but does not mention that the prior run's
   `.agents/planning/autonomous-pdd/**` still contains the old `env.txt`/`--env-file` design as
   history (nor this run's own design/plan). Add one sentence recording that these are historical
   PDD records left unchanged, so a later `git grep` does not look like an oversight.
4. `uvx reuse lint` still exits 1 (279/280) on the pre-existing foreign file, so the design's "must
   pass" and the step's Demo ("uvx reuse lint … exit 0") are not met. The waiver is documented and
   the failure is outside the branch's diff; if the operator wants the gate green, add
   `.agents/planning/autonomous-pdd-prevent-ctx-window-exhaustion/**` (or that single file) to the
   same original-content annotation, otherwise record the waiver as accepted.

The repo-truth edits are accurate, surgical and consistent with the code and the Step 4 documents;
the only remaining truthfulness gap is the two script docstrings and one test comment, which are
internal and easy to reword.

Verdict: Ship
