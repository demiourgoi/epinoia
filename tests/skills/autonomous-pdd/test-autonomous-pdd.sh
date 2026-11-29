#!/usr/bin/env bash
# Hermetic tests for skills/autonomous-pdd/scripts/verdict.sh: the verdict
# grammar that gates every review loop. No network, no model calls.
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

rm -rf "$WORK_DIR"
mkdir -p "$FIXTURES"

group "approval: explicit Verdict: Ship line"

cat > "$FIXTURES/ship.md" <<'EOF'
What this change does: Adds a helper and a test.

Verdict: Ship.
EOF
run "$VERDICT" "$FIXTURES/ship.md"
assert_rc 0 "Verdict: Ship exits 0"
assert_out_is ship "prints ship"

cat > "$FIXTURES/ship-bold.md" <<'EOF'
What this change does: Adds a helper.

**Verdict: Ship.**
EOF
run "$VERDICT" "$FIXTURES/ship-bold.md"
assert_rc 0 "bold Verdict: Ship exits 0"
assert_out_is ship "prints ship with markdown bold"

cat > "$FIXTURES/ship-lower.md" <<'EOF'
verdict: SHIP.
EOF
run "$VERDICT" "$FIXTURES/ship-lower.md"
assert_rc 0 "verdict line is case-insensitive"
assert_out_is ship "prints ship regardless of case"

printf 'Verdict: Ship.\r\n' > "$FIXTURES/ship-crlf.md"
run "$VERDICT" "$FIXTURES/ship-crlf.md"
assert_rc 0 "CRLF review exits 0"
assert_out_is ship "prints ship for a CRLF file"

group "approval: no-findings ending"

cat > "$FIXTURES/looks-good.md" <<'EOF'
What this change does: Adds a helper.

Looks good. Ship.
I checked the callers and the tests.
EOF
run "$VERDICT" "$FIXTURES/looks-good.md"
assert_rc 0 "Looks good. Ship. exits 0"
assert_out_is ship "prints ship for the no-findings ending"

group "fix: explicit Verdict: fix line"

cat > "$FIXTURES/fix.md" <<'EOF'
What this change does: Adds a helper.

Verdict: fix 1 and 3 first.
EOF
run "$VERDICT" "$FIXTURES/fix.md"
assert_rc 0 "Verdict: fix exits 0"
assert_out_is fix "prints fix"

group "fix: numbered findings under a Must fix heading, no verdict line"

cat > "$FIXTURES/must-fix-heading.md" <<'EOF'
What this change does: Adds a helper.

## Must fix

1. **Crash on empty input**
2. **Wrong exit code**
EOF
run "$VERDICT" "$FIXTURES/must-fix-heading.md"
assert_rc 0 "numbered findings under a Must fix heading exit 0"
assert_out_is fix "prints fix for the Must fix fallback"

cat > "$FIXTURES/must-fix-label.md" <<'EOF'
What this change does: Adds a helper.

- **Must fix:** Bugs.
1. **Crash on empty input**
   - **Problem:** It crashes on empty input.
   - **Fix:** Guard the call.
EOF
run "$VERDICT" "$FIXTURES/must-fix-label.md"
assert_rc 0 "the reviewer's bold Must fix label exits 0"
assert_out_is fix "prints fix for the bold group label"

cat > "$FIXTURES/should-fix-only.md" <<'EOF'
What this change does: Adds a helper.

- **Must fix:** Nothing.
- **Should fix:** Tests.
1. **No test for the empty-input branch.**
EOF
run "$VERDICT" "$FIXTURES/should-fix-only.md"
assert_rc 1 "Should fix findings without a verdict line exit 1"
assert_grep "no approval or fix verdict" "explains the missing signal"

group "precedence"

cat > "$FIXTURES/ship-and-fix.md" <<'EOF'
Verdict: Ship.
Verdict: fix 1 first.
EOF
run "$VERDICT" "$FIXTURES/ship-and-fix.md"
assert_rc 0 "a contradictory review exits 0"
assert_out_is fix "an explicit fix verdict wins over an explicit ship verdict"

cat > "$FIXTURES/ship-and-must-fix.md" <<'EOF'
Verdict: Ship.

## Must fix

1. **Crash on empty input**
EOF
run "$VERDICT" "$FIXTURES/ship-and-must-fix.md"
assert_rc 0 "an explicit ship verdict with Must fix findings exits 0"
assert_out_is ship "an explicit ship verdict wins over the Must fix fallback"

cat > "$FIXTURES/looks-good-and-must-fix.md" <<'EOF'
Looks good. Ship.

## Must fix

1. **Crash on empty input**
EOF
run "$VERDICT" "$FIXTURES/looks-good-and-must-fix.md"
assert_rc 0 "a no-findings line with Must fix findings exits 0"
assert_out_is fix "a Must fix finding wins over the no-findings ending"

group "off-format verdict lines do not count"

cat > "$FIXTURES/indented-verdict.md" <<'EOF'
    Verdict: Ship.

## Must fix

1. **Crash on empty input**
EOF
run "$VERDICT" "$FIXTURES/indented-verdict.md"
assert_rc 0 "an indented verdict line with Must fix findings exits 0"
assert_out_is fix "an indented (quoted) Verdict: Ship does not override the fallback"

cat > "$FIXTURES/bulleted-verdict.md" <<'EOF'
- Verdict: Ship.

## Must fix

1. **Crash on empty input**
EOF
run "$VERDICT" "$FIXTURES/bulleted-verdict.md"
assert_rc 0 "a bulleted verdict line with Must fix findings exits 0"
assert_out_is fix "a bulleted Verdict: Ship is not a verdict"

cat > "$FIXTURES/quoted-verdict.md" <<'EOF'
> Verdict: Ship.

## Must fix

1. **Crash on empty input**
EOF
run "$VERDICT" "$FIXTURES/quoted-verdict.md"
assert_rc 0 "a blockquoted verdict line with Must fix findings exits 0"
assert_out_is fix "a blockquoted Verdict: Ship is not a verdict"

printf '    Verdict: Ship.\n' > "$FIXTURES/indented-only.md"
run "$VERDICT" "$FIXTURES/indented-only.md"
assert_rc 1 "an off-format verdict alone exits 1"

group "no signal and missing files"

printf 'What this change does: Adds a helper.\n' > "$FIXTURES/no-signal.md"
run "$VERDICT" "$FIXTURES/no-signal.md"
assert_rc 1 "a review with no signal exits 1"
assert_grep "no approval or fix verdict" "explains the missing signal"

run "$VERDICT" "$FIXTURES/does-not-exist.md"
assert_rc 1 "a missing review file exits 1"
assert_grep "review file not found" "names the missing file"

printf 'Verdict: Shipping next week.\n' > "$FIXTURES/shipping.md"
run "$VERDICT" "$FIXTURES/shipping.md"
assert_rc 1 "a Verdict: Shipping line is not an approval"

group "guards"

run "$VERDICT"
assert_rc 2 "no arguments exits 2"
assert_grep "Usage: verdict\.sh" "no arguments prints usage"

: > "$FIXTURES/empty.md"
run "$VERDICT" "$FIXTURES/empty.md"
assert_rc 1 "an empty review exits 1"

echo
echo "Test workspace (kept for inspection): $WORK_DIR"
finish
