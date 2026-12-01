#!/usr/bin/env bash
# Hermetic tests for skills/lint-markdown/scripts/lint_markdown.py: argument
# guarding, the missing-npx failure, both linters wired to the file, and the
# exit status mapping. The linters themselves are stubbed behind `npx`, so no
# network is needed and no real linting happens.
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

BIN="$WORK_DIR/bin"
NPX_LOG="$WORK_DIR/npx.log"

rm -rf "$WORK_DIR"
mkdir -p "$BIN" "$WORK_DIR/docs"
printf '# Title\n\nBody.\n' > "$WORK_DIR/docs/sample.md"

# The npx stub records argv and delegates to the per-linter stub named after
# the package, so the assertions see exactly what each linter received.
cat > "$BIN/npx" <<STUB
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$NPX_LOG"
if [[ "\$1" == "-y" ]]; then shift; fi
case "\$1" in
    @mermaid-lint/cli) exec "$BIN/stub-mermaid-lint" "\$@" ;;
    markdownlint-cli2) exec "$BIN/stub-markdownlint" "\$@" ;;
    *) echo "unexpected package: \$1" >&2; exit 99 ;;
esac
STUB
chmod +x "$BIN/npx"

# Each linter stub prints a report naming itself and echoes its arguments,
# then exits with the STUB_*_EXIT variable (default 0).
make_stub() {
    cat > "$BIN/$1" <<STUB
#!/usr/bin/env bash
echo "$1-report \$*"
exit "\${$2:-0}"
STUB
    chmod +x "$BIN/$1"
}
make_stub stub-mermaid-lint STUB_MERMAID_EXIT
make_stub stub-markdownlint STUB_MARKDOWNLINT_EXIT

# lint_env runs the linter with the stub PATH; pass STUB_* overrides and the
# linter arguments after it.
lint_env() {
    : > "$NPX_LOG"
    run_split env PATH="$BIN:$PATH" NPX_LOG="$NPX_LOG" python3 "$LINTER" "$@"
}

group "arguments: usage and missing files"

: > "$NPX_LOG"
run_split env PATH="$BIN:$PATH" NPX_LOG="$NPX_LOG" python3 "$LINTER"
assert_rc 2 "no argument exits 2"
assert_err_grep 'usage: lint_markdown\.py <markdown_path>' "prints usage"

run_split env PATH="$BIN:$PATH" NPX_LOG="$NPX_LOG" python3 "$LINTER" --help
assert_rc 2 "--help exits 2 (usage only, nothing is linted)"

run_split env PATH="$BIN:$PATH" NPX_LOG="$NPX_LOG" python3 "$LINTER" \
    "$WORK_DIR/docs/missing.md"
assert_rc 2 "a missing file exits 2"
assert_err_grep 'markdown file not found' "names the missing file"

run_split env PATH="$BIN:$PATH" NPX_LOG="$NPX_LOG" python3 "$LINTER" \
    "$WORK_DIR/docs"
assert_rc 2 "a directory exits 2"

run_split env PATH="$BIN:$PATH" NPX_LOG="$NPX_LOG" python3 "$LINTER" a.md b.md
assert_rc 2 "a second argument exits 2"

if [[ -s "$NPX_LOG" ]]; then
    fail "argument errors never invoke npx"
else
    ok "argument errors never invoke npx"
fi

group "npx guard: reports a failure asking for npx"

mkdir -p "$WORK_DIR/no-npx"
ln -sf "$(command -v python3)" "$WORK_DIR/no-npx/python3"
run_split env PATH="$WORK_DIR/no-npx" python3 "$LINTER" \
    "$WORK_DIR/docs/sample.md"
assert_rc 2 "a PATH without npx exits 2"
assert_err_grep 'npx is required but was not found on PATH' "names npx"
assert_err_grep 'Install Node\.js' "asks the user to install Node.js"
assert_err_not_grep 'lint-markdown: OK' "does not report success without npx"

