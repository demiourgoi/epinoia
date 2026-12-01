#!/usr/bin/env bash
# Live end-to-end test for the autonomous-pdd skill: builds the image, runs
# the real SOP scripts against a tiny fixture repository, launches a real
# Manager container, and checks the resulting artifacts, review-file author
# lines, commits, verdicts, respawn log, and run export.
#
# This suite spends model tokens and needs Docker and a mode-600 ~/.mistral_key
# (no exported MISTRAL_API_KEY is read); it is discovered only with --e2e (see
# tests/run.sh). Prerequisites fail loudly; there is no silent skip.
#
# Tunables:
#   E2E_TIMEOUT_SECS    wall-clock bound for the Manager session (default 3600)
#   E2E_KEEP_CONTAINER  keep the container after the run (default 1; set 0 to remove)
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

E2E_TIMEOUT_SECS="${E2E_TIMEOUT_SECS:-3600}"
E2E_KEEP_CONTAINER="${E2E_KEEP_CONTAINER:-1}"
E2E_NAME=""
E2E_RUN=""

cleanup() {
    if [[ -n "$E2E_NAME" && "$E2E_KEEP_CONTAINER" != "1" ]]; then
        docker rm -f "$E2E_NAME" >/dev/null 2>&1 || true
    fi
    if [[ -n "$E2E_RUN" ]]; then
        rm -f "$E2E_RUN/env.txt"
    fi
}
trap 'cleanup; rm -f "$OUT_FILE" "$ERR_FILE"' EXIT

for TOOL in python3 git docker rg timeout ln; do
    if ! command -v "$TOOL" >/dev/null 2>&1; then
        echo "FAIL $TOOL is required for the autonomous-pdd e2e suite but not installed" >&2
        exit 1
    fi
done
if ! docker info >/dev/null 2>&1; then
    echo "FAIL the Docker daemon is not reachable; start Docker and retry" >&2
    exit 1
fi
if [[ ! -f "${HOME:-}/.mistral_key" ]]; then
    echo "FAIL ${HOME:-}/.mistral_key is missing; create it with an editor (one raw key line, from https://chat.mistral.ai/code/extensions, Advanced) and run: chmod 600 ${HOME:-}/.mistral_key" >&2
    exit 1
fi
if [[ ! -s "${HOME}/.mistral_key" ]]; then
    echo "FAIL ${HOME}/.mistral_key is empty; put the raw key in it as a single line" >&2
    exit 1
fi
# -L: the launcher's os.stat follows symlinks, so a key kept in a secret store
# and linked into ~/.mistral_key must pass here too; the target's mode counts.
MISTRAL_KEY_MODE="$(stat -Lc '%a' "${HOME}/.mistral_key")"
if [[ "$MISTRAL_KEY_MODE" != "600" ]]; then
    echo "FAIL ${HOME}/.mistral_key must have mode 600 (got 0${MISTRAL_KEY_MODE}); run: chmod 600 ${HOME}/.mistral_key" >&2
    exit 1
fi

echo "WARNING: the autonomous-pdd e2e suite runs a real PDD session and spends model tokens."

group "e2e: build the image"

run_split python3 "$BUILD_IMAGE"
assert_rc 0 "the image builds"
if [[ "$RC" -ne 0 ]]; then
    echo "FAIL the image build failed; fix it before the live run" >&2
    cat "$ERR_FILE" >&2
    finish
    exit 1
fi

