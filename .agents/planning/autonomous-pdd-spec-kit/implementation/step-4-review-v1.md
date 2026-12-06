Reviewer: implementing agent (post-hoc ponytail review; not an independent
reviewer instance — see the summary's process note)

What this change does: step 4 ships the image recipe (`assets/Dockerfile`),
the container entrypoint (`run_workflow.py`), and the build/install scripts
(`build_image.py`, `setup.py`) plus the baked harness configs.

Findings: five, all from design review round 1, in this step's files —
the build failing on `mkdir /opt/specify-template` as the agent user
(round 1 finding 1, the only one that breaks a clean machine); the
entrypoint replacing the init-written `opencode.json` instead of merging
(finding 2); the exclude idempotence hole on mid-line mentions (finding 3);
the `FileNotFoundError` traceback when `specify` is missing (finding 4); and
the `shlex` wrapper in `setup.py` (finding 7). All fixed: root creates and
chowns the template directory before the agent-user `specify` steps; the
baked reviewer permissions merge over the existing opencode config; exclude
membership is per stripped line; `shutil.which("specify")` is checked up
front; `shlex` is a module-level import.

Checked after the fixes: the Dockerfile's COPY sources all exist in the
build context (the suite asserts each one); `build_image.py` still refuses
to build without the base image and names the sibling's `setup.py`;
`setup.py` still guards the sibling skill; the run-id derivation still
diffs the runs directory rather than parsing CLI output; the hermetic
suite's entrypoint group exercises the template copy, the harness-config
merge target, the exclude entries, and the run/resume decision with a
stubbed `specify` (95/95 green). Not checked: a real image build (no
Docker daemon in the review environment) — recorded in the summary.

Verdict: Ship.
