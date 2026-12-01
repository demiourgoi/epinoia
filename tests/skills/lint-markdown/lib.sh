#!/usr/bin/env bash
# Fixture and helpers for the lint-markdown test suite. Sources the shared
# assertion helpers from ../../lib.sh, adds the split-stream variants the
# script's stdout/stderr contract needs, and fixes the paths under test.

. "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"

SKILL_DIR="$REPO_ROOT/skills/lint-markdown"
LINTER="$SKILL_DIR/scripts/lint_markdown.py"
SKILL_MD="$SKILL_DIR/SKILL.md"

# The suite keeps its workspace underneath the shared one for inspection.
WORK_DIR="$WORK_DIR/lint-markdown"

# stdout and stderr of the last run_split() call. run() keeps merging both
# streams into OUT_FILE.
ERR_FILE="$(mktemp)"
trap 'rm -f "$OUT_FILE" "$ERR_FILE"' EXIT

run_split() {
    "$@" >"$OUT_FILE" 2>"$ERR_FILE"
    RC=$?
}

assert_err_grep() {
    local pattern="$1" desc="$2"
    if grep -qE -- "$pattern" "$ERR_FILE"; then
        ok "$desc"
    else
        fail "$desc"
    fi
}

assert_err_not_grep() {
    local pattern="$1" desc="$2"
    if grep -qE -- "$pattern" "$ERR_FILE"; then
        fail "$desc"
    else
        ok "$desc"
    fi
}