# The hermetic suite rebuilds $WORK_DIR on every run. Keep e2e sessions in
# their own parent so a concurrent `make test` cannot delete the live mounts.
E2E_ROOT="$REPO_ROOT/.local/autonomous-pdd-e2e"
mkdir -p "$E2E_ROOT"
E2E_DIR="$(mktemp -d "$E2E_ROOT/e2e.XXXXXX")"
E2E_HOME="$E2E_DIR/home"
E2E_SOURCE="$E2E_DIR/source"
E2E_CHECKOUT="$E2E_DIR/checkout"
E2E_RUN="${E2E_CHECKOUT}.run"
E2E_BRANCH="e2e/tiny"
E2E_PROJECT="$E2E_CHECKOUT/.agents/planning/$E2E_BRANCH"
E2E_IDENTITY="$E2E_HOME/gitconfig"
E2E_LOG="$E2E_DIR/container.log"
E2E_LOG_CLEAN="$E2E_DIR/container-clean.log"
E2E_COMMITS="$E2E_DIR/commits.txt"
E2E_ENV_DUMP="$E2E_DIR/container-env.txt"
E2E_MOUNT_DUMP="$E2E_DIR/container-mounts.txt"
E2E_REFS="$E2E_DIR/refs"
mkdir -p "$E2E_HOME" "$E2E_REFS/dep-one" "$E2E_REFS/dep-two"
# The launcher runs under HOME="$E2E_HOME", so a key file has to be visible
# there too. Link it instead of copying it: R7 keeps the operator's key on disk
# exactly once, and $E2E_HOME sits inside this checkout, which the suite keeps
# for inspection. The launcher's os.stat follows the link and still enforces
# mode 600 on the target.
ln -s "$HOME/.mistral_key" "$E2E_HOME/.mistral_key"
printf 'reference one\n' > "$E2E_REFS/dep-one/README.md"
printf 'reference two\n' > "$E2E_REFS/dep-two/README.md"
git config --file "$E2E_IDENTITY" user.name "E2E User"
git config --file "$E2E_IDENTITY" user.email "e2e@example.com"

new_repo "$E2E_SOURCE"
cat > "$E2E_SOURCE/rough-idea.md" <<'IDEA'
# Rough idea: greeting helper

Add `hello.py` with a `greet(name)` function returning `Hello, <name>!`, and
`test_hello.py` with a unittest that checks `greet("Ada") == "Hello, Ada!"`.
Keep the change minimal and add no dependencies.
IDEA
git -C "$E2E_SOURCE" add rough-idea.md
git -C "$E2E_SOURCE" commit -qm "e2e fixture"

