# Rebuttal — step 6 review v1

Finding-by-finding response to `step-6-review-v1.md` (verdict `fix 1 first`).

1. **The design's `env.txt` security claims are overstated — one is false** —
   Accepted, and recorded. No logic change: the mechanism is what R5/R6
   specify, and the alternatives (a vault, mounting the key file) are worse
   or out of scope. The Step 6 notes now state the real boundary:
   `--env-file` values are copied into the container's environment, so the
   key is a process environment variable there (Vibe needs it to call the
   API) and appears in `docker inspect .Config.Env` to anyone with Docker
   access — who could also read it with `docker exec env`. The unmounted
   `env.txt` guarantees only that the key is never a **file** inside the
   container and never appears in the mounted run directory. Keeping the
   agents from copying it into a commit rests on the tool allowlists and the
   agent instructions, not on cryptography: `rg` is allowlisted and a shell
   command can read `/proc/self/environ`. The generator's module docstring,
   which repeated the old claim, now says this; the earlier Step 4 note's
   shorthand ("the API key never enters the container") is marked superseded
   in the same paragraph. Step 7's README is explicitly bound to this
   wording and will not repeat "never exists inside the container" or
   "stays out of `docker inspect` metadata".

2. **`check_installation` has no test** — Adopted. A new fixture copies the
   repository's `skills/` tree into the test workspace, removes `pdd`, and
   runs the copied `build_image.py` against the docker stub. It asserts exit
   3, the "skill installation is incomplete" message, the missing path in
   the error, and that no `docker build` was invoked. The suite is now 652
   checks.

Validation: `make test` passes (ruff check, ruff format check, mypy, and all
five hermetic suites), and `uvx reuse lint` passes.

All findings are addressed. If the round budget is to be used, a
`step-6-review-v2.md` confirmation is requested.
