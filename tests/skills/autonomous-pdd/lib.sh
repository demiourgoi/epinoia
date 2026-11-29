#!/usr/bin/env bash
# Fixture and helpers for the autonomous-pdd test suites. Sources the shared
# assertion helpers from ../../lib.sh and fixes the paths under test.

. "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"

SKILL_DIR="$REPO_ROOT/skills/autonomous-pdd"
VERDICT="$SKILL_DIR/scripts/verdict.sh"

# The suite rebuilds this workspace and keeps it afterwards for inspection,
# inside the repository's gitignored .local/ like the other skill suites.
WORK_DIR="$REPO_ROOT/.local/autonomous-pdd-tests"
FIXTURES="$WORK_DIR/reviews"

# assert_out_is <expected> <description>: exact stdout+stderr content of the
# last run() call. verdict.sh prints nothing but the verdict on success, so
# this asserts both the value and that no stray output leaked into it.
assert_out_is() {
    local want="$1" desc="$2" got
    got="$(cat "$OUT_FILE")"
    if [[ "$got" == "$want" ]]; then
        ok "$desc"
    else
        fail "$desc (got '$got', want '$want')"
    fi
}
