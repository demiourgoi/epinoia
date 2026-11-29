The GLM round-1 review (my findings) was fully accepted with a rebuttal. Now let me review the revised design and the ML4 round artifacts.
The rebuttals accept all findings and the design was revised. Let me read the final design end-to-end to verify the fixes landed correctly and check for new issues introduced.
Let me verify the entrypoint's vibe flags (`--trust`, `--output-dir`, `--agent`, `--add-dir`) against the Vibe CLI docs, since the entrypoint is new in this revision.
Let me check the repo for the `--add-dir` precedent the design relies on.
All round-1 findings were accepted and applied; I verified each fix in the revised design, checked the ML4 round's additional fixes, and validated the new entrypoint flags against the live Vibe CLI docs and the repo's own agent file. Here is the confirmation review (round 2).

---

**What this change does:** The `autonomous-pdd` design was revised to attend two design reviews (a GLM round — the previous ponytail review — and a Mistral Large 4 round), each with a full rebuttal accepting all findings. The revision touches the verdict grammar, the clone flag, commit scoping, container naming, git identity, the resume contract, publish commands, mount defaults, reviewer scoping, API-key handling, artifact revision naming, subagent limits, the `--add-dir` read grants, the union-of-permissions rule, and adds a baked entrypoint that starts the Manager automatically.

**Verification of round-1 fixes:** all 12 GLM findings and all 9 ML4 findings are incorporated as claimed in the rebuttals — I traced each one into the revised `detailed-design.md` (verdict grammar now accepts `Looks good. Ship.` plus the `Must fix` fallback; `git clone --no-local`; `git add -f` scoped to `{project_dir}` only; container-name sanitization; identity resolution in the clone with exit 3; the resume clause reconstructing phase from `git log`; publish commands including `remote set-url`; enumerated mount defaults with `~/.m2` rw; the design-review scoping mapping for `ponytail-review`; `--env-file` mode 600; `-r{J}` revision suffixes (already applied to this project's own artifacts); `max_subagents = 4` / `max_concurrent_subagents = 1`; `--add-dir` per `PDD_RO_PATHS` — which is a real repo precedent, `.vibe/agents/ponytail-reviewer.toml:2`; the entrypoint; the union rule). The rename `worktree_root` → `checkout_root` is complete and recorded in Appendix C as a rough-idea deviation.

## Must fix

Nothing.

## Should fix

1. **`--output-dir` is given a file path, but it takes a directory** (`design/detailed-design.md` R5 "Entrypoint")
   - **What this is:** The baked entrypoint runs the Manager with `--output-dir /home/agent/.vibe/export.json`.
   - **Problem:** The Vibe CLI docs define `--output-dir DIR` as the directory into which it writes an `export.json` file. Passing a path ending in `.json` makes Vibe create a *directory* named `export.json`, so the export lands in `/home/agent/.vibe/export.json/export.json` and the run-export step of the SOP report reads the wrong path.
   - **Fix:** `--output-dir /home/agent/.vibe`. One token.

2. **The API-key file is readable (and copyable) by every agent** (`design/detailed-design.md` R5/R6; Appendix A `--env-file` row)
   - **What this is:** `env.txt` (mode 600, contains `MISTRAL_API_KEY`) lives in the run directory, and the whole run directory is mounted read-write at `/home/agent/.vibe`.
   - **Problem:** Any agent can `cat /home/agent/.vibe/env.txt`; if one pastes the key into a debug note or config file under `/workspace`, the Manager commits it to the project branch. Appendix A's claim ("the file lives outside the checkout so it cannot leak into commits") is true for the file itself but ignores the copy channel. The mount is also unnecessary: the Docker CLI reads `--env-file` on the **host**, so the file never needs to exist inside the container.
   - **Fix:** Keep `env.txt` outside the mounted subtree (e.g. run dir holds `vibe/` mounted at `/home/agent/.vibe` and `env.txt` as an unmounted sibling). One layout change; the golden-file test for the run dir covers it.

## Nice to have

3. **Use `--prompt-file` instead of `--prompt "$(cat …)"`** (R5 "Entrypoint"). The Manager prompt is long, generated, and full of markdown with backticks and `$(...)`-prone text; command substitution inside the entrypoint is quoting-fragile and capped by the kernel argument limit. The CLI supports `--prompt-file PATH` in programmatic mode — one flag, no quoting.

**Verdict: fix 1 and 2 first.** Both are one-line changes to the same entrypoint/run-dir section; with them applied the design is complete and internally consistent — every requirement from the rough idea and all nine clarification answers is traceable into the design, the two review rounds are correctly preserved as `-v1` artifacts with the reviewed design kept at `-r1`, and the testing strategy now covers every fix added this round.

**Not checked:** Whether `--add-dir` accepts multiple entries and composes with the generated `config.toml` in a released Vibe version (the repo's own usage comment supports the pattern, but I did not run a live Vibe session to confirm).

**Verdict: fix 1 and 2 first, then ship.**

The design is solid — both review rounds' findings (21 total) were correctly incorporated, the artifact trail is clean, and the trust boundary is sound. But the two remaining findings should be fixed before implementation, because both will bite on the very first run:

1. **`--output-dir /home/agent/.vibe/export.json` is wrong** — the flag takes a directory, so Vibe will create a directory named `export.json`. The run export (token usage, cost, stop reason, subagent statuses) — the main artifact the operator uses to inspect a finished unattended run — ends up in the wrong place.
2. **`env.txt` with the API key is mounted into the container** — every agent can read it and paste it into a file the Manager then commits. Moving it out of the mounted subtree is a one-line layout change that closes a real secret-leak channel.

Both fixes are in the same section (R5 entrypoint / run-dir layout), take minutes to apply, and are covered by the existing test plan. Once they're in, there is nothing else blocking: **ship it.**

The one open caveat (not a blocker): `--add-dir` composition with the generated config hasn't been confirmed against a live Vibe version — worth a 5-minute smoke check during the E2E suite, which the design already budgets for.
