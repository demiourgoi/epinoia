#!/usr/bin/env bash
# Fixture and helpers for the autonomous-pdd test suites. Sources the shared
# assertion helpers from ../../lib.sh and fixes the paths under test.

. "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"

SKILL_DIR="$REPO_ROOT/skills/autonomous-pdd"
VERDICT="$SKILL_DIR/scripts/verdict.py"
CREATE_PROJECT="$SKILL_DIR/scripts/create_project.py"
SCAFFOLD="$SKILL_DIR/scripts/scaffold_pdd.py"
GEN_CONFIG="$SKILL_DIR/scripts/gen_container_config.py"
LAUNCH="$SKILL_DIR/scripts/launch_container.py"
BUILD_IMAGE="$SKILL_DIR/scripts/build_image.py"
RUN_MANAGER="$SKILL_DIR/scripts/run_manager.py"
SETUP="$SKILL_DIR/scripts/setup.py"
DOCKERFILE="$SKILL_DIR/assets/Dockerfile"
VALIDATOR="$REPO_ROOT/.agents/skills/agent-sop-author/validate-skill.py"
GOLDEN_RUN="$REPO_ROOT/tests/skills/autonomous-pdd/fixtures/golden-run"

# The suite rebuilds this workspace and keeps it afterwards for inspection,
# inside the repository's gitignored .local/ like the other skill suites.
WORK_DIR="$REPO_ROOT/.local/autonomous-pdd-tests"
FIXTURES="$WORK_DIR/reviews"

# stdout and stderr of the last run_split()/run_in_split() call. run() and
# run_in() keep merging both streams into OUT_FILE.
ERR_FILE="$(mktemp)"
trap 'rm -f "$OUT_FILE" "$ERR_FILE"' EXIT

run_split() {
    "$@" >"$OUT_FILE" 2>"$ERR_FILE"
    RC=$?
}

run_in_split() {
    local dir="$1"
    shift
    ( cd "$dir" && "$@" ) >"$OUT_FILE" 2>"$ERR_FILE"
    RC=$?
}

# assert_out_is <expected> <description>: exact content of $OUT_FILE (the
# combined streams for run(), stdout only for run_split()). verdict.py and
# create_project.py print only their result on stdout, so this asserts both
# the value and that no stray output leaked into it.
assert_out_is() {
    local want="$1" desc="$2" got
    got="$(cat "$OUT_FILE")"
    if [[ "$got" == "$want" ]]; then
        ok "$desc"
    else
        fail "$desc (got '$got', want '$want')"
    fi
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

assert_eq() {
    local want="$1" got="$2" desc="$3"
    if [[ "$want" == "$got" ]]; then
        ok "$desc"
    else
        fail "$desc (got '$got', want '$want')"
    fi
}

assert_files_eq() {
    local want="$1" got="$2" desc="$3"
    if diff -q "$want" "$got" >/dev/null 2>&1; then
        ok "$desc"
    else
        fail "$desc ($got differs from $want)"
        diff -u "$want" "$got" >&2 || true
    fi
}

assert_mode() {
    local want="$1" f="$2" desc="$3" got
    got="$(stat -c '%a' "$f" 2>/dev/null)"
    if [[ "$got" == "$want" ]]; then
        ok "$desc"
    else
        fail "$desc (mode '$got', want '$want')"
    fi
}

# assert_line_after <earlier> <later> <file> <desc>: the first line matching
# <later> must come after the first line matching <earlier>. This pins the
# Dockerfile's layer order (the Vibe install stays below the other tools).
assert_line_after() {
    local earlier="$1" later="$2" file="$3" desc="$4" earlier_line later_line
    earlier_line="$(grep -nE -- "$earlier" "$file" 2>/dev/null | head -n 1 | cut -d: -f1)"
    later_line="$(grep -nE -- "$later" "$file" 2>/dev/null | head -n 1 | cut -d: -f1)"
    if [[ -n "$earlier_line" && -n "$later_line" && "$later_line" -gt "$earlier_line" ]]; then
        ok "$desc"
    else
        fail "$desc (earlier=$earlier_line later=$later_line in $file)"
    fi
}

# first_line_is <file> <expected line>...: true when the file exists and its
# first line equals one of the expected lines. The reviewer template requires a
# review file's first line to be `Reviewer: <config>` and the Manager reads a
# round's author off that line, so the line itself is compared: a `Reviewer:`
# line anywhere further down is not the marker, and grepping the whole file
# would accept it.
first_line_is() {
    local f="$1" line want
    shift
    [[ -f "$f" ]] || return 1
    line="$(head -n 1 "$f" 2>/dev/null)"
    for want in "$@"; do
        [[ "$line" == "$want" ]] && return 0
    done
    return 1
}

assert_first_line_is() {
    local f="$1" desc="$2" first
    shift 2
    if first_line_is "$f" "$@"; then
        ok "$desc"
    else
        first="$(head -n 1 "$f" 2>/dev/null)"
        fail "$desc (first line '$first' in $f)"
    fi
}

# Pattern checks use bash glob semantics (the same character classes as the
# Vibe file-tool allowlists), not regular expressions.
assert_matches() {
    local value="$1" pattern="$2" desc="$3"
    if [[ "$value" == $pattern ]]; then
        ok "$desc"
    else
        fail "$desc (no match: $value vs $pattern)"
    fi
}

assert_not_matches() {
    local value="$1" pattern="$2" desc="$3"
    if [[ "$value" == $pattern ]]; then
        fail "$desc (unexpected match: $value vs $pattern)"
    else
        ok "$desc"
    fi
}

# new_repo <dir>: a fresh repository on branch main with one committed file
# and a local identity (a clone intentionally does not inherit it).
new_repo() {
    local dir=$1
    rm -rf "$dir"
    mkdir -p "$dir"
    git -C "$dir" init -q -b main
    git -C "$dir" config user.name "Fixture User"
    git -C "$dir" config user.email "fixture@example.com"
    printf 'tracked v1\n' > "$dir/tracked.txt"
    git -C "$dir" add tracked.txt
    git -C "$dir" commit -qm "initial"
}
