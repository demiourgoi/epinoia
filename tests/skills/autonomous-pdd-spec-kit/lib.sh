#!/usr/bin/env bash
# Fixture and helpers for the autonomous-pdd-spec-kit test suites. Sources the
# shared assertion helpers from ../../lib.sh and fixes the paths under test.

. "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"

SKILL_DIR="$REPO_ROOT/skills/autonomous-pdd-spec-kit"
SCAFFOLD="$SKILL_DIR/scripts/scaffold_pdd.py"
GEN_CONFIG="$SKILL_DIR/scripts/gen_container_config.py"
LAUNCH="$SKILL_DIR/scripts/launch_container.py"
BUILD_IMAGE="$SKILL_DIR/scripts/build_image.py"
RUN_WORKFLOW="$SKILL_DIR/scripts/run_workflow.py"
SETUP="$SKILL_DIR/scripts/setup.py"
DOCKERFILE="$SKILL_DIR/assets/Dockerfile"
WORKFLOW_YML="$SKILL_DIR/workflow/workflow.yml"
VALIDATOR="$REPO_ROOT/.agents/skills/agent-sop-author/validate-skill.py"

WORK_DIR="$REPO_ROOT/.local/autonomous-pdd-spec-kit-tests"
FIXTURES="$WORK_DIR/fixtures"

# stdout and stderr of the last run_split() call.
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

assert_out_grep() {
    local pattern="$1" desc="$2"
    if grep -qE -- "$pattern" "$OUT_FILE"; then
        ok "$desc"
    else
        fail "$desc"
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

# new_repo <dir>: a fresh repository on branch main with one committed file
# and a local identity.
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

# make_bin: create the stub binary directory and prepend it to PATH.
make_bin() {
    BIN="$WORK_DIR/bin"
    mkdir -p "$BIN"
    case ":$PATH:" in
        *":$BIN:"*) ;;
        *) PATH="$BIN:$PATH" ;;
    esac
    export PATH
}

# make_home: a fixture HOME with a valid mode-600 raw key file, so the
# launcher's key validation passes without touching the real home.
make_home() {
    HOME_DIR="$WORK_DIR/home"
    mkdir -p "$HOME_DIR"
    printf 'fixture-raw-key\n' > "$HOME_DIR/.mistral_key"
    chmod 600 "$HOME_DIR/.mistral_key"
    export HOME="$HOME_DIR"
}

# stub_docker <inspect-exit> <run-exit>: a docker stub that records argv and
# answers image inspect, container listing, and run with the given codes.
stub_docker() {
    INSPECT_EXIT=$1
    RUN_EXIT=${2:-0}
    cat > "$BIN/docker" <<STUB
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$WORK_DIR/docker.log"
case "\$1 \$2" in
    "image inspect") exit $INSPECT_EXIT ;;
    "ps -a") printf '' ; exit 0 ;;
    "run"*) exit $RUN_EXIT ;;
    *) exit 0 ;;
esac
STUB
    chmod +x "$BIN/docker"
}

# stub_specify: a specify stub that records argv, the Vibe model channels the
# entrypoint exports, and answers status/run/resume.
stub_specify() {
    cat > "$BIN/specify" <<STUB
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$WORK_DIR/specify.log"
printf 'VIBE_ACTIVE_MODEL=%s\n' "\${VIBE_ACTIVE_MODEL-}" >> "$WORK_DIR/specify.log"
printf 'SPECKIT_INTEGRATION_VIBE_EXTRA_ARGS=%s\n' "\${SPECKIT_INTEGRATION_VIBE_EXTRA_ARGS-}" >> "$WORK_DIR/specify.log"
case "\$1 \$2 \$3" in
    "workflow status"*) printf 'COMPLETED\n' ; exit 0 ;;
    "workflow run"*) printf 'started\n' ; exit 0 ;;
    "workflow resume"*) printf 'resumed\n' ; exit 0 ;;
    *) exit 0 ;;
esac
STUB
    chmod +x "$BIN/specify"
}
