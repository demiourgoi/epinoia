# Rebuttal — final review v2

Finding-by-finding response to `summary-review-v2.md` (verdict
`fix 1 and 2 first`). All three findings are accepted and applied.

1. **`log_level = "DEBUG"` is a new config key that no live session has run
   with** — Accepted; validated against the pinned CLI. `vibe config schema`
   (Vibe 3.1.5, the version the image pins) reports
   `/properties/log_level` as
   `{"anyOf": [{"type": "string"}, {"type": "null"}], "default": null,
   "title": "Log Level"}`: the key is a recognized top-level property and
   `DEBUG` is schema-valid, so the "rejected or spelled differently" failure
   mode is closed. The schema accepts any string, so it does not by itself
   prove the logger honors `DEBUG`; the performance analysis's "most verbose
   documented level" and a live session remain the behavioral confirmation.
   The result is recorded in the plan's new "Post-implementation correction:
   DEBUG logging" section and in the performance analysis's "Logging change"
   section (whose suite count is updated to the current 646).

2. **The shell-expansion prohibition covers only the Manager** — Accepted.
   Added the bullet to the Shell Rules of `pdd-architect.toml.tpl`,
   `pdd-coder.toml.tpl`, and `pdd-reviewer.toml.tpl` (both reviewer
   instances render from the same template), generalizing the
   verdict-script-specific sentence to "Read exit statuses from the tool
   result; never append `echo "exit=$?"`". Regenerated the four golden agent
   files; the golden comparison pins the new bullet, so no separate
   assertion was added and the suite stays at 646 checks.

3. **The Manager's outside-workdir reads are known friction** — Adopted
   (nice-to-have). Added the bullet to `manager-prompt.md.tpl`'s Shell
   rules: the Vibe home is runtime configuration, never project state — do
   not read or list it, because it is generated per run and each attempt is
   denied outside the workdir and costs a turn. Regenerated the golden
   `manager-prompt.md`; the golden comparison pins it.

Validation: `vibe config schema` (3.1.5) confirms `log_level` as above;
the hermetic autonomous-pdd suite passes (646 checks, 0 failures);
`uvx reuse lint` passes. The live E2E run was not re-executed — the schema
check is the review's accepted alternative for finding 1 — so the
behavioral confirmation of `DEBUG` logging remains the next live run.
