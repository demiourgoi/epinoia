# Rebuttal — step 8 review v1

Finding-by-finding response to `step-8-review-v1.md` (verdict `fix 1 first`).

1. **The "Manager session exits 0" assertion does not check the session's
   exit code** — Accepted, and confirmed with the same probe: a container
   ending with `exit 3` makes `docker wait` print `3` on stdout while the
   command itself exits 0. The suite now keeps `assert_rc 0` for the
   wait/timeout command (`the Manager session wait completes`) and adds
   `assert_out_is "0"` on the printed value (`the Manager session exits 0`).
   A Manager that dies with Vibe's exit 2 or 3, or a wait killed by the
   wall-clock timeout, now fails the exit-code assertion instead of passing
   it vacuously. No other change; the live end-to-end run remains the open
   condition for Step 8.

Validation: the suite still passes `bash -n`, its prerequisite guard still
exits 1 with the key-page pointer in this keyless environment, `make test`
passes (five hermetic suites; the e2e suite is skipped without `--e2e`), and
`uvx reuse lint` passes. The live run requires `MISTRAL_API_KEY` and is the
supervised action that closes Step 8.

All findings are addressed. If the round budget is to be used, a
`step-8-review-v2.md` confirmation is requested after the live run.