# -u MISTRAL_API_KEY: the key comes from the key file only, so an exported
# variable left over from the old workflow can neither satisfy the launch nor
# make the generator write an env.txt; the suite tests the documented path.
E2E_ENV=(env -u MISTRAL_API_KEY HOME="$E2E_HOME" XDG_CONFIG_HOME="$E2E_HOME/.config" \
    GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$E2E_IDENTITY")

group "e2e: SOP step 1 — project checkout"

run_split "${E2E_ENV[@]}" python3 "$CREATE_PROJECT" \
    --project-git-repo "$E2E_SOURCE" \
    --project-git-branch "$E2E_BRANCH" \
    --checkout-root "$E2E_CHECKOUT"
assert_rc 0 "create_project.py exits 0"
CHECKOUT_PRINTED="$(cat "$OUT_FILE")"
assert_eq "$E2E_CHECKOUT" "$CHECKOUT_PRINTED" "prints the checkout path"

group "e2e: SOP step 2 — PDD scaffold"

run_split "${E2E_ENV[@]}" python3 "$SCAFFOLD" \
    --checkout-root "$E2E_CHECKOUT" \
    --project-git-branch "$E2E_BRANCH" \
    --rough-idea-path "$E2E_SOURCE/rough-idea.md" \
    --project-git-repo "$E2E_SOURCE" \
    --max-design-review-rounds 1 \
    --max-impl-step-review-rounds 1 \
    --max-final-review-rounds 1 \
    --max-coding-rounds-per-coder 1 \
    --max-review-rounds-per-reviewer 1 \
    --read-only-mount-paths "$E2E_REFS/dep-one,$E2E_REFS/dep-two"
assert_rc 0 "scaffold_pdd.py exits 0"
assert_out_is "PDD project setup for $E2E_BRANCH" "prints the initial commit message"

run_split "${E2E_ENV[@]}" git -C "$E2E_CHECKOUT" add -A
assert_rc 0 "stages the scaffold"
run_split "${E2E_ENV[@]}" git -C "$E2E_CHECKOUT" add -f ".agents/planning/$E2E_BRANCH"
assert_rc 0 "forces the PDD project directory"
run_split "${E2E_ENV[@]}" git -C "$E2E_CHECKOUT" \
    commit -m "PDD project setup for $E2E_BRANCH"
assert_rc 0 "commits the scaffold"

group "e2e: SOP step 3a — run configuration"

run_split "${E2E_ENV[@]}" python3 "$GEN_CONFIG" \
    --checkout-root "$E2E_CHECKOUT" \
    --project-git-branch "$E2E_BRANCH" \
    --max-design-review-rounds 1 \
    --max-impl-step-review-rounds 1 \
    --max-final-review-rounds 1 \
    --max-coding-rounds-per-coder 1 \
    --max-review-rounds-per-reviewer 1 \
    --read-only-mount-paths "$E2E_REFS/dep-one,$E2E_REFS/dep-two"
assert_rc 0 "gen_container_config.py exits 0"
assert_exists "$E2E_RUN/vibe/config.toml" "writes the Vibe config"
# The key travels as --env MISTRAL_API_KEY, so the generator writes no key file
# beside the run directory (R6, R9).
assert_missing "$E2E_RUN/env.txt" "writes no key file beside the run"
assert_grep 'PDD_RO_PATHS.*/ro/dep-one,/ro/dep-two' "prints both read-only paths"

group "e2e: SOP step 3b — container launch"

run_split "${E2E_ENV[@]}" python3 "$LAUNCH" \
    --checkout-root "$E2E_CHECKOUT" \
    --project-git-branch "$E2E_BRANCH" \
    --project-git-repo "$E2E_SOURCE" \
    --max-design-review-rounds 1 \
    --max-impl-step-review-rounds 1 \
    --max-final-review-rounds 1 \
    --max-coding-rounds-per-coder 1 \
    --max-review-rounds-per-reviewer 1 \
    --read-only-mount-paths "$E2E_REFS/dep-one,$E2E_REFS/dep-two"
assert_rc 0 "launch_container.py exits 0"
# The launcher's contract: the key reaches the container as --env
# MISTRAL_API_KEY, and no key file is left beside the checkout afterwards.
assert_missing "$E2E_RUN/env.txt" "leaves no key file beside the run after launch"
E2E_NAME="$(sed -n 's/^Container: //p' "$OUT_FILE")"
if [[ -n "$E2E_NAME" ]]; then
    ok "the launcher reports the container name"
else
    fail "the launcher reports the container name"
fi
if [[ -z "$E2E_NAME" ]]; then
    echo "FAIL no container name; cannot continue the e2e run" >&2
    finish
    exit 1
fi
assert_grep 'mounted read-write at /workspace' "prints the live-mount caution"
assert_grep 'push -u origin' "prints the host-side push command"

group "e2e: Manager session"

echo "Manager container: $E2E_NAME (follow with: docker logs -f $E2E_NAME)"
echo "Waiting up to $E2E_TIMEOUT_SECS seconds for the session to finish..."
run_split timeout "$E2E_TIMEOUT_SECS" docker wait "$E2E_NAME"
assert_rc 0 "the Manager session wait completes"
# docker wait prints the container's exit code and itself exits 0, so the
# wait's status alone cannot prove the session succeeded.
assert_out_is "0" "the Manager session exits 0"
docker logs "$E2E_NAME" > "$E2E_LOG" 2>&1
docker inspect -f '{{range .Config.Env}}{{println .}}{{end}}' "$E2E_NAME" \
    2>/dev/null | grep -E '^(PDD_|MISTRAL_API_KEY=)' \
    | sed -r 's/^MISTRAL_API_KEY=.+$/MISTRAL_API_KEY=<set>/' > "$E2E_ENV_DUMP" || true
docker inspect -f '{{range .Mounts}}{{println .Destination}}{{end}}' "$E2E_NAME" \
    > "$E2E_MOUNT_DUMP" 2>/dev/null
sed -r 's/\x1B\[[0-9;]*[A-Za-z]//g' "$E2E_LOG" > "$E2E_LOG_CLEAN"

assert_file_grep 'starting pdd-manager in /workspace' "$E2E_LOG_CLEAN" \
    "the entrypoint starts the Manager"
assert_file_grep '2 read-only dirs' "$E2E_LOG_CLEAN" \
    "the entrypoint split PDD_RO_PATHS into two --add-dir grants"
if grep -Eq '^\{' "$E2E_LOG_CLEAN"; then
    ok "the Manager streamed JSON output"
else
    fail "the Manager streamed JSON output"
fi
assert_file_not_grep 'unrecognized arguments|unexpected argument|unknown option' \
    "$E2E_LOG_CLEAN" "the pinned CLI accepted the entrypoint flags"
assert_file_grep '^PDD_RO_PATHS=/ro/dep-one,/ro/dep-two$' "$E2E_ENV_DUMP" \
    "the container received both read-only paths"
# Both respawn limits travel with the other budgets: the container runs with
# 1 and 1, which is what forces real retirements in the live session.
assert_file_grep '^PDD_MAX_CODING_ROUNDS_PER_CODER=1$' "$E2E_ENV_DUMP" \
    "the container received the coding-round respawn limit"
assert_file_grep '^PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER=1$' "$E2E_ENV_DUMP" \
    "the container received the reviewer-round respawn limit"
# The launcher passes the key by name only, so the value proves the passthrough
# resolved; the dump keeps only its presence so no key lands on disk (R7).
assert_file_grep '^MISTRAL_API_KEY=<set>$' "$E2E_ENV_DUMP" \
    "the container received a non-empty MISTRAL_API_KEY"
assert_file_grep '^/ro/dep-one$' "$E2E_MOUNT_DUMP" \
    "mounts the first read-only reference"
assert_file_grep '^/ro/dep-two$' "$E2E_MOUNT_DUMP" \
    "mounts the second read-only reference"

group "e2e: PDD artifacts and review verdicts"

assert_exists "$E2E_PROJECT/summary.md" "writes summary.md"
assert_exists "$E2E_PROJECT/rough-idea.md" "copies the rough idea"
assert_exists "$E2E_PROJECT/design/detailed-design.md" "writes the design"
assert_exists "$E2E_PROJECT/implementation/plan.md" "writes the implementation plan"
assert_exists "$E2E_CHECKOUT/hello.py" "implements hello.py"
assert_exists "$E2E_CHECKOUT/test_hello.py" "adds the requested test"
assert_glob_nonempty "$E2E_PROJECT/design/detailed-design-review-v*.md" \
    "runs a design review"
assert_glob_nonempty "$E2E_PROJECT/implementation/step-*-review-v*.md" \
    "runs a step review"
assert_glob_nonempty "$E2E_PROJECT/summary-review-v*.md" "runs a final review"
assert_file_grep '^## PR summary' "$E2E_PROJECT/summary.md" \
    "appends the PR summary"

E2E_REVIEWS=0
E2E_SHIP=0
while IFS= read -r REVIEW; do
    E2E_REVIEWS=$((E2E_REVIEWS + 1))
    # C5 rule 2 reads each review file's reviewer config off its own first
    # line, which only the reviewer template's MUST makes true. This is the
    # one assertion that sees a review file a real model wrote: a live review
    # without the line sends the Manager back to the round-number split, so
    # the advanced reviewer can serve rounds its counter never sees.
    assert_first_line_is "$REVIEW" \
        "${REVIEW#"$E2E_PROJECT"/} names its reviewer config on the first line" \
        "Reviewer: pdd-reviewer-basic" "Reviewer: pdd-reviewer-advanced"
    run_split "$VERDICT" "$REVIEW"
    if [[ "$RC" -eq 0 && "$(cat "$OUT_FILE")" == "ship" ]]; then
        E2E_SHIP=1
    fi
done < <(find "$E2E_PROJECT" -type f -name '*review-v*.md' \
    ! -name '*-rebuttal.md' | sort)
if [[ "$E2E_REVIEWS" -gt 0 ]]; then
    ok "review files were parsed by verdict.py"
else
    fail "review files were parsed by verdict.py"
fi
if [[ "$E2E_SHIP" -eq 1 ]]; then
    ok "verdict.py approved at least one review"
else
    fail "verdict.py approved at least one review"
fi

group "e2e: respawn trace"

# C5 rule 7: the Manager records every retirement in summary.md, so the respawn
# protocol is observable in the artifacts and not only in the prompt. The
# architect's 1a→1b line is unconditional — the split is not budgeted — and it
# rides the design commit, so it must be in every live run.
assert_file_grep '^## Respawn log$' "$E2E_PROJECT/summary.md" \
    "records the respawn log section"
assert_file_grep '^- pdd-architect instance 1 retired after 1 round\(s\)$' \
    "$E2E_PROJECT/summary.md" "logs the architect 1a retirement"
# With both respawn limits at 1 the final review starts a fresh Coder and a
# fresh advanced reviewer (C5 rule 4), so those two lines are mandatory too.
# How many retirements came before decides their ordinals, so the patterns pin
# the config and the line format rather than a fixed ordinal.
assert_file_grep '^- pdd-coder instance [0-9]+ retired after [0-9]+ round\(s\)$' \
    "$E2E_PROJECT/summary.md" "logs the retired Coder"
assert_file_grep '^- pdd-reviewer-advanced instance [0-9]+ retired after [0-9]+ round\(s\)$' \
    "$E2E_PROJECT/summary.md" "logs the retired advanced reviewer"

group "e2e: commit grammar"

git -C "$E2E_CHECKOUT" log --format=%s > "$E2E_COMMITS"
assert_file_grep "^PDD project setup for $E2E_BRANCH$" "$E2E_COMMITS" \
    "commits the host scaffold"
assert_file_grep "^PDD design for $E2E_BRANCH$" "$E2E_COMMITS" "commits the design"
assert_file_grep '^PDD design review round 1$' "$E2E_COMMITS" \
    "commits the design review round"
assert_file_grep "^PDD implementation plan for $E2E_BRANCH$" "$E2E_COMMITS" \
    "commits the implementation plan"
assert_file_grep '^PDD implementation step 1$' "$E2E_COMMITS" \
    "commits the first implementation step"
assert_file_grep '^PDD code review step 1 round 1$' "$E2E_COMMITS" \
    "commits the step review round"
assert_file_grep '^PDD final review round 1$' "$E2E_COMMITS" \
    "commits the final review round"
assert_file_grep '^PDD summary update$' "$E2E_COMMITS" \
    "commits the summary update"

group "e2e: run export"

assert_exists "$E2E_RUN/vibe/export.json" "writes the run export"
run_split python3 -c \
    'import json, sys; json.load(open(sys.argv[1], encoding="utf-8"))' \
    "$E2E_RUN/vibe/export.json"
assert_rc 0 "the run export is valid JSON"
assert_file_grep '"vibe_version"' "$E2E_RUN/vibe/export.json" \
    "the export records the Vibe version"

echo
if [[ "$E2E_KEEP_CONTAINER" == "1" ]]; then
    echo "Container kept for inspection: $E2E_NAME"
fi
echo "Test workspace (kept for inspection): $E2E_DIR"
finish