group "both linters run on the given file"

lint_env "$WORK_DIR/docs/sample.md"
assert_rc 0 "both linters passing exits 0"
assert_grep 'stub-mermaid-lint-report' "prints the mermaid-lint report"
assert_grep 'stub-markdownlint-report' "prints the markdownlint-cli2 report"
assert_err_grep 'mermaid-lint: linting' "announces mermaid-lint on stderr"
assert_err_grep 'lint-markdown: OK' "ends with an OK line on stderr"
assert_file_grep '^-y @mermaid-lint/cli mermaid-lint ' "$NPX_LOG" \
    "invokes npx -y @mermaid-lint/cli mermaid-lint"
assert_file_grep '^-y markdownlint-cli2 ' "$NPX_LOG" \
    "invokes npx -y markdownlint-cli2"
assert_file_grep 'mermaid-lint .*docs/sample\.md$' "$NPX_LOG" \
    "passes the file to mermaid-lint"
assert_file_grep 'markdownlint-cli2 .*/docs/sample\.md$' "$NPX_LOG" \
    "passes the file to markdownlint-cli2"
# The relative path resolves against the caller's working directory, so the
# documented repo-relative invocation reaches the right file.
assert_file_grep "mermaid-lint .*/docs/sample[.]md$" "$NPX_LOG" \
    "resolves the path from the current directory"
assert_file_grep "$(pwd -P)/.local/tests/lint-markdown/docs/sample\\.md$" \
    "$NPX_LOG" "resolves the path to an absolute one"

group "exit status: findings"

: > "$NPX_LOG"
run_split env PATH="$BIN:$PATH" NPX_LOG="$NPX_LOG" STUB_MERMAID_EXIT=1 \
    python3 "$LINTER" "$WORK_DIR/docs/sample.md"
assert_rc 1 "a mermaid-lint finding exits 1"
assert_err_grep 'lint-markdown: FAILED, fix the findings above' "says to fix"
assert_file_grep '^-y markdownlint-cli2 ' "$NPX_LOG" \
    "still runs markdownlint-cli2 after mermaid-lint fails"

: > "$NPX_LOG"
run_split env PATH="$BIN:$PATH" NPX_LOG="$NPX_LOG" STUB_MARKDOWNLINT_EXIT=1 \
    python3 "$LINTER" "$WORK_DIR/docs/sample.md"
assert_rc 1 "a markdownlint-cli2 finding exits 1"

group "exit status: a linter that cannot run"

: > "$NPX_LOG"
run_split env PATH="$BIN:$PATH" NPX_LOG="$NPX_LOG" STUB_MERMAID_EXIT=2 \
    python3 "$LINTER" "$WORK_DIR/docs/sample.md"
assert_rc 2 "a linter usage/IO error exits 2"
assert_err_grep 'mermaid-lint did not complete' "names the failed linter"
assert_err_grep 'lint-markdown: FAILED, a linter could not complete' \
    "does not report findings for a run that never happened"
assert_err_not_grep 'fix the findings above' \
    "does not call a tooling failure a finding"

: > "$NPX_LOG"
run_split env PATH="$BIN:$PATH" NPX_LOG="$NPX_LOG" STUB_MARKDOWNLINT_EXIT=3 \
    python3 "$LINTER" "$WORK_DIR/docs/sample.md"
assert_rc 2 "an unexpected linter exit code exits 2"

group "skill document"

assert_file_grep '^name: lint-markdown$' "$SKILL_MD" \
    "SKILL.md name matches the directory"
assert_file_grep 'npx -y @mermaid-lint/cli mermaid-lint' "$SKILL_MD" \
    "documents the mermaid-lint command"
assert_file_grep 'npx -y markdownlint-cli2' "$SKILL_MD" \
    "documents the markdownlint-cli2 command"
assert_file_grep 'You MUST report a failure and ask the user to install' \
    "$SKILL_MD" "requires reporting the missing npx"

finish
