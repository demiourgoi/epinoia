#!/usr/bin/env bash
# Hermetic tests for the autonomous-pdd helper scripts: the verdict grammar
# that gates every review loop (verdict.py), the project-checkout script
# (create_project.py), the PDD project scaffold (scaffold_pdd.py), the run
# configuration generator and container launcher, and the image build and
# container entrypoint. No network, no model calls.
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

group "approval: reviewer author line does not change the verdict"

# The reviewer template requires `Reviewer: pdd-reviewer-…` as the review
# file's first line (C5 rule 2 counts each round for the config that line
# names), so the verdict parser has to be blind to it in both directions: it
# must not hide a ship, and it must not read a fix round as a ship.
cat > "$FIXTURES/ship-authored.md" <<'EOF'
Reviewer: pdd-reviewer-basic
What this change does: Adds a helper.

Verdict: Ship.
EOF
run "$VERDICT" "$FIXTURES/ship-authored.md"
assert_rc 0 "an author line before a ship verdict exits 0"
assert_out_is ship "prints ship with the reviewer author line"

cat > "$FIXTURES/fix-authored.md" <<'EOF'
Reviewer: pdd-reviewer-advanced
What this change does: Adds a helper.

Verdict: fix 1 and 3 first.
EOF
run "$VERDICT" "$FIXTURES/fix-authored.md"
assert_rc 0 "an author line before a fix verdict exits 0"
assert_out_is fix "prints fix with the reviewer author line"

# The e2e suite asserts that marker on the review files a live model writes,
# and it can only run where Docker and the model are. These cases exercise the
# same predicate hermetically: the live shape passes, and a file without the
# line — or with it anywhere but first — does not, because the Manager reads
# the first line only and would otherwise fall back to the round-number split.
assert_first_line_is "$FIXTURES/ship-authored.md" \
    "the author-line check accepts a live-shaped review file" \
    "Reviewer: pdd-reviewer-basic" "Reviewer: pdd-reviewer-advanced"

cat > "$FIXTURES/markerless.md" <<'EOF'
What this change does: Adds a helper.

Verdict: Ship.
EOF
if first_line_is "$FIXTURES/markerless.md" \
    "Reviewer: pdd-reviewer-basic" "Reviewer: pdd-reviewer-advanced"; then
    fail "the author-line check rejects a review without the line"
else
    ok "the author-line check rejects a review without the line"
fi

cat > "$FIXTURES/body-authored.md" <<'EOF'
What this change does: Adds a helper.

Reviewer: pdd-reviewer-basic

Verdict: Ship.
EOF
if first_line_is "$FIXTURES/body-authored.md" \
    "Reviewer: pdd-reviewer-basic" "Reviewer: pdd-reviewer-advanced"; then
    fail "the author-line check ignores a line below the first one"
else
    ok "the author-line check ignores a line below the first one"
fi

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

cat > "$FIXTURES/must-fix-no-space.md" <<'EOF'
##Must fix

1. **Crash on empty input**
EOF
run "$VERDICT" "$FIXTURES/must-fix-no-space.md"
assert_rc 1 "a Must fix heading without a space is not a heading"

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
assert_grep "Usage: verdict\.py" "no arguments prints usage"

: > "$FIXTURES/empty.md"
run "$VERDICT" "$FIXTURES/empty.md"
assert_rc 1 "an empty review exits 1"

# --- create_project.py -----------------------------------------------------

CP_DIR="$WORK_DIR/create-project"
mkdir -p "$CP_DIR" "$WORK_DIR/home/.config"
: > "$WORK_DIR/gitconfig-empty"
printf '[user]\n\tname = Host User\n\temail = host@example.com\n' > "$WORK_DIR/gitconfig-host"
# File-protocol submodules (the hermetic submodule fixture) need the explicit
# allow; otherwise modern Git rejects the submodule clone.
printf '[protocol "file"]\n\tallow = always\n' >> "$WORK_DIR/gitconfig-host"
printf '[user]\n\tname = Config Name\n' > "$WORK_DIR/gitconfig-name-only"
printf '[user]\n\temail = config@example.com\n' > "$WORK_DIR/gitconfig-email-only"

# Git reads no identity from the developer's machine: no system config, no
# home config, and an explicit (empty or host) global config per case.
NO_ID_ENV=(env GIT_CONFIG_NOSYSTEM=1 HOME="$WORK_DIR/home" XDG_CONFIG_HOME="$WORK_DIR/home/.config" GIT_CONFIG_GLOBAL="$WORK_DIR/gitconfig-empty")
HOST_ID_ENV=(env GIT_CONFIG_NOSYSTEM=1 HOME="$WORK_DIR/home" XDG_CONFIG_HOME="$WORK_DIR/home/.config" GIT_CONFIG_GLOBAL="$WORK_DIR/gitconfig-host")
NAME_ONLY_ENV=(env GIT_CONFIG_NOSYSTEM=1 HOME="$WORK_DIR/home" XDG_CONFIG_HOME="$WORK_DIR/home/.config" GIT_CONFIG_GLOBAL="$WORK_DIR/gitconfig-name-only")
EMAIL_ONLY_ENV=(env GIT_CONFIG_NOSYSTEM=1 HOME="$WORK_DIR/home" XDG_CONFIG_HOME="$WORK_DIR/home/.config" GIT_CONFIG_GLOBAL="$WORK_DIR/gitconfig-email-only")

group "create_project.py: fresh clone"

CP_SRC="$CP_DIR/fresh-src"
CP_DEST="$CP_DIR/fresh-dest"
new_repo "$CP_SRC"
git -C "$CP_SRC" checkout -qb feature/existing
printf 'branch content\n' > "$CP_SRC/branch.txt"
git -C "$CP_SRC" add branch.txt
git -C "$CP_SRC" commit -qm "branch commit"
CP_BRANCH_HEAD="$(git -C "$CP_SRC" rev-parse feature/existing)"

run_split "${HOST_ID_ENV[@]}" "$CREATE_PROJECT" \
    --project-git-repo "$CP_SRC" \
    --project-git-branch feature/existing \
    --checkout-root "$CP_DEST"
assert_rc 0 "a clean source clones and exits 0"
assert_out_is "$CP_DEST" "prints the absolute checkout path"
assert_exists "$CP_DEST/.git" "creates the checkout"
assert_exists "$CP_DEST/branch.txt" "checks out the requested branch"
assert_eq "feature/existing" "$(git -C "$CP_DEST" symbolic-ref --short HEAD)" "the checkout is on the branch"
assert_eq "$CP_BRANCH_HEAD" "$(git -C "$CP_DEST" rev-parse HEAD)" "the checkout is at the branch head"
assert_eq "$CP_SRC" "$(git -C "$CP_DEST" remote get-url origin)" "origin points at the source repo"

group "create_project.py: new branch"

CP_SRC="$CP_DIR/new-branch-src"
CP_DEST="$CP_DIR/new-branch-dest"
new_repo "$CP_SRC"
CP_MAIN_HEAD="$(git -C "$CP_SRC" rev-parse main)"

run_split "${HOST_ID_ENV[@]}" "$CREATE_PROJECT" \
    --project-git-repo "$CP_SRC" \
    --project-git-branch feature/new \
    --checkout-root "$CP_DEST"
assert_rc 0 "a new branch exits 0"
assert_eq "feature/new" "$(git -C "$CP_DEST" symbolic-ref --short HEAD)" "creates and checks out the new branch"
assert_eq "$CP_MAIN_HEAD" "$(git -C "$CP_DEST" rev-parse HEAD)" "the new branch starts at the default branch head"

group "create_project.py: untracked copy"

CP_SRC="$CP_DIR/untracked-src"
CP_DEST="$CP_DIR/untracked-dest"
new_repo "$CP_SRC"
printf '.local/\n' > "$CP_SRC/.gitignore"
git -C "$CP_SRC" add .gitignore
git -C "$CP_SRC" commit -qm "gitignore"
printf 'keep me\n' > "$CP_SRC/notes.txt"
printf 'skip me\n' > "$CP_SRC/skip.txt"
mkdir -p "$CP_SRC/.local"
printf 'cache\n' > "$CP_SRC/.local/cache.txt"
printf 'secret\n' > "$CP_SRC/.local/secret.txt"

run_split "${HOST_ID_ENV[@]}" "$CREATE_PROJECT" \
    --project-git-repo "$CP_SRC" \
    --project-git-branch main \
    --checkout-root "$CP_DEST" \
    --untracked-include ".local/" \
    --untracked-exclude "skip.txt, .local/secret.txt"
assert_rc 0 "the untracked copy exits 0"
assert_file_grep '^keep me$' "$CP_DEST/notes.txt" "copies untracked non-ignored files"
assert_file_grep '^cache$' "$CP_DEST/.local/cache.txt" "copies gitignored include paths"
assert_missing "$CP_DEST/skip.txt" "honors untracked_exclude for a file"
assert_missing "$CP_DEST/.local/secret.txt" "honors untracked_exclude below an include"

run_split "${HOST_ID_ENV[@]}" "$CREATE_PROJECT" \
    --project-git-repo "$CP_SRC" \
    --project-git-branch main \
    --checkout-root "$CP_DIR/untracked-missing-include-dest" \
    --untracked-include "missing-dir"
assert_rc 2 "a missing untracked_include path exits 2"
assert_err_grep "untracked_include path not found" "names the missing include path"

group "create_project.py: tracked collision"

CP_SRC="$CP_DIR/collision-src"
CP_DEST="$CP_DIR/collision-dest"
new_repo "$CP_SRC"
git -C "$CP_SRC" checkout -qb feature/collision
printf 'committed notes\n' > "$CP_SRC/notes.txt"
git -C "$CP_SRC" add notes.txt
git -C "$CP_SRC" commit -qm "track notes"
git -C "$CP_SRC" checkout -q main
printf 'untracked notes\n' > "$CP_SRC/notes.txt"

run_split "${HOST_ID_ENV[@]}" "$CREATE_PROJECT" \
    --project-git-repo "$CP_SRC" \
    --project-git-branch feature/collision \
    --checkout-root "$CP_DEST"
assert_rc 0 "a collision clone exits 0"
assert_file_grep '^committed notes$' "$CP_DEST/notes.txt" "keeps the file tracked on the branch"
assert_err_grep "skipping untracked file tracked in the checkout: notes.txt" "warns about the skipped collision"
assert_out_is "$CP_DEST" "keeps stdout to the checkout path"
CP_COLLISION_STATUS="$(git -C "$CP_DEST" status --porcelain)"
assert_eq "" "$CP_COLLISION_STATUS" "the checkout stays clean"

group "create_project.py: remote URL source"

CP_SRC="$CP_DIR/remote-src"
CP_DEST="$CP_DIR/remote-dest"
new_repo "$CP_SRC"
printf 'remote untracked\n' > "$CP_SRC/remote-notes.txt"
printf 'dirty\n' >> "$CP_SRC/tracked.txt"

run_split "${HOST_ID_ENV[@]}" "$CREATE_PROJECT" \
    --project-git-repo "file://$CP_SRC" \
    --project-git-branch main
assert_rc 2 "a remote URL without a checkout root exits 2"
assert_err_grep "checkout-root is required" "names the missing checkout root"

run_split "${HOST_ID_ENV[@]}" "$CREATE_PROJECT" \
    --project-git-repo "file://$CP_SRC" \
    --project-git-branch main \
    --checkout-root "$CP_DEST"
assert_rc 0 "a file:// source clones and exits 0"
assert_exists "$CP_DEST/.git" "creates the remote checkout"
assert_eq "main" "$(git -C "$CP_DEST" symbolic-ref --short HEAD)" "the remote checkout is on the branch"
assert_file_not_grep '^dirty$' "$CP_DEST/tracked.txt" "clones committed content, not the dirty working copy"
assert_missing "$CP_DEST/remote-notes.txt" "does not copy untracked files from a remote source"

group "create_project.py: source safety check"

CP_SRC="$CP_DIR/dirty-source-src"
CP_DEST="$CP_DIR/dirty-source-dest"
new_repo "$CP_SRC"
printf 'dirty\n' >> "$CP_SRC/tracked.txt"

run_split "${HOST_ID_ENV[@]}" "$CREATE_PROJECT" \
    --project-git-repo "$CP_SRC" \
    --project-git-branch main \
    --checkout-root "$CP_DEST"
assert_rc 2 "a dirty source exits 2"
assert_err_grep "commit or stash" "hints to commit or stash"
assert_missing "$CP_DEST" "creates no checkout"

group "create_project.py: existing checkout"

CP_SRC="$CP_DIR/existing-src"
CP_DEST="$CP_DIR/existing-dest"
new_repo "$CP_SRC"

run_split "${HOST_ID_ENV[@]}" "$CREATE_PROJECT" \
    --project-git-repo "$CP_SRC" \
    --project-git-branch main \
    --checkout-root "$CP_DEST"
assert_rc 0 "the first run creates the checkout"

git -C "$CP_DEST" checkout -qb other
run_split "${HOST_ID_ENV[@]}" "$CREATE_PROJECT" \
    --project-git-repo "$CP_SRC" \
    --project-git-branch main \
    --checkout-root "$CP_DEST"
assert_rc 2 "an existing checkout on the wrong branch exits 2"
assert_err_grep "expected 'main'" "names the expected branch"
assert_err_grep "fix --checkout-root or remove" "offers the parameter/removal hint"

printf 'dirty\n' >> "$CP_DEST/tracked.txt"
mkdir -p "${CP_DEST}.run"
run_split "${HOST_ID_ENV[@]}" "$CREATE_PROJECT" \
    --project-git-repo "$CP_SRC" \
    --project-git-branch other \
    --checkout-root "$CP_DEST"
assert_rc 2 "a dirty checkout with a run directory exits 2"
assert_err_grep "interrupted run" "names the interrupted run"
assert_err_grep "launch_container.py" "points at the launcher-only resume"

rm -rf "${CP_DEST}.run"
run_split "${HOST_ID_ENV[@]}" "$CREATE_PROJECT" \
    --project-git-repo "$CP_SRC" \
    --project-git-branch other \
    --checkout-root "$CP_DEST"
assert_rc 2 "a dirty checkout without a run directory exits 2"
assert_err_grep "commit or stash" "hints to commit or stash"
assert_err_grep "copied by create_project.py" "explains that copied untracked files count"
assert_err_grep "PDD setup commit" "says the setup commit clears the dirt"

group "create_project.py: git identity"

CP_SRC="$CP_DIR/identity-src"
new_repo "$CP_SRC"
printf 'recover me\n' > "$CP_SRC/recover.txt"

CP_HOST="$CP_DIR/identity-host"
run_split "${HOST_ID_ENV[@]}" "$CREATE_PROJECT" \
    --project-git-repo "$CP_SRC" \
    --project-git-branch main \
    --checkout-root "$CP_HOST"
assert_rc 0 "the host gitconfig resolves the identity"
CP_HOST_NAME="$("${HOST_ID_ENV[@]}" git -C "$CP_HOST" config --get user.name)"
assert_eq "Host User" "$CP_HOST_NAME" "the clone resolves the host identity"

CP_PARAMS="$CP_DIR/identity-params"
run_split "${NO_ID_ENV[@]}" "$CREATE_PROJECT" \
    --project-git-repo "$CP_SRC" \
    --project-git-branch main \
    --checkout-root "$CP_PARAMS" \
    --git-user-name "Param User" \
    --git-user-email "param@example.com"
assert_rc 0 "the identity parameters resolve a missing identity"

CP_NONE="$CP_DIR/identity-none"
run_split "${NO_ID_ENV[@]}" "$CREATE_PROJECT" \
    --project-git-repo "$CP_SRC" \
    --project-git-branch main \
    --checkout-root "$CP_NONE"
assert_rc 3 "no identity exits 3"
assert_err_grep "no git identity" "explains the missing identity"
assert_exists "$CP_NONE" "keeps the fresh clone for a parameterized rerun"
assert_missing "$CP_NONE/recover.txt" "does not copy untracked files before the identity check"

run_split "${NO_ID_ENV[@]}" "$CREATE_PROJECT" \
    --project-git-repo "$CP_SRC" \
    --project-git-branch main \
    --checkout-root "$CP_NONE" \
    --git-user-name "Param User" \
    --git-user-email "param@example.com"
assert_rc 0 "a parameterized rerun completes the existing clean checkout"
assert_file_grep '^recover me$' "$CP_NONE/recover.txt" "the rerun copies untracked files"

group "create_project.py: identity field mix"

CP_SRC="$CP_DIR/identity-mix-src"
new_repo "$CP_SRC"

CP_MIX_NAME="$CP_DIR/identity-mix-name"
run_split "${NAME_ONLY_ENV[@]}" "$CREATE_PROJECT" \
    --project-git-repo "$CP_SRC" \
    --project-git-branch main \
    --checkout-root "$CP_MIX_NAME" \
    --git-user-email "param@example.com"
assert_rc 0 "the clone name plus the email parameter resolves"

CP_MIX_EMAIL="$CP_DIR/identity-mix-email"
run_split "${EMAIL_ONLY_ENV[@]}" "$CREATE_PROJECT" \
    --project-git-repo "$CP_SRC" \
    --project-git-branch main \
    --checkout-root "$CP_MIX_EMAIL" \
    --git-user-name "Param Name"
assert_rc 0 "the clone email plus the name parameter resolves"

CP_MIX_MISS_EMAIL="$CP_DIR/identity-mix-miss-email"
run_split "${NAME_ONLY_ENV[@]}" "$CREATE_PROJECT" \
    --project-git-repo "$CP_SRC" \
    --project-git-branch main \
    --checkout-root "$CP_MIX_MISS_EMAIL"
assert_rc 3 "a missing email with a clone name exits 3"
assert_err_grep "missing user.email" "names the missing email"
assert_err_not_grep "missing user.name" "does not name the present name"

CP_MIX_MISS_NAME="$CP_DIR/identity-mix-miss-name"
run_split "${EMAIL_ONLY_ENV[@]}" "$CREATE_PROJECT" \
    --project-git-repo "$CP_SRC" \
    --project-git-branch main \
    --checkout-root "$CP_MIX_MISS_NAME"
assert_rc 3 "a missing name with a clone email exits 3"
assert_err_grep "missing user.name" "names the missing name"
assert_err_not_grep "missing user.email" "does not name the present email"

group "create_project.py: submodules"

SUBSRC="$CP_DIR/submodule-lib"
SUBPARENT="$CP_DIR/submodule-parent"
new_repo "$SUBSRC"
new_repo "$SUBPARENT"
git -C "$SUBPARENT" -c protocol.file.allow=always submodule add "$SUBSRC" lib >/dev/null 2>&1
git -C "$SUBPARENT" commit -qm "add submodule"

printf 'lib v2\n' >> "$SUBSRC/tracked.txt"
git -C "$SUBSRC" commit -qam "v2"
SUB_V2="$(git -C "$SUBSRC" rev-parse HEAD)"
git -C "$SUBPARENT" checkout -qb feature/sub
git -C "$SUBPARENT/lib" -c protocol.file.allow=always fetch -q origin
git -C "$SUBPARENT/lib" checkout -q "$SUB_V2"
git -C "$SUBPARENT" add lib
git -C "$SUBPARENT" commit -qm "bump submodule"

CP_SUB_DEST="$CP_DIR/submodule-dest"
run_split "${HOST_ID_ENV[@]}" "$CREATE_PROJECT" \
    --project-git-repo "$SUBPARENT" \
    --project-git-branch feature/sub \
    --checkout-root "$CP_SUB_DEST"
assert_rc 0 "the submodule clone exits 0"
assert_exists "$CP_SUB_DEST/lib/tracked.txt" "initializes the submodule"
assert_eq "$SUB_V2" "$(git -C "$CP_SUB_DEST/lib" rev-parse HEAD)" "the submodule follows the target branch"

group "create_project.py: parameter defaults"

CP_SRC="$CP_DIR/default-src"
new_repo "$CP_SRC"
CP_DEFAULT_DEST="$CP_DIR/default-src-checkouts/main"
run_split "${HOST_ID_ENV[@]}" "$CREATE_PROJECT" \
    --project-git-repo "$CP_SRC" \
    --project-git-branch main
assert_rc 0 "the default checkout_root exits 0"
assert_out_is "$CP_DEFAULT_DEST" "defaults the checkout beside the source repo"
assert_exists "$CP_DEFAULT_DEST/.git" "creates the default checkout"

CP_SRC2="$CP_DIR/default-cwd-src"
new_repo "$CP_SRC2"
CP_CWD_DEST="$CP_DIR/default-cwd-dest"
run_in_split "$CP_SRC2" "${HOST_ID_ENV[@]}" "$CREATE_PROJECT" \
    --project-git-branch main \
    --checkout-root "$CP_CWD_DEST"
assert_rc 0 "the default project_git_repo exits 0"
assert_exists "$CP_CWD_DEST/.git" "resolves the repository containing the current directory"

group "create_project.py: guards"

run_split "$CREATE_PROJECT" --help
assert_rc 0 "--help exits 0"
assert_grep "usage: create_project\.py" "--help prints usage"

run_split "$CREATE_PROJECT"
assert_rc 2 "a missing branch exits 2"
assert_err_grep "project-git-branch is required" "names the missing branch"

run_split "$CREATE_PROJECT" \
    --project-git-branch main \
    --project-git-repo "$CP_DIR/does-not-exist" \
    --checkout-root "$CP_DIR/guard-dest"
assert_rc 2 "a missing source repo exits 2"
assert_err_grep "not found" "names the missing source repo"

run_split "$CREATE_PROJECT" \
    --project-git-branch "bad branch" \
    --project-git-repo "$CP_SRC" \
    --checkout-root "$CP_DIR/guard-dest2"
assert_rc 2 "an invalid branch name exits 2"
assert_err_grep "invalid branch name" "explains the invalid branch"

run_split "$CREATE_PROJECT" --unknown
assert_rc 2 "an unknown option exits 2"
assert_err_grep "unknown option" "names the unknown option"

group "create_project.py: non-UTF-8 source path"

CP_BAD_SRC="$CP_DIR/bad-$(printf 'path-\xff')"
CP_BAD_DEST="$CP_DIR/bad-path-dest"
new_repo "$CP_BAD_SRC"
run_split "${HOST_ID_ENV[@]}" "$CREATE_PROJECT" \
    --project-git-repo "$CP_BAD_SRC" \
    --project-git-branch main \
    --checkout-root "$CP_BAD_DEST"
assert_rc 0 "a non-UTF-8 source path clones and exits 0"
assert_exists "$CP_BAD_DEST/.git" "creates the checkout for the non-UTF-8 path"

# --- scaffold_pdd.py -------------------------------------------------------

group "scaffold_pdd.py: project tree and parameters"

SC_DIR="$WORK_DIR/scaffold"
SC_CHECKOUT="$SC_DIR/checkout"
SC_ROUGH="$SC_DIR/rough-idea.md"
new_repo "$SC_CHECKOUT"
git -C "$SC_CHECKOUT" checkout -qb feature/scaffold
printf '# Rough idea\n\nBuild a thing.\n' > "$SC_ROUGH"

SC_PROJECT="$SC_CHECKOUT/.agents/planning/feature/scaffold"
run_split "$SCAFFOLD" \
    --checkout-root "$SC_CHECKOUT" \
    --project-git-branch feature/scaffold \
    --rough-idea-path "$SC_ROUGH" \
    --project-git-repo "/src/repo" \
    --harness vibe \
    --max-design-review-rounds 4 \
    --max-impl-step-review-rounds 3 \
    --max-final-review-rounds 2 \
    --max-coding-rounds-per-coder 6 \
    --max-review-rounds-per-reviewer 7 \
    --untracked-include ".local/" \
    --untracked-exclude "skip.txt" \
    --read-only-mount-paths "/deps/a,/deps/b" \
    --tools-mount-paths "~/.npmrc" \
    --git-user-name "Param User" \
    --git-user-email "param@example.com"
assert_rc 0 "the scaffold exits 0"
assert_out_is "PDD project setup for feature/scaffold" "prints the initial commit message"
assert_exists "$SC_PROJECT/research" "creates research/"
assert_exists "$SC_PROJECT/design" "creates design/"
assert_exists "$SC_PROJECT/implementation" "creates implementation/"
assert_file_grep '^Build a thing\.$' "$SC_PROJECT/rough-idea.md" "copies the rough idea"
assert_exists "$SC_PROJECT/idea-honing.md" "creates idea-honing.md"
assert_eq "" "$(cat "$SC_PROJECT/idea-honing.md")" "idea-honing.md starts empty"
assert_eq "## Project parameters" "$(head -n 1 "$SC_PROJECT/summary.md")" "summary.md starts with the parameters section"
assert_file_grep "^- project_git_repo: /src/repo$" "$SC_PROJECT/summary.md" "records project_git_repo"
assert_file_grep "^- rough_idea_path: $SC_ROUGH$" "$SC_PROJECT/summary.md" "records rough_idea_path"
assert_file_grep "^- project_git_branch: feature/scaffold$" "$SC_PROJECT/summary.md" "records project_git_branch"
assert_file_grep "^- harness: vibe$" "$SC_PROJECT/summary.md" "records harness"
assert_file_grep "^- max_design_review_rounds: 4$" "$SC_PROJECT/summary.md" "records max_design_review_rounds"
assert_file_grep "^- max_impl_step_review_rounds: 3$" "$SC_PROJECT/summary.md" "records max_impl_step_review_rounds"
assert_file_grep "^- max_final_review_rounds: 2$" "$SC_PROJECT/summary.md" "records max_final_review_rounds"
assert_file_grep "^- max_coding_rounds_per_coder: 6$" "$SC_PROJECT/summary.md" \
    "records max_coding_rounds_per_coder"
assert_file_grep "^- max_review_rounds_per_reviewer: 7$" "$SC_PROJECT/summary.md" \
    "records max_review_rounds_per_reviewer"
assert_file_grep "^- checkout_root: $SC_CHECKOUT$" "$SC_PROJECT/summary.md" "records checkout_root"
assert_file_grep "^- untracked_include: \.local/$" "$SC_PROJECT/summary.md" "records untracked_include"
assert_file_grep "^- untracked_exclude: skip\.txt$" "$SC_PROJECT/summary.md" "records untracked_exclude"
assert_file_grep "^- read_only_mount_paths: /deps/a,/deps/b$" "$SC_PROJECT/summary.md" "records read_only_mount_paths"
assert_file_grep "^- tools_mount_paths: ~/\.npmrc$" "$SC_PROJECT/summary.md" "records tools_mount_paths"
assert_file_grep "^- git_user_name: Param User$" "$SC_PROJECT/summary.md" "records git_user_name"
assert_file_grep "^- git_user_email: param@example\.com$" "$SC_PROJECT/summary.md" "records git_user_email"

group "scaffold_pdd.py: defaults"

SC_CHECKOUT2="$SC_DIR/default-checkout"
SC_ROUGH2="$SC_DIR/default-rough.md"
new_repo "$SC_CHECKOUT2"
printf 'default idea\n' > "$SC_ROUGH2"
SC_PROJECT2="$SC_CHECKOUT2/.agents/planning/main"
run_split "$SCAFFOLD" \
    --checkout-root "$SC_CHECKOUT2" \
    --project-git-branch main \
    --rough-idea-path "$SC_ROUGH2" \
    --project-git-repo "/src/default-repo"
assert_rc 0 "the default scaffold exits 0"
assert_file_grep "^- harness: vibe$" "$SC_PROJECT2/summary.md" "defaults harness to vibe"
assert_file_grep "^- max_design_review_rounds: 5$" "$SC_PROJECT2/summary.md" "defaults max_design_review_rounds to 5"
assert_file_grep "^- max_impl_step_review_rounds: 5$" "$SC_PROJECT2/summary.md" "defaults max_impl_step_review_rounds to 5"
assert_file_grep "^- max_final_review_rounds: 3$" "$SC_PROJECT2/summary.md" "defaults max_final_review_rounds to 3"
assert_file_grep "^- max_coding_rounds_per_coder: 2$" "$SC_PROJECT2/summary.md" \
    "defaults max_coding_rounds_per_coder to 2"
assert_file_grep "^- max_review_rounds_per_reviewer: 3$" "$SC_PROJECT2/summary.md" \
    "defaults max_review_rounds_per_reviewer to 3"
assert_file_grep "^- untracked_include: \(empty\)$" "$SC_PROJECT2/summary.md" "renders empty values as (empty)"
assert_file_grep "^- git_user_email: \(empty\)$" "$SC_PROJECT2/summary.md" "renders an empty identity as (empty)"

group "scaffold_pdd.py: fail fast before side effects"

SC_CHECKOUT3="$SC_DIR/missing-checkout"
new_repo "$SC_CHECKOUT3"
run_split "$SCAFFOLD" \
    --checkout-root "$SC_CHECKOUT3" \
    --project-git-branch main \
    --rough-idea-path "$SC_DIR/does-not-exist.md"
assert_rc 2 "a missing rough idea exits 2"
assert_err_grep "rough_idea_path" "names the missing rough idea"
assert_missing "$SC_CHECKOUT3/.agents" "creates no project tree"

SC_CHECKOUT4="$SC_DIR/dir-rough-checkout"
SC_ROUGH_DIR="$SC_DIR/rough-dir"
new_repo "$SC_CHECKOUT4"
mkdir -p "$SC_ROUGH_DIR"
run_split "$SCAFFOLD" \
    --checkout-root "$SC_CHECKOUT4" \
    --project-git-branch main \
    --rough-idea-path "$SC_ROUGH_DIR"
assert_rc 2 "a non-file rough idea exits 2"
assert_err_grep "not a file" "explains that the rough idea is not a file"
assert_missing "$SC_CHECKOUT4/.agents" "creates nothing for a directory rough idea"

SC_CHECKOUT5="$SC_DIR/occupied-checkout"
SC_ROUGH5="$SC_DIR/occupied-rough.md"
new_repo "$SC_CHECKOUT5"
mkdir -p "$SC_CHECKOUT5/.agents/planning/main"
printf 'existing\n' > "$SC_CHECKOUT5/.agents/planning/main/existing.txt"
printf 'occupied idea\n' > "$SC_ROUGH5"
run_split "$SCAFFOLD" \
    --checkout-root "$SC_CHECKOUT5" \
    --project-git-branch main \
    --rough-idea-path "$SC_ROUGH5"
assert_rc 2 "a non-empty project directory exits 2"
assert_err_grep "not empty" "explains the occupied project directory"

SC_CHECKOUT6="$SC_DIR/wrong-branch-checkout"
SC_ROUGH6="$SC_DIR/wrong-branch-rough.md"
new_repo "$SC_CHECKOUT6"
git -C "$SC_CHECKOUT6" checkout -qb other
printf 'wrong branch idea\n' > "$SC_ROUGH6"
run_split "$SCAFFOLD" \
    --checkout-root "$SC_CHECKOUT6" \
    --project-git-branch main \
    --rough-idea-path "$SC_ROUGH6"
assert_rc 2 "a checkout on the wrong branch exits 2"
assert_err_grep "expected 'main'" "names the expected scaffold branch"
assert_missing "$SC_CHECKOUT6/.agents" "creates nothing on the wrong branch"

SC_CHECKOUT7="$SC_DIR/not-a-repo"
SC_ROUGH7="$SC_DIR/not-a-repo-rough.md"
mkdir -p "$SC_CHECKOUT7"
printf 'not a repo idea\n' > "$SC_ROUGH7"
run_split "$SCAFFOLD" \
    --checkout-root "$SC_CHECKOUT7" \
    --project-git-branch main \
    --rough-idea-path "$SC_ROUGH7"
assert_rc 2 "a checkout that is not a git working tree exits 2"
assert_err_grep "not the root of a git working tree" "explains the non-repository checkout"
assert_missing "$SC_CHECKOUT7/.agents" "creates nothing outside a work tree"

group "scaffold_pdd.py: guards"

run_split "$SCAFFOLD" --help
assert_rc 0 "scaffold --help exits 0"
assert_grep "usage: scaffold_pdd\.py" "scaffold --help prints usage"

run_split "$SCAFFOLD" --checkout-root "$SC_CHECKOUT"
assert_rc 2 "a missing branch exits 2"
assert_err_grep "project-git-branch is required" "names the missing branch"

run_split "$SCAFFOLD" \
    --checkout-root "$SC_CHECKOUT" \
    --project-git-branch "bad branch" \
    --rough-idea-path "$SC_ROUGH"
assert_rc 2 "an invalid scaffold branch exits 2"
assert_err_grep "invalid branch name" "explains the invalid branch"

run_split "$SCAFFOLD" \
    --checkout-root "$SC_CHECKOUT" \
    --project-git-branch feature/scaffold \
    --rough-idea-path "$SC_ROUGH" \
    --max-final-review-rounds 0
assert_rc 2 "a zero review budget exits 2"
assert_err_grep "positive integer" "explains the positive integer requirement"

run_split "$SCAFFOLD" \
    --checkout-root "$SC_CHECKOUT" \
    --project-git-branch feature/scaffold \
    --rough-idea-path "$SC_ROUGH" \
    --max-final-review-rounds=-1
assert_rc 2 "a negative review budget exits 2"
assert_err_grep "positive integer" "rejects a negative budget"

SC_CHECKOUT8="$SC_DIR/positive-int-checkout"
SC_ROUGH8="$SC_DIR/positive-int-rough.md"
new_repo "$SC_CHECKOUT8"
printf 'respawn limit idea\n' > "$SC_ROUGH8"
run_split "$SCAFFOLD" \
    --checkout-root "$SC_CHECKOUT8" \
    --project-git-branch main \
    --rough-idea-path "$SC_ROUGH8" \
    --max-coding-rounds-per-coder 0
assert_rc 2 "a zero coding-round limit exits 2"
assert_err_grep "positive integer" "explains the coding-round integer requirement"
assert_missing "$SC_CHECKOUT8/.agents" "creates nothing for a zero coding-round limit"

run_split "$SCAFFOLD" \
    --checkout-root "$SC_CHECKOUT8" \
    --project-git-branch main \
    --rough-idea-path "$SC_ROUGH8" \
    --max-review-rounds-per-reviewer x
assert_rc 2 "a non-integer reviewer-round limit exits 2"
assert_err_grep "positive integer" "explains the reviewer-round integer requirement"
assert_missing "$SC_CHECKOUT8/.agents" "creates nothing for a non-integer reviewer-round limit"

run_split "$SCAFFOLD" --unknown
assert_rc 2 "an unknown scaffold option exits 2"
assert_err_grep "unknown option" "names the unknown scaffold option"

# --- gen_container_config.py -------------------------------------------------

# assert_no_key_under <dir> <value> <desc>: the key value must appear in no
# file under <dir>. R3/R7: the generator never writes the key at all, not even
# into the host-only run directory.
assert_no_key_under() {
    local dir="$1" value="$2" desc="$3" hit
    hit="$(grep -rlF -- "$value" "$dir" 2>/dev/null | head -n 1)"
    if [[ -n "$hit" ]]; then
        fail "$desc ($hit)"
    else
        ok "$desc"
    fi
}

group "gen_container_config.py: run directory layout"

GC_DIR="$WORK_DIR/gen-config"
GC_CHECKOUT="$GC_DIR/checkout"
GC_RUN="${GC_CHECKOUT}.run"
rm -rf "$GC_DIR"
mkdir -p "$GC_CHECKOUT/.agents/planning/feature/gen"

run_split env MISTRAL_API_KEY="fixture-key-123" "$GEN_CONFIG" \
    --checkout-root "$GC_CHECKOUT" \
    --project-git-branch feature/gen \
    --max-design-review-rounds 4 \
    --max-impl-step-review-rounds 3 \
    --max-final-review-rounds 2 \
    --read-only-mount-paths "/deps/alpha,/deps/beta"
assert_rc 0 "the generator exits 0"
assert_exists "$GC_RUN/vibe/config.toml" "writes vibe/config.toml"
assert_exists "$GC_RUN/vibe/manager-prompt.md" "writes the manager prompt"
for AGENT in pdd-manager pdd-architect pdd-reviewer-basic pdd-reviewer-advanced pdd-coder; do
    assert_exists "$GC_RUN/vibe/agents/$AGENT.toml" "writes the $AGENT agent"
done
assert_missing "$GC_RUN/env.txt" "writes no env.txt beside the run"
assert_missing "$GC_RUN/vibe/env.txt" "never puts env.txt inside the mounted subtree"
assert_no_key_under "$GC_RUN" "fixture-key-123" \
    "the key value appears nowhere under the run directory"
assert_err_not_grep 'env\.txt' "says nothing about env.txt for a fresh run directory"
assert_err_not_grep 'MISTRAL_API_KEY' "never reads the key, even when it is exported"
assert_exists "$GC_RUN/params.json" "writes the parameter record"
assert_missing "$GC_RUN/vibe/params.json" \
    "keeps the parameter record outside the mounted subtree"
assert_file_grep '"project_git_branch": "feature/gen"' "$GC_RUN/params.json" \
    "records the branch"
assert_file_grep '"max_design_review_rounds": 4' "$GC_RUN/params.json" \
    "records the design budget"
assert_file_grep '"max_coding_rounds_per_coder": 2' "$GC_RUN/params.json" \
    "records the default coding-round limit"
assert_file_grep '"max_review_rounds_per_reviewer": 3' "$GC_RUN/params.json" \
    "records the default reviewer-round limit"
assert_file_grep '"/deps/alpha"' "$GC_RUN/params.json" \
    "records the read-only mount paths"
GC_ENTRIES="$(ls -A "$GC_RUN" | sort | tr '\n' ' ')"
assert_eq "params.json vibe " "$GC_ENTRIES" \
    "the run directory holds only params.json and vibe/"

group "gen_container_config.py: golden files"

for REL in config.toml manager-prompt.md \
    agents/pdd-manager.toml agents/pdd-architect.toml \
    agents/pdd-reviewer-basic.toml agents/pdd-reviewer-advanced.toml \
    agents/pdd-coder.toml; do
    assert_files_eq "$GOLDEN_RUN/$REL" "$GC_RUN/vibe/$REL" \
        "generated $REL matches the golden file"
done

run python3 - "$GC_RUN/vibe" <<'PY'
import pathlib
import sys
import tomllib

root = pathlib.Path(sys.argv[1])
for path in sorted(root.rglob("*.toml")):
    tomllib.loads(path.read_text(encoding="utf-8"))
PY
assert_rc 0 "every generated TOML file parses"

run python3 - "$GC_RUN/vibe/config.toml" <<'PY'
import sys
import tomllib

with open(sys.argv[1], "rb") as handle:
    config = tomllib.load(handle)
tools = config["tools"]
for name in ("read_file", "write_file", "edit", "skill", "todo", "agents_spawn", "bash"):
    assert tools[name]["permission"] == "always", name
for name in ("read_file", "write_file", "edit"):
    assert tools[name]["outside_workdir"] == "deny", name
denylist = tools["bash"]["denylist"]
for command in ("git push", "git branch", "git commit --amend", "rm", "sed", "awk", "cd"):
    assert command in denylist, command
PY
assert_rc 0 "the global policy allows every tool, confines writes, and keeps the denylist"

run_split env MISTRAL_API_KEY="fixture-key-123" "$GEN_CONFIG" \
    --checkout-root "$GC_CHECKOUT" \
    --project-git-branch feature/gen \
    --max-design-review-rounds 4 \
    --max-impl-step-review-rounds 3 \
    --max-final-review-rounds 2 \
    --read-only-mount-paths "/deps/alpha,/deps/beta"
assert_rc 0 "regenerating over an existing run directory exits 0"
assert_files_eq "$GOLDEN_RUN/config.toml" "$GC_RUN/vibe/config.toml" \
    "regeneration keeps config.toml deterministic"

group "gen_container_config.py: model presets"

GC_CONFIG="$GC_RUN/vibe/config.toml"
assert_file_grep '^skill_paths = \["/opt/skills"\]$' "$GC_CONFIG" \
    "points skill_paths at the baked skills"
assert_file_grep '^max_subagents = 4$' "$GC_CONFIG" "sets max_subagents to 4"
assert_file_grep '^max_concurrent_subagents = 1$' "$GC_CONFIG" \
    "sets max_concurrent_subagents to 1"
assert_file_grep '^log_level = "DEBUG"$' "$GC_CONFIG" \
    "sets the most verbose log level for every agent"
for ALIAS in manager architect reviewer-basic reviewer-advanced coder; do
    assert_file_grep "^alias = \"$ALIAS\"$" "$GC_CONFIG" "defines the $ALIAS alias"
done
assert_file_grep '^name = "zai-glm-5-3"$' "$GC_CONFIG" "uses the GLM 5.3 model id"
assert_file_grep '^name = "mistral-large-4-0"$' "$GC_CONFIG" "uses the Mistral Large 4 model id"
assert_file_grep '^name = "deepseek-v4-1-flash-1017"$' "$GC_CONFIG" \
    "uses the account's DeepSeek model id"

run python3 - "$GC_CONFIG" <<'PY'
import sys
import tomllib

# Every preset must use the model's full context window and the highest
# thinking level the model's provider accepts. Mistral Large 4 rejects
# "max" (supported: low/medium/high), a hard 400 at runtime.
with open(sys.argv[1], "rb") as handle:
    config = tomllib.load(handle)
presets = {model["alias"]: model for model in config["models"]}
assert set(presets) == {
    "manager",
    "architect",
    "reviewer-basic",
    "reviewer-advanced",
    "coder",
}, sorted(presets)
for alias, model in presets.items():
    assert model["max_context_length"] == 1048576, alias
    assert model["auto_compact_threshold"] < model["max_context_length"], alias
expected_thinking = {
    "manager": "max",
    "architect": "high",
    "reviewer-basic": "high",
    "reviewer-advanced": "high",
    "coder": "max",
}
for alias, level in expected_thinking.items():
    assert presets[alias]["thinking"] == level, (alias, presets[alias]["thinking"])
PY
assert_rc 0 "every preset uses full context and a supported thinking level"

group "gen_container_config.py: agent files carry no tool policy"

for AGENT in pdd-manager pdd-architect pdd-reviewer-basic pdd-reviewer-advanced pdd-coder; do
    GC_AGENT="$GC_RUN/vibe/agents/$AGENT.toml"
    assert_file_not_grep '^\[tools\.' "$GC_AGENT" \
        "$AGENT sets no ineffective agent-file tool block"
    assert_file_not_grep '^safety = ' "$GC_AGENT" \
        "$AGENT sets no ignored safety level"
    assert_file_grep 'single effective policy' "$GC_AGENT" \
        "$AGENT points at the global policy"
done

assert_file_grep 'python3 \{\{verdict_script\}\}' \
    "$SKILL_DIR/harness/vibe/agents/pdd-manager.toml.tpl" \
    "the manager template uses the verdict-script placeholder"
assert_file_grep 'python3 /opt/skills/verdict.py' \
    "$GC_RUN/vibe/agents/pdd-manager.toml" \
    "the manager renders the verdict-script path"
assert_file_grep 'There is no grep tool' "$GC_RUN/vibe/agents/pdd-manager.toml" \
    "the manager carries the no-grep workaround"
assert_file_grep 'There is no grep tool' "$GC_RUN/vibe/agents/pdd-coder.toml" \
    "the coder carries the no-grep workaround"

group "gen_container_config.py: global tool policy"

assert_file_grep 'agent files carry no' "$GC_CONFIG" \
    "records why the policy is global"
assert_file_grep '^\[tools\.read_file\]$' "$GC_CONFIG" "sets the read_file policy"
assert_file_grep '^\[tools\.write_file\]$' "$GC_CONFIG" "sets the write_file policy"
assert_file_grep '^\[tools\.edit\]$' "$GC_CONFIG" "sets the edit policy"
assert_file_grep '^\[tools\.bash\]$' "$GC_CONFIG" "sets the bash policy"
assert_file_grep '^outside_workdir = "deny"$' "$GC_CONFIG" \
    "denies file access outside the workdir"
for DENIED in "git push" "git branch" "git checkout" "git reset" "git clean" \
    "git rm" "git commit --amend" "rm" "sed" "awk" "cd" "pushd"; do
    assert_file_grep "^  \"$DENIED\",$" "$GC_CONFIG" "the global denylist blocks $DENIED"
done

for AGENT in pdd-manager pdd-architect pdd-reviewer-basic pdd-reviewer-advanced pdd-coder; do
    assert_file_grep 'Read /workspace/\.agents/planning/feature/gen/summary\.md' \
        "$GC_RUN/vibe/agents/$AGENT.toml" "$AGENT starts from the basic context"
    assert_file_grep 'fully unattended' "$GC_RUN/vibe/agents/$AGENT.toml" \
        "$AGENT carries the unattended clause"
done

assert_file_grep '^agent_type = "agent"$' "$GC_RUN/vibe/agents/pdd-manager.toml" \
    "the manager is a user-facing agent"
for AGENT in pdd-architect pdd-reviewer-basic pdd-reviewer-advanced pdd-coder; do
    assert_file_grep '^agent_type = "subagent"$' "$GC_RUN/vibe/agents/$AGENT.toml" \
        "$AGENT is a subagent"
done
assert_file_grep '^active_model = "reviewer-basic"$' \
    "$GC_RUN/vibe/agents/pdd-reviewer-basic.toml" "the basic reviewer uses its alias"
assert_file_grep '^active_model = "reviewer-advanced"$' \
    "$GC_RUN/vibe/agents/pdd-reviewer-advanced.toml" "the advanced reviewer uses its alias"

group "gen_container_config.py: agent instructions follow the SOP structure"

for AGENT in pdd-manager pdd-architect pdd-reviewer-basic pdd-reviewer-advanced pdd-coder; do
    GC_AGENT="$GC_RUN/vibe/agents/$AGENT.toml"
    assert_file_grep '^# PDD ' "$GC_AGENT" "$AGENT has an SOP title"
    assert_file_grep '^## Overview$' "$GC_AGENT" "$AGENT has an Overview section"
    assert_file_grep '^## Parameters$' "$GC_AGENT" "$AGENT has a Parameters section"
    assert_file_grep '^\*\*Constraints for parameter acquisition:\*\*$' "$GC_AGENT" \
        "$AGENT has parameter acquisition constraints"
    assert_file_grep '^## Steps$' "$GC_AGENT" "$AGENT has a Steps section"
    assert_file_grep '^### [0-9]+\.' "$GC_AGENT" "$AGENT has numbered steps"
    assert_file_grep '^\*\*Constraints:\*\*$' "$GC_AGENT" "$AGENT has step constraints"
    assert_file_grep '^## Shell Rules$' "$GC_AGENT" "$AGENT carries the shell rules"
    assert_file_grep '^## Examples$' "$GC_AGENT" "$AGENT has an Examples section"
    assert_file_grep '^## Troubleshooting$' "$GC_AGENT" "$AGENT has a Troubleshooting section"
done
assert_file_grep 'You MUST NOT ask the user because the run is' \
    "$GC_RUN/vibe/agents/pdd-manager.toml" \
    "the parameter constraints carry the unattended override"

assert_file_grep 'load the pdd, ponytail-review, and codebase-summary skills' \
    "$GC_RUN/vibe/agents/pdd-manager.toml" "the manager is pointed at the PDD skill"
assert_file_grep 'load the pdd, codebase-summary, and lint-markdown skills' \
    "$GC_RUN/vibe/agents/pdd-architect.toml" "the architect is pointed at the PDD skill"
assert_file_grep 'load the pdd and ponytail-review skills' \
    "$GC_RUN/vibe/agents/pdd-reviewer-basic.toml" \
    "the basic reviewer is pointed at the PDD skill"
assert_file_grep 'load the pdd and ponytail-review skills' \
    "$GC_RUN/vibe/agents/pdd-reviewer-advanced.toml" \
    "the advanced reviewer is pointed at the PDD skill"
assert_file_grep 'load the pdd skill' \
    "$GC_RUN/vibe/agents/pdd-coder.toml" "the coder is pointed at the PDD skill"

group "gen_container_config.py: manager workflow diagram"

GC_MANAGER="$GC_RUN/vibe/agents/pdd-manager.toml"
assert_file_grep '```mermaid' "$GC_MANAGER" \
    "the manager instructions contain a mermaid diagram"
assert_file_grep '^    S\(\[Start\]\)' "$GC_MANAGER" \
    "the manager diagram starts at the beginning of the workflow"
for NODE in 'Architect:' 'Reviewer advanced:' 'Reviewer basic:' \
    'Coder: implement step m' 'PR summary' 'human pushes the branch'; do
    assert_file_grep "$NODE" "$GC_MANAGER" \
        "the manager diagram names $NODE"
done
sed -n '/^```mermaid$/,/^```$/p' "$GC_MANAGER" > "$GC_DIR/manager-instructions.mmd"
sed -n '/^```mermaid$/,/^```$/p' "$GC_RUN/vibe/manager-prompt.md" \
    > "$GC_DIR/manager-prompt.mmd"
assert_files_eq "$GC_DIR/manager-prompt.mmd" "$GC_DIR/manager-instructions.mmd" \
    "the manager instructions and prompt share the same workflow diagram"

group "gen_container_config.py: reviewer write constraint"

GC_REVIEWER="$GC_RUN/vibe/agents/pdd-reviewer-advanced.toml"
assert_file_grep 'You MUST write only review files' "$GC_REVIEWER" \
    "the reviewer carries the write-only-reviews instruction"
assert_file_grep 'write outside the checkout is denied' "$GC_REVIEWER" \
    "the reviewer explains the outside-workdir denial"
assert_file_not_grep 'write_file allowlist' "$GC_REVIEWER" \
    "the reviewer does not promise an unenforceable allowlist"

group "gen_container_config.py: env-var table"

# OUT_FILE holds the stdout of the last run()/run_split() call, and a
# regeneration is not issued here, so re-run the generator with the same
# parameters before grepping its table.
run_split env MISTRAL_API_KEY="fixture-key-123" "$GEN_CONFIG" \
    --checkout-root "$GC_CHECKOUT" \
    --project-git-branch feature/gen \
    --max-design-review-rounds 4 \
    --max-impl-step-review-rounds 3 \
    --max-final-review-rounds 2 \
    --read-only-mount-paths "/deps/alpha,/deps/beta"
assert_rc 0 "the env-var table fixture exits 0"
assert_grep 'PDD_PROJECT_DIR.*/workspace/\.agents/planning/feature/gen' \
    "prints the project directory"
assert_grep 'PDD_CHECKOUT.*/workspace' "prints the checkout root"
assert_grep 'PDD_BRANCH.*feature/gen' "prints the branch"
assert_grep 'PDD_RO_PATHS.*/ro/alpha,/ro/beta' "prints the read-only mounts"
assert_grep '--add-dir /ro/alpha' "prints the first add-dir grant"
assert_grep '--add-dir /ro/beta' "prints the second add-dir grant"
assert_grep 'PDD_MAX_DESIGN_REVIEW_ROUNDS.*4' "prints the design budget"
assert_grep 'PDD_MAX_IMPL_STEP_REVIEW_ROUNDS.*3' "prints the step budget"
assert_grep 'PDD_MAX_FINAL_REVIEW_ROUNDS.*2' "prints the final budget"
assert_grep 'PDD_MAX_CODING_ROUNDS_PER_CODER.*2' "prints the coding-round limit"
assert_grep 'PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER.*3' "prints the reviewer-round limit"
assert_not_grep '/deps/alpha' "host paths do not leak into the container table"

assert_file_grep 'flowchart TD' "$GC_RUN/vibe/manager-prompt.md" \
    "the manager prompt embeds the workflow diagram"
assert_file_grep 'Exit 2: a caller bug' "$GC_RUN/vibe/manager-prompt.md" \
    "the manager prompt pins the exit-2 contract"
assert_file_grep 'Judgment fallback' "$GC_RUN/vibe/manager-prompt.md" \
    "the manager prompt documents the judgment fallback"
assert_file_grep 'Never append' "$GC_RUN/vibe/manager-prompt.md" \
    "the manager prompt forbids appending shell variable expansions"
assert_file_grep 'Never use shell variable expansions' "$GC_MANAGER" \
    "the manager instructions forbid shell variable expansions"
assert_file_grep 'Reconstruct the current state' "$GC_RUN/vibe/manager-prompt.md" \
    "the manager prompt carries the resume clause"
assert_file_grep 'git add -f' "$GC_RUN/vibe/manager-prompt.md" \
    "the manager prompt scopes git add -f"

# The default fixture above cannot show the two flags work: explicit values
# must reach both generator surfaces, not only the documented defaults.
GC_LIMITS="$GC_DIR/limits-checkout"
GC_LIMITS_RUN="${GC_LIMITS}.run"
mkdir -p "$GC_LIMITS/.agents/planning/main"
run_split env MISTRAL_API_KEY="fixture-key-123" "$GEN_CONFIG" \
    --checkout-root "$GC_LIMITS" \
    --project-git-branch main \
    --max-coding-rounds-per-coder 4 \
    --max-review-rounds-per-reviewer 1
assert_rc 0 "the explicit respawn-limit fixture exits 0"
assert_file_grep '"max_coding_rounds_per_coder": 4' "$GC_LIMITS_RUN/params.json" \
    "records the explicit coding-round limit"
assert_file_grep '"max_review_rounds_per_reviewer": 1' "$GC_LIMITS_RUN/params.json" \
    "records the explicit reviewer-round limit"
assert_grep 'PDD_MAX_CODING_ROUNDS_PER_CODER.*4' \
    "prints the explicit coding-round limit"
assert_grep 'PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER.*1' \
    "prints the explicit reviewer-round limit"

group "gen_container_config.py: respawn protocol"

# Every rendered file — the manager prompt and the five agent files — carries
# the D4 handover reading list, the fresh-instance sentence, and both respawn
# limits. The limit patterns pin each number to its role ("2 coding round(s)
# and each Reviewer config", "after 3 review round(s)"): bare numbers prove
# nothing here — the manager and reviewer files also render 2 and 3 on their
# review-budget line, and every file has "Step 2"/"Step 3" headings — so a
# pairing-blind assertion would pass with a crossed or hard-coded value.
for RENDERED_NAME in manager-prompt.md \
    agents/pdd-manager.toml agents/pdd-architect.toml agents/pdd-coder.toml \
    agents/pdd-reviewer-basic.toml agents/pdd-reviewer-advanced.toml; do
    RENDERED="$GC_RUN/vibe/$RENDERED_NAME"
    assert_file_grep '2 coding round\(s\) and each Reviewer config' "$RENDERED" \
        "$RENDERED_NAME renders the Coder respawn limit"
    assert_file_grep 'Handover reading list, in this order, from' "$RENDERED" \
        "$RENDERED_NAME carries the handover reading list"
    assert_eq 9 "$(grep -cE '^  [1-9]\. ' "$RENDERED")" \
        "$RENDERED_NAME lists all nine handover items"
    # That count sees every two-space numbered line in the whole file, so a
    # later numbered list elsewhere could keep it at 9 while an item is gone,
    # and it cannot tell which items the nine are. Pinning the last item
    # bounds the list at its end: a truncated list or a replaced item fails
    # here even when the count still reads 9.
    assert_file_grep '^  9\. The codebase summaries' "$RENDERED" \
        "$RENDERED_NAME ends the handover list at the codebase summaries"
    assert_file_grep 'You may be a fresh instance respawned mid-run; reconstruct your state from' \
        "$RENDERED" "$RENDERED_NAME carries the fresh-instance sentence"
    # The sentence's second clause is the one that forbids rebuilding from
    # conversation, and it sits on the template's next line: a pattern that
    # stops at "mid-run" (or at "reconstruct your state from") lets a later
    # pass drop the tail and still pass, and the golden fixtures cannot catch
    # it because they are regenerated from the same template.
    assert_file_grep 'these files and .git log., never from conversation' \
        "$RENDERED" "$RENDERED_NAME forbids reconstructing from conversation"
    # A second home for any of these anchors is the design's single-home rule
    # broken, and one grep per anchor cannot see a duplicate: a Step 3 coder
    # appending the respawn sentence to the "- Review budgets:" bullet would
    # leave every assertion above green. The Manager files' count pins the
    # sentence itself, which also catches a duplicate trimmed of its label.
    # Its pattern is case-insensitive: the bullet it would be appended to ends
    # with a period, so the natural prose form of that mistake opens a new
    # sentence ("Respawn the Coder after …"), and any case-sensitive count
    # misses some spelling of it (a heading's capitals, a lower-cased
    # "coder"). The subagent files assert the opposite: the imperative must
    # not appear at all, because only the Manager spawns and retires.
    assert_eq 1 "$(grep -cE '^- Handover reading list, in this order, from' "$RENDERED")" \
        "$RENDERED_NAME homes the handover reading list once"
    assert_eq 1 "$(grep -cE 'You may be a fresh instance respawned mid-run; reconstruct your state from' "$RENDERED")" \
        "$RENDERED_NAME homes the fresh-instance sentence once"
    # Only the Manager spawns and retires subagents, so only its files carry
    # the imperative; the subagent files state the same limits as lifecycle
    # context and must not read as if they could respawn (design Appendix E).
    case "$RENDERED_NAME" in
        manager-prompt.md|agents/pdd-manager.toml)
            assert_file_grep 'after 3 review round\(s\); start the final' "$RENDERED" \
                "$RENDERED_NAME renders the Reviewer respawn limit"
            assert_eq 1 "$(grep -cE '^- Respawn limits: respawn the Coder after' "$RENDERED")" \
                "$RENDERED_NAME homes the Respawn limits bullet once"
            assert_eq 1 "$(grep -ciE 'respawn the coder after' "$RENDERED")" \
                "$RENDERED_NAME homes the respawn sentence once"
            ;;
        *)
            assert_file_grep 'after 3 review round\(s\); the final review' "$RENDERED" \
                "$RENDERED_NAME renders the Reviewer respawn limit"
            assert_eq 1 "$(grep -cE '^- Respawn limits \(enforced by the Manager\): the Coder is retired after' "$RENDERED")" \
                "$RENDERED_NAME homes the informational Respawn limits bullet once"
            assert_eq 0 "$(grep -ciE 'respawn the coder after' "$RENDERED")" \
                "$RENDERED_NAME does not carry the Manager's imperative"
            ;;
    esac
done

# The budgets bullet is the most-read line of both manager files, so it must not
# state the split as if the basic reviewer always served its first floor(n/2)
# rounds: an early basic ship hands the remaining rounds to the advanced
# reviewer, so the summary carries the same "at most" qualifier as the reviewer
# scopes and Phase 4. Line-bound, because the templates wrap the sentence.
for MANAGER_NAME in manager-prompt.md agents/pdd-manager.toml; do
    assert_file_grep 'rounds \(at most the$' "$GC_RUN/vibe/$MANAGER_NAME" \
        "$MANAGER_NAME qualifies the basic reviewer's floor(n/2) rounds"
    assert_file_grep '^  first floor\(n/2\) with the basic reviewer, the rest with the advanced$' \
        "$GC_RUN/vibe/$MANAGER_NAME" \
        "$MANAGER_NAME keeps the basic/advanced split in the budgets bullet"
done

# The golden fixture renders the documented defaults 2/3, so a template that
# hard-codes those numbers instead of using the placeholders would pass every
# assertion above; the 4/1 fixture proves the numbers come from the arguments.
for RENDERED_NAME in manager-prompt.md \
    agents/pdd-manager.toml agents/pdd-architect.toml agents/pdd-coder.toml \
    agents/pdd-reviewer-basic.toml agents/pdd-reviewer-advanced.toml; do
    RENDERED="$GC_LIMITS_RUN/vibe/$RENDERED_NAME"
    assert_file_grep '4 coding round\(s\) and each Reviewer config' "$RENDERED" \
        "$RENDERED_NAME renders the explicit coding-round limit"
    case "$RENDERED_NAME" in
        manager-prompt.md|agents/pdd-manager.toml)
            assert_file_grep 'after 1 review round\(s\); start the final' "$RENDERED" \
                "$RENDERED_NAME renders the explicit reviewer-round limit"
            ;;
        *)
            assert_file_grep 'after 1 review round\(s\); the final review' "$RENDERED" \
                "$RENDERED_NAME renders the explicit reviewer-round limit"
            ;;
    esac
done

for REVIEWER in pdd-reviewer-basic pdd-reviewer-advanced; do
    RENDERED="$GC_RUN/vibe/agents/$REVIEWER.toml"
    assert_file_grep 'list and read every previous round for the sequence' \
        "$RENDERED" "$REVIEWER reads every previous review round"
    assert_file_grep "Read every previous round's rebuttal before deciding" \
        "$RENDERED" "$REVIEWER reads every previous rebuttal"
    # C5 rule 2 reads the reviewer config off each review file's first line,
    # so each variant must demand its own identity there: one hard-coded
    # name, or a placeholder that stopped rendering, fails the other variant
    # and makes both configs count the same rounds.
    assert_file_grep "make the file.s first line exactly .Reviewer: $REVIEWER." \
        "$RENDERED" "$REVIEWER requires its own author line, first line"
    assert_file_grep 'an early basic ship leaves later basic-range round' \
        "$RENDERED" "$REVIEWER states why the round number cannot name the author"
done
# The scope sentence names the rounds each variant serves; "the first
# floor(n/2) rounds" would re-state the retired index attribution, because a
# basic loop that ships early hands a basic-range round to the advanced
# reviewer.
assert_file_grep 'at most floor\(n/2\) rounds, stopping as soon as a' \
    "$GC_RUN/vibe/agents/pdd-reviewer-basic.toml" \
    "the basic reviewer stops its rounds as soon as a review ships"
assert_file_grep 'the rounds after its basic loop ships or' \
    "$GC_RUN/vibe/agents/pdd-reviewer-advanced.toml" \
    "the advanced reviewer serves the rounds the basic loop leaves"

# The design commit key appears in the Overview note and in Step 1's routing
# rule, so the assertion pins the Overview's own continuation instead of a
# bare phrase both lines satisfy.
assert_file_grep 'PDD design for feature/gen` commit exists, which' \
    "$GC_RUN/vibe/agents/pdd-architect.toml" \
    "the architect keys the two-instance split on the design commit"
assert_file_grep 'without that commit you are instance 1 while' \
    "$GC_RUN/vibe/agents/pdd-architect.toml" \
    "the architect routes instance 1 on the design commit and the log line"
assert_file_grep 'read all previous design review rounds and all their rebuttals' \
    "$GC_RUN/vibe/agents/pdd-architect.toml" \
    "the architect reads every previous design review and rebuttal"
assert_file_grep 'reconstruct step m and round n from the plan' \
    "$GC_RUN/vibe/agents/pdd-coder.toml" \
    "the coder reconstructs the step and round from disk"

group "gen_container_config.py: manager respawn protocol"

# Design C5 rules 1-7 plus C3's Phase 1 split and Phase 6 re-read rule land in
# both manager files: the prompt in its "Instance respawn protocol"
# subsection, the agent file in the named steps that own each rule. Each rule
# keeps its own bold name in both files, so a dropped or renamed rule fails
# here even when the surrounding text survives. The limit assertions are the
# second home of the rendered numbers on purpose: the Respawn limits bullet
# pins the limits themselves, and these pin the numbers inside the rule that
# applies them.
GC_PROMPT="$GC_RUN/vibe/manager-prompt.md"
assert_file_grep '^### Instance respawn protocol \(rules 1-7\)$' "$GC_PROMPT" \
    "the manager prompt has the instance respawn protocol subsection"

for MANAGER_NAME in manager-prompt.md agents/pdd-manager.toml; do
    MANAGER_FILE="$GC_RUN/vibe/$MANAGER_NAME"
    for RULE in 'Instance naming and ordinals' 'Counters' 'Retirement' \
        'Fresh final-review pair' 'Handover' 'Review-trail naming' \
        'On-disk trace'; do
        assert_file_grep "\*\*$RULE\.\*\*" "$MANAGER_FILE" \
            "$MANAGER_NAME carries the $RULE rule"
    done
    # Rule 1's ordinal counts `## Respawn log` lines per agent config and rule
    # 2's since-last-respawn value subtracts the logged retired rounds; both
    # name the artifact they count, or a resumed Manager cannot rebuild them.
    assert_file_grep '1 \+ the number of .## Respawn log. lines' "$MANAGER_FILE" \
        "$MANAGER_NAME counts the ordinal from the respawn-log lines"
    assert_file_grep 'run total minus the rounds recorded' "$MANAGER_FILE" \
        "$MANAGER_NAME subtracts the retired rounds from the run total"
    # Reviewer attribution (C5 rule 2): the counter is read off each review
    # file's own `Reviewer:` first line, never off the round number, because
    # the advanced loop continues the basic loop's numbering — a basic loop
    # that ships early leaves later basic-range numbers to the advanced
    # reviewer, so the old "n at most floor(N/2) means basic" rule counted the
    # wrong config and retired reviewers at the wrong time. The positive
    # assertions pin the author line as the rule; the negative ones are what
    # fails if that index formula is restored.
    assert_file_grep 'read off the file.s own author line' "$MANAGER_FILE" \
        "$MANAGER_NAME attributes a review by its author line"
    assert_file_grep 'Reviewer: pdd-reviewer-basic. or' "$MANAGER_FILE" \
        "$MANAGER_NAME names the basic reviewer author line"
    assert_file_grep 'Reviewer: pdd-reviewer-advanced., so attribute each file' \
        "$MANAGER_FILE" \
        "$MANAGER_NAME names the advanced reviewer author line"
    assert_file_grep 'author from n: the advanced loop continues' \
        "$MANAGER_FILE" \
        "$MANAGER_NAME refuses to derive the author from the round number"
    assert_file_not_grep 'with n at most' "$MANAGER_FILE" \
        "$MANAGER_NAME no longer attributes by the old n-at-most formula"
    assert_file_not_grep 'step reviews with' "$MANAGER_FILE" \
        "$MANAGER_NAME no longer gives the advanced reviewer the larger n"
    assert_file_not_grep 'applying that split' "$MANAGER_FILE" \
        "$MANAGER_NAME no longer reconstructs R by applying the split"
    # Both numbers of the state most likely to drift: a swapped or hard-coded
    # limit inside the rule that retires instances would survive the budgets
    # assertions on the Respawn limits bullet. Pattern and fixture pairing are
    # line-bound because the templates wrap the sentence.
    assert_file_grep '3 review round\(s\) for each reviewer' "$MANAGER_FILE" \
        "$MANAGER_NAME renders the reviewer limit inside the retirement rule"
    assert_file_grep '2 coding round\(s\) for .pdd-coder.' "$MANAGER_FILE" \
        "$MANAGER_NAME renders the Coder limit inside the retirement rule"
    # The 1a/1b split: two separate spawn messages and one design commit after
    # the second returns. A single-delegation design phase would still pass
    # every other assertion in this group.
    assert_file_grep 'Delegation 1a \(instance 1\)' "$MANAGER_FILE" \
        "$MANAGER_NAME names delegation 1a as architect instance 1"
    assert_file_grep 'Delegation 1b \(instance 2\)' "$MANAGER_FILE" \
        "$MANAGER_NAME names delegation 1b as architect instance 2"
    assert_file_grep 'once, after 1b returns' "$MANAGER_FILE" \
        "$MANAGER_NAME commits the design once, after delegation 1b"
    # The design commit is where rule 7's architect line lands, and Phase 1 /
    # Step 2 is where the commit is made: saying so there is what keeps the
    # line from falling between the two delegations that share the commit.
    assert_file_grep 'including the .pdd-architect. line the on-disk trace' \
        "$MANAGER_FILE" "$MANAGER_NAME commits the architect line with the design"
    # The general resume rule ("finish the interrupted round and commit it with
    # that phase's message") must carve the design phase out where it lives:
    # the design phase's message is the very commit Phase 1/Step 2 forbids
    # before 1b and routes on as "both instances done", so an unconditional
    # rule would let a mid-1a resume skip the detailed design.
    assert_file_grep 'is the exception: delegations 1a and 1b share the single' \
        "$MANAGER_FILE" "$MANAGER_NAME excepts the design phase from the resume commit"
    assert_file_grep 'a dirty tree from an interrupted 1a stays uncommitted' \
        "$MANAGER_FILE" "$MANAGER_NAME leaves an interrupted 1a uncommitted"
    # Rule 4 forces the fresh pair below the limits; a Manager that only
    # respawned at the limits would never start the final review fresh.
    assert_file_grep 'fresh .pdd-coder. and' "$MANAGER_FILE" \
        "$MANAGER_NAME spawns the fresh Coder for the final review"
    # Rule 7 (C5): the on-disk `## Respawn log` trace. Every retirement and
    # respawn appends one line to summary.md in the exact format below, before
    # the fresh instance is spawned — the log is what makes rule 1's ordinals
    # and rule 2's since-last-respawn subtraction reconstructable on resume,
    # and what makes an ignored protocol fail the live suite. The format is
    # pinned verbatim: a Manager copying a reworded format writes lines
    # nothing can parse.
    LOG_FORMAT='`- \{agent_config\} instance \{ordinal\} retired after \{rounds\} round\(s\)`'
    assert_file_grep "$LOG_FORMAT" "$MANAGER_FILE" \
        "$MANAGER_NAME pins the respawn-log line format"
    assert_file_grep '.## Respawn log. section of summary.md, written below' \
        "$MANAGER_FILE" "$MANAGER_NAME writes the respawn log below the parameters"
    assert_file_grep '.## Project parameters. and committed with .git add -f' \
        "$MANAGER_FILE" "$MANAGER_NAME commits the respawn log like the parameters"
    # The section is the Manager's to create: the live suite asserts the
    # heading, and a line appended outside any section would not exist once a
    # human reads summary.md.
    assert_file_grep 'creating that section if it is missing' "$MANAGER_FILE" \
        "$MANAGER_NAME creates the respawn-log section when it is missing"
    assert_file_grep 'Append the line before the fresh' "$MANAGER_FILE" \
        "$MANAGER_NAME appends the log line before spawning the replacement"
    # The architect's 1a→1b retirement is the line every live run must record:
    # it is deterministic because the split is unconditional, and it rides the
    # design commit Phase 1 / Step 2 makes.
    assert_file_grep '`- pdd-architect instance 1 retired after 1 round\(s\)`' \
        "$MANAGER_FILE" "$MANAGER_NAME logs the architect 1a retirement"
    assert_file_grep 'The split is unconditional, so that line is deterministic' \
        "$MANAGER_FILE" "$MANAGER_NAME makes the architect line deterministic"
    assert_file_grep 'and rides the design commit .PDD design for feature/gen.' \
        "$MANAGER_FILE" "$MANAGER_NAME rides the design commit with the architect line"
    # The final-review fresh pair (rule 4) is the other set of lines that is
    # mandatory at both limits 1: appended at loop start, they ride the first
    # final-review commit, so every run's log names the pair.
    assert_file_grep 'lines are appended at loop start and ride the first' \
        "$MANAGER_FILE" "$MANAGER_NAME appends the final pair's lines at loop start"
    assert_file_grep '`PDD final review round \{n\}` commit\.' "$MANAGER_FILE" \
        "$MANAGER_NAME rides the first final-review commit with the pair's lines"
    assert_file_grep 'cross-check the log against the counters reconstructed per' \
        "$MANAGER_FILE" "$MANAGER_NAME cross-checks the log against the counters"
    # The Phase 6 re-read rule (R5): both halves, because re-reading one file
    # and deriving the summary from memory is exactly the failure.
    assert_file_grep '[Rr]e-read the latest .design/detailed-design.md. and' \
        "$MANAGER_FILE" "$MANAGER_NAME re-reads the latest design before the PR summary"
    assert_file_grep '.implementation/plan.md. from disk before writing .## PR summary.' \
        "$MANAGER_FILE" "$MANAGER_NAME re-reads the plan from disk before the PR summary"
    # The workflow diagram is annotated with the four respawn points design C3
    # names; the byte-identical comparison elsewhere proves both files carry
    # the same diagram, and this loop proves the diagram has them at all. The
    # two limit labels say "before each ...", not "on this edge", because rule
    # 3 checks before every delegation, including coder fix rounds and every
    # basic round.
    for POINT in '1a returns: instance 1 retires' \
        'before each coder delegation: retire at' \
        'before each review, retire at' \
        'Fresh coder and fresh advanced reviewer'; do
        assert_file_grep "$POINT" "$MANAGER_FILE" \
            "$MANAGER_NAME marks a respawn point in the workflow diagram: $POINT"
    done
done

# The limits inside the retirement rule must come from the arguments, not from
# hard-coded defaults: the default fixture above cannot tell them apart.
for MANAGER_NAME in manager-prompt.md agents/pdd-manager.toml; do
    MANAGER_FILE="$GC_LIMITS_RUN/vibe/$MANAGER_NAME"
    assert_file_grep '1 review round\(s\) for each reviewer' "$MANAGER_FILE" \
        "$MANAGER_NAME renders the explicit reviewer limit in the retirement rule"
    assert_file_grep '4 coding round\(s\) for .pdd-coder.' "$MANAGER_FILE" \
        "$MANAGER_NAME renders the explicit Coder limit in the retirement rule"
done

group "gen_container_config.py: read-only mount collisions"

GC_COLLIDE="$GC_DIR/collide-checkout"
GC_COLLIDE_RUN="${GC_COLLIDE}.run"
mkdir -p "$GC_COLLIDE/.agents/planning/main"
run_split env MISTRAL_API_KEY="fixture-key-123" "$GEN_CONFIG" \
    --checkout-root "$GC_COLLIDE" \
    --project-git-branch main \
    --read-only-mount-paths "/one/dep,/two/dep,/three/dep"
assert_rc 0 "the collision fixture exits 0"
assert_grep 'PDD_RO_PATHS.*/ro/dep,/ro/dep_2,/ro/dep_3' \
    "basename collisions get _2 and _3 suffixes"
assert_grep '--add-dir /ro/dep_2' "prints the first suffixed grant"
assert_grep '--add-dir /ro/dep_3' "prints the second suffixed grant"
assert_file_grep '/ro/dep_2' "$GC_COLLIDE_RUN/vibe/manager-prompt.md" \
    "the agent context lists the suffixed mount"
assert_not_grep '/one/dep' "collision host paths do not leak into the table"

group "gen_container_config.py: no read-only mounts"

GC_PLAIN="$GC_DIR/plain-checkout"
GC_PLAIN_RUN="${GC_PLAIN}.run"
mkdir -p "$GC_PLAIN/.agents/planning/main"
run_split env MISTRAL_API_KEY="fixture-key-123" "$GEN_CONFIG" \
    --checkout-root "$GC_PLAIN" \
    --project-git-branch main
assert_rc 0 "the no-mount fixture exits 0"
assert_grep 'PDD_RO_PATHS.*No read-only reference mounts' \
    "leaves the PDD_RO_PATHS value empty"
assert_not_grep 'PDD_RO_PATHS.*\(none\)' "prints no placeholder from the empty case"
assert_not_grep '--add-dir /ro/' "prints no add-dir grants"
assert_file_grep 'No `/ro/\*` read-only reference mounts' \
    "$GC_PLAIN_RUN/vibe/manager-prompt.md" "the agent context says there are no mounts"

group "gen_container_config.py: the generator never touches the key"

GC_NOKEY="$GC_DIR/nokey-checkout"
GC_NOKEY_RUN="${GC_NOKEY}.run"
mkdir -p "$GC_NOKEY/.agents/planning/main"
# R3: the key travels as --env MISTRAL_API_KEY, so an exported key changes
# nothing here — no key file, no key value anywhere, no warning about it.
run_split env MISTRAL_API_KEY="secret-value" "$GEN_CONFIG" \
    --checkout-root "$GC_NOKEY" \
    --project-git-branch main
assert_rc 0 "the keyed fixture exits 0"
assert_missing "$GC_NOKEY_RUN/env.txt" "writes no env.txt even with the key set"
assert_missing "$GC_NOKEY_RUN/vibe/env.txt" \
    "writes no env.txt inside the mounted subtree"
assert_no_key_under "$GC_NOKEY_RUN" "secret-value" \
    "the key value appears nowhere under the run directory"
assert_err_not_grep 'MISTRAL_API_KEY' "reads no key and warns about none"
assert_err_not_grep 'env\.txt' "mentions no env.txt for a fresh run directory"

# A stale env.txt from an older version is removed on regeneration with a
# stderr note, so no copy of the key survives beside the checkout (R6).
printf 'MISTRAL_API_KEY=stale-key\n' > "$GC_NOKEY_RUN/env.txt"
run_split env MISTRAL_API_KEY="secret-value" "$GEN_CONFIG" \
    --checkout-root "$GC_NOKEY" \
    --project-git-branch main
assert_rc 0 "regenerating over a stale env.txt exits 0"
assert_missing "$GC_NOKEY_RUN/env.txt" "removes the stale env.txt"
assert_err_grep 'removed stale .*env\.txt' "notes the removal on stderr"
assert_err_grep '~/.mistral_key' "says where the key comes from now"
assert_no_key_under "$GC_NOKEY_RUN" "stale-key" \
    "the stale key value is gone from the run directory"

# An unremovable leftover only warns: regeneration must never be blocked. The
# fixture is a directory in place of the file, so unlink() fails for every
# user (a read-only run directory cannot model EACCES when the suite runs as
# root).
mkdir "$GC_NOKEY_RUN/env.txt"
run_split env MISTRAL_API_KEY="secret-value" "$GEN_CONFIG" \
    --checkout-root "$GC_NOKEY" \
    --project-git-branch main
assert_rc 0 "an unremovable env.txt does not block regeneration"
assert_exists "$GC_NOKEY_RUN/env.txt" "leaves what it cannot remove"
assert_err_grep 'cannot remove the stale .*env\.txt' "warns about the leftover"
rmdir "$GC_NOKEY_RUN/env.txt"

assert_exists "$GC_NOKEY_RUN/params.json" "still writes the parameter record"

group "gen_container_config.py: a wrapper git work tree is not special"

GC_WRAPPER="$GC_DIR/wrapper-repo"
GC_WRAPPER_CHECKOUT="$GC_WRAPPER/checkouts/wrap"
GC_WRAPPER_RUN="${GC_WRAPPER_CHECKOUT}.run"
new_repo "$GC_WRAPPER"
mkdir -p "$GC_WRAPPER/checkouts"
git clone --no-local "$GC_WRAPPER" "$GC_WRAPPER_CHECKOUT" >/dev/null 2>&1
git -C "$GC_WRAPPER_CHECKOUT" checkout -q -b feature/wrap
mkdir -p "$GC_WRAPPER_CHECKOUT/.agents/planning/feature/wrap"

# R3: the placement guard is gone. The run directory holds no secret, so a
# checkout inside another repository's work tree is an ordinary checkout,
# with and without an ignored *.run/.
run_split env MISTRAL_API_KEY="fixture-key-123" "$GEN_CONFIG" \
    --checkout-root "$GC_WRAPPER_CHECKOUT" \
    --project-git-branch feature/wrap
assert_rc 0 "a checkout inside a wrapper work tree exits 0"
assert_exists "$GC_WRAPPER_RUN/params.json" "writes the parameter record"
assert_missing "$GC_WRAPPER_RUN/env.txt" \
    "writes no key file into the wrapper work tree"
assert_no_key_under "$GC_WRAPPER" "fixture-key-123" \
    "the key value appears nowhere in the wrapper work tree"
assert_err_not_grep 'is not ignored there' \
    "no longer refuses the wrapper placement"
assert_err_not_grep '\.gitignore' "no longer asks for a .gitignore entry"

printf 'MISTRAL_API_KEY=stale\n' > "$GC_WRAPPER_RUN/env.txt"
run_split "$GEN_CONFIG" \
    --checkout-root "$GC_WRAPPER_CHECKOUT" \
    --project-git-branch feature/wrap
assert_rc 0 "regenerating over a planted env.txt in a wrapper repo exits 0"
assert_missing "$GC_WRAPPER_RUN/env.txt" "removes the planted env.txt"
assert_err_grep 'removed stale .*env\.txt' "notes the removal on stderr"

printf '*.run/\n' > "$GC_WRAPPER/.gitignore"
run_split "$GEN_CONFIG" \
    --checkout-root "$GC_WRAPPER_CHECKOUT" \
    --project-git-branch feature/wrap
assert_rc 0 "an ignored run directory still exits 0"
assert_exists "$GC_WRAPPER_RUN/params.json" "writes the parameter record there too"
assert_missing "$GC_WRAPPER_RUN/env.txt" "writes no key file when *.run/ is ignored"
assert_no_key_under "$GC_WRAPPER_RUN" "fixture-key" \
    "no key value in the ignored run directory either"

group "gen_container_config.py: guards"

run_split "$GEN_CONFIG" --help
assert_rc 0 "generator --help exits 0"
assert_grep 'usage: gen_container_config\.py' "generator --help prints usage"

run_split "$GEN_CONFIG" --project-git-branch main
assert_rc 2 "a missing checkout root exits 2"
assert_err_grep 'checkout-root is required' "names the missing checkout root"

run_split "$GEN_CONFIG" --checkout-root "$GC_DIR/does-not-exist" --project-git-branch main
assert_rc 2 "a missing checkout directory exits 2"
assert_err_grep 'not a directory' "explains the missing checkout directory"

run_split "$GEN_CONFIG" \
    --checkout-root "$GC_CHECKOUT" \
    --project-git-branch main \
    --harness opencode
assert_rc 2 "an unsupported harness exits 2"
assert_err_grep "unsupported harness: opencode" "names the unsupported harness"

run_split "$GEN_CONFIG" \
    --checkout-root "$GC_CHECKOUT" \
    --project-git-branch main \
    --read-only-mount-paths "/"
assert_rc 2 "the root path as a read-only mount exits 2"
assert_err_grep 'invalid read_only_mount_paths entry' "names the invalid mount path"

run_split "$GEN_CONFIG" \
    --checkout-root "$GC_CHECKOUT" \
    --project-git-branch main \
    --max-final-review-rounds 0
assert_rc 2 "a zero review budget exits 2"
assert_err_grep 'positive integer' "explains the positive integer requirement"

GC_INT="$GC_DIR/integer-checkout"
mkdir -p "$GC_INT"
run_split env MISTRAL_API_KEY=x "$GEN_CONFIG" \
    --checkout-root "$GC_INT" \
    --project-git-branch main \
    --max-coding-rounds-per-coder 0
assert_rc 2 "a zero coding-round limit exits 2"
assert_err_grep 'positive integer' "explains the coding-round integer requirement"
assert_missing "${GC_INT}.run" "writes no run directory for a zero coding-round limit"

run_split env MISTRAL_API_KEY=x "$GEN_CONFIG" \
    --checkout-root "$GC_INT" \
    --project-git-branch main \
    --max-review-rounds-per-reviewer x
assert_rc 2 "a non-integer reviewer-round limit exits 2"
assert_err_grep 'positive integer' "explains the reviewer-round integer requirement"
assert_missing "${GC_INT}.run" "writes no run directory for a non-integer reviewer-round limit"

run_split "$GEN_CONFIG" --unknown
assert_rc 2 "an unknown generator option exits 2"
assert_err_grep 'unknown option' "names the unknown generator option"

# --- launch_container.py ----------------------------------------------------

group "launch_container.py: fixture and image check"

LAUNCH_DIR="$WORK_DIR/launch"
LAUNCH_BIN="$LAUNCH_DIR/bin"
LAUNCH_HOME="$LAUNCH_DIR/home"
LAUNCH_SRC="$LAUNCH_DIR/source"
LAUNCH_CHECKOUT="$LAUNCH_DIR/checkout"
LAUNCH_RUN="${LAUNCH_CHECKOUT}.run"
LAUNCH_LOG="$LAUNCH_DIR/docker.log"
LAUNCH_IDENTITY="$LAUNCH_HOME/gitconfig"
rm -rf "$LAUNCH_DIR"
mkdir -p "$LAUNCH_BIN" "$LAUNCH_HOME/.cargo" "$LAUNCH_HOME/.gradle" \
    "$LAUNCH_HOME/.m2" "$LAUNCH_DIR/ro-src/dep"

cat > "$LAUNCH_BIN/docker" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${DOCKER_STUB_LOG:?}"
case "${1:-}" in
    image)
        [[ "${DOCKER_STUB_IMAGE_MISSING:-0}" == "1" ]] && exit 1
        exit 0
        ;;
    ps)
        if [[ -n "${DOCKER_STUB_NAMES:-}" ]]; then
            printf '%s\n' "$DOCKER_STUB_NAMES"
        fi
        exit 0
        ;;
    build)
        if [[ "${DOCKER_STUB_BUILD_FAIL:-0}" == "1" ]]; then
            echo "simulated docker build failure" >&2
            exit 1
        fi
        echo "stub build progress"
        exit 0
        ;;
    run)
        # Optional hook: record the key value the docker client resolves from
        # its inherited environment (docker run --env FILE would forward it).
        if [[ -n "${DOCKER_STUB_ENV_DUMP:-}" ]]; then
            printf '%s' "${MISTRAL_API_KEY-}" > "$DOCKER_STUB_ENV_DUMP"
        fi
        if [[ "${DOCKER_STUB_RUN_FAIL:-0}" == "1" ]]; then
            echo "simulated docker run failure" >&2
            exit 1
        fi
        echo "stub-container-id"
        exit 0
        ;;
esac
exit 0
STUB
chmod +x "$LAUNCH_BIN/docker"

printf 'registry=https://example.com\n' > "$LAUNCH_HOME/.npmrc"
printf '[init]\n\tdefaultBranch = main\n' > "$LAUNCH_HOME/.gitconfig"
printf 'tool config\n' > "$LAUNCH_HOME/.toolrc"
printf 'extra tool\n' > "$LAUNCH_DIR/extra-tool"
# The launcher reads the raw key from Path.home()/.mistral_key (mode 600), so
# every HOME a launcher run uses carries the fixture key. $LAUNCH_NOID_ENV and
# $LAUNCH_NAMEONLY_ENV share $LAUNCH_HOME.
printf 'fixture-key\n' > "$LAUNCH_HOME/.mistral_key"
chmod 600 "$LAUNCH_HOME/.mistral_key"
git config --file "$LAUNCH_IDENTITY" user.name "Fixture User"
git config --file "$LAUNCH_IDENTITY" user.email "fixture@example.com"

new_repo "$LAUNCH_SRC"
git -C "$LAUNCH_SRC" branch feature/login
git -C "$LAUNCH_SRC" remote add origin https://example.com/org/repo.git
git clone --no-local "$LAUNCH_SRC" "$LAUNCH_CHECKOUT" >/dev/null 2>&1
git -C "$LAUNCH_CHECKOUT" checkout -q feature/login
mkdir -p "$LAUNCH_CHECKOUT/.agents/planning/feature/login"

run_split "$GEN_CONFIG" \
    --checkout-root "$LAUNCH_CHECKOUT" \
    --project-git-branch feature/login \
    --max-design-review-rounds 4 \
    --max-impl-step-review-rounds 3 \
    --max-final-review-rounds 2 \
    --max-coding-rounds-per-coder 6 \
    --max-review-rounds-per-reviewer 7 \
    --read-only-mount-paths "$LAUNCH_DIR/ro-src/dep"
assert_rc 0 "the launch fixture's run directory generates"

LAUNCH_ENV=(env -u MISTRAL_API_KEY PATH="$LAUNCH_BIN:$PATH" HOME="$LAUNCH_HOME" \
    XDG_CONFIG_HOME="$LAUNCH_HOME/.config" GIT_CONFIG_NOSYSTEM=1 \
    GIT_CONFIG_GLOBAL="$LAUNCH_IDENTITY" DOCKER_STUB_LOG="$LAUNCH_LOG")
LAUNCH_ARGS=(--checkout-root "$LAUNCH_CHECKOUT" --project-git-branch feature/login \
    --project-git-repo "$LAUNCH_SRC" --max-design-review-rounds 4 \
    --max-impl-step-review-rounds 3 --max-final-review-rounds 2 \
    --max-coding-rounds-per-coder 6 --max-review-rounds-per-reviewer 7 \
    --read-only-mount-paths "$LAUNCH_DIR/ro-src/dep")
LAUNCH_UID_GID="$(id -u):$(id -g)"

: > "$LAUNCH_LOG"
run_split "${LAUNCH_ENV[@]}" \
    DOCKER_STUB_IMAGE_MISSING=1 "$LAUNCH" "${LAUNCH_ARGS[@]}"
assert_rc 3 "a missing image exits 3"
assert_err_grep 'docker image autonomous-pdd:latest not found' "names the missing image"
assert_err_grep 'python3 .*scripts/setup\.py' "prints the absolute setup command"
assert_out_is "" "prints no report when the image is missing"
assert_file_grep '^image inspect autonomous-pdd:latest$' "$LAUNCH_LOG" \
    "checks the image before anything else"
assert_file_not_grep '^run ' "$LAUNCH_LOG" "does not start the container"

group "launch_container.py: docker run construction"

: > "$LAUNCH_LOG"
run_split "${LAUNCH_ENV[@]}" "$LAUNCH" \
    "${LAUNCH_ARGS[@]}" \
    --tools-mount-paths "$LAUNCH_HOME/.toolrc,$LAUNCH_DIR/extra-tool,$LAUNCH_DIR/missing-tool"
assert_rc 0 "the launcher exits 0"
assert_grep '^Container: feature-login$' "names the sanitized container"
assert_grep 'Follow logs: docker logs -f feature-login' "prints the logs command"
assert_grep 'Open a shell: docker exec -it feature-login bash' "prints the shell command"
assert_grep "PR summary: $LAUNCH_CHECKOUT/.agents/planning/feature/login/summary.md" \
    "prints the PR summary location"
assert_grep 'mounted read-write at /workspace' "prints the live-mount caution"
assert_grep "git -C $LAUNCH_CHECKOUT remote set-url origin https://example.com/org/repo.git" \
    "prints the set-url command from the source origin"
assert_grep "git -C $LAUNCH_CHECKOUT push -u origin feature/login" \
    "prints the push command"

assert_file_grep '--name feature-login' "$LAUNCH_LOG" "names the container on docker run"
assert_file_grep "--user $LAUNCH_UID_GID" "$LAUNCH_LOG" \
    "runs the session as the invoking host user"
assert_file_grep '--env MISTRAL_API_KEY' "$LAUNCH_LOG" \
    "passes the key by name only"
assert_file_not_grep '--env-file' "$LAUNCH_LOG" "passes no env file"
assert_file_not_grep 'fixture-key' "$LAUNCH_LOG" \
    "keeps the key value out of the docker argv"
assert_file_grep '-e PDD_PROJECT_DIR=/workspace/.agents/planning/feature/login' \
    "$LAUNCH_LOG" "passes PDD_PROJECT_DIR"
assert_file_grep '-e PDD_CHECKOUT=/workspace' "$LAUNCH_LOG" "passes PDD_CHECKOUT"
assert_file_grep '-e PDD_BRANCH=feature/login' "$LAUNCH_LOG" "passes PDD_BRANCH"
assert_file_grep '-e PDD_RO_PATHS=/ro/dep' "$LAUNCH_LOG" "passes PDD_RO_PATHS"
assert_file_grep '-e PDD_MAX_DESIGN_REVIEW_ROUNDS=4' "$LAUNCH_LOG" \
    "passes the design budget"
assert_file_grep '-e PDD_MAX_IMPL_STEP_REVIEW_ROUNDS=3' "$LAUNCH_LOG" \
    "passes the step budget"
assert_file_grep '-e PDD_MAX_FINAL_REVIEW_ROUNDS=2' "$LAUNCH_LOG" \
    "passes the final budget"
assert_file_grep '-e PDD_MAX_CODING_ROUNDS_PER_CODER=6' "$LAUNCH_LOG" \
    "passes the coding-round limit"
assert_file_grep '-e PDD_MAX_REVIEW_ROUNDS_PER_REVIEWER=7' "$LAUNCH_LOG" \
    "passes the reviewer-round limit"
assert_file_grep "-v $LAUNCH_CHECKOUT:/workspace:rw,z" "$LAUNCH_LOG" \
    "mounts the workspace read-write"
assert_file_grep "-v $LAUNCH_DIR/ro-src/dep:/ro/dep:ro,z" "$LAUNCH_LOG" \
    "mounts the reference path read-only"
assert_file_grep "-v $LAUNCH_HOME/.npmrc:/home/agent/.npmrc:ro,z" "$LAUNCH_LOG" \
    "mounts the default .npmrc"
assert_file_grep "-v $LAUNCH_HOME/.gitconfig:/home/agent/.gitconfig:ro,z" "$LAUNCH_LOG" \
    "mounts the default .gitconfig"
assert_file_grep "-v $LAUNCH_HOME/.cargo:/home/agent/.cargo:ro,z" "$LAUNCH_LOG" \
    "mounts the default .cargo"
assert_file_grep "-v $LAUNCH_HOME/.gradle:/home/agent/.gradle:ro,z" "$LAUNCH_LOG" \
    "mounts the default .gradle"
assert_file_grep "-v $LAUNCH_HOME/.m2:/home/agent/.m2:rw,z" "$LAUNCH_LOG" \
    "mounts the Maven cache read-write"
assert_file_grep "-v $LAUNCH_HOME/.toolrc:/home/agent/.toolrc:ro,z" "$LAUNCH_LOG" \
    "mounts a home tool config read-only"
assert_file_grep "-v $LAUNCH_DIR/extra-tool:$LAUNCH_DIR/extra-tool:ro,z" \
    "$LAUNCH_LOG" "mounts a non-home tool config at the same path"
assert_file_not_grep 'missing-tool' "$LAUNCH_LOG" "silently skips a missing tool config"
assert_file_grep "-v $LAUNCH_RUN/vibe:/home/agent/.vibe:rw,z" "$LAUNCH_LOG" \
    "mounts the run directory's vibe subtree"
assert_file_grep 'run -d -i -t' "$LAUNCH_LOG" "starts the container detached"
assert_file_grep '^run .*autonomous-pdd:latest$' "$LAUNCH_LOG" "uses the built image"
assert_file_grep '-e GIT_AUTHOR_NAME=Fixture User' "$LAUNCH_LOG" \
    "passes the clone-resolved author name"
assert_file_grep '-e GIT_COMMITTER_NAME=Fixture User' "$LAUNCH_LOG" \
    "passes the clone-resolved committer name"
assert_file_grep '-e GIT_AUTHOR_EMAIL=fixture@example.com' "$LAUNCH_LOG" \
    "passes the clone-resolved author email"
assert_file_grep '-e GIT_COMMITTER_EMAIL=fixture@example.com' "$LAUNCH_LOG" \
    "passes the clone-resolved committer email"

group "launch_container.py: stale env.txt from an older version"

# R6: the run directory no longer needs env.txt, and a leftover from an older
# version is removed on launch with a stderr note (never a blocker).
printf 'MISTRAL_API_KEY=stale\n' > "$LAUNCH_RUN/env.txt"
: > "$LAUNCH_LOG"
run_split "${LAUNCH_ENV[@]}" "$LAUNCH" "${LAUNCH_ARGS[@]}"
assert_rc 0 "a stale env.txt does not block the launch"
assert_missing "$LAUNCH_RUN/env.txt" "removes the stale env.txt"
assert_err_grep "removed stale .*env\.txt" "notes the removal on stderr"
assert_err_grep '~/.mistral_key' "says where the key comes from now"
assert_file_grep 'run -d -i -t' "$LAUNCH_LOG" "starts the container anyway"
assert_file_not_grep 'MISTRAL_API_KEY=stale' "$LAUNCH_LOG" \
    "keeps the stale value out of argv"

: > "$LAUNCH_LOG"
run_split "${LAUNCH_ENV[@]}" "$LAUNCH" "${LAUNCH_ARGS[@]}"
assert_rc 0 "a run directory without env.txt launches"
assert_err_not_grep 'env\.txt' "says nothing about env.txt when it is absent"

# An unremovable leftover only warns: a resume must never be blocked. The
# fixture is a directory in place of the file, so the unlink fails for every
# user (a read-only run directory cannot model it when the suite runs as root).
mkdir "$LAUNCH_RUN/env.txt"
: > "$LAUNCH_LOG"
run_split "${LAUNCH_ENV[@]}" "$LAUNCH" "${LAUNCH_ARGS[@]}"
assert_rc 0 "an unremovable env.txt does not block the launch"
assert_exists "$LAUNCH_RUN/env.txt" "leaves what it cannot remove"
assert_err_grep 'cannot remove the stale .*env\.txt' "warns about the leftover"
assert_file_grep 'run -d -i -t' "$LAUNCH_LOG" "starts the container anyway"
rmdir "$LAUNCH_RUN/env.txt"

# R6 puts the removal in run-directory validation, so it happens even when
# docker run itself fails: a post-run unlink would leave the leftover beside
# the checkout exactly when the launch aborted.
printf 'MISTRAL_API_KEY=stale\n' > "$LAUNCH_RUN/env.txt"
: > "$LAUNCH_LOG"
run_split "${LAUNCH_ENV[@]}" DOCKER_STUB_RUN_FAIL=1 "$LAUNCH" "${LAUNCH_ARGS[@]}"
assert_rc 3 "a failed docker run exits 3"
assert_file_grep 'run -d -i -t' "$LAUNCH_LOG" "attempts the docker run"
assert_err_grep 'docker run failed' "reports the failed docker run"
assert_missing "$LAUNCH_RUN/env.txt" \
    "removes the stale env.txt before docker run, not after"

group "launch_container.py: container name sanitization and suffixing"

: > "$LAUNCH_LOG"
run_split "${LAUNCH_ENV[@]}" \
    DOCKER_STUB_NAMES=$'feature-login\nfeature-login-1' "$LAUNCH" "${LAUNCH_ARGS[@]}"
assert_rc 0 "the suffixed launch exits 0"
assert_grep '^Container: feature-login-2$' "suffixes a taken container name"
assert_file_grep '--name feature-login-2' "$LAUNCH_LOG" \
    "passes the suffixed name to docker run"

LAUNCH_PLUS="$LAUNCH_DIR/plus-checkout"
git clone --no-local "$LAUNCH_SRC" "$LAUNCH_PLUS" >/dev/null 2>&1
git -C "$LAUNCH_PLUS" checkout -q -b 'feature+login'
mkdir -p "$LAUNCH_PLUS/.agents/planning/feature+login"
run_split "$GEN_CONFIG" \
    --checkout-root "$LAUNCH_PLUS" \
    --project-git-branch 'feature+login'
assert_rc 0 "the plus-branch fixture's run directory generates"
: > "$LAUNCH_LOG"
run_split "${LAUNCH_ENV[@]}" "$LAUNCH" \
    --checkout-root "$LAUNCH_PLUS" --project-git-branch 'feature+login' \
    --project-git-repo "$LAUNCH_SRC"
assert_rc 0 "the plus-branch launch exits 0"
assert_grep '^Container: feature-login$' "sanitizes invalid characters to -"
assert_grep 'push -u origin feature.login' "keeps the branch parameter unchanged"
assert_file_grep '-e PDD_RO_PATHS=' "$LAUNCH_LOG" \
    "passes an empty PDD_RO_PATHS when there are no reference mounts"

LAUNCH_SHORT="$LAUNCH_DIR/short-checkout"
git clone --no-local "$LAUNCH_SRC" "$LAUNCH_SHORT" >/dev/null 2>&1
git -C "$LAUNCH_SHORT" checkout -q -b 'a'
mkdir -p "$LAUNCH_SHORT/.agents/planning/a"
run_split "$GEN_CONFIG" \
    --checkout-root "$LAUNCH_SHORT" \
    --project-git-branch a
assert_rc 0 "the short-branch fixture's run directory generates"
: > "$LAUNCH_LOG"
run_split "${LAUNCH_ENV[@]}" "$LAUNCH" \
    --checkout-root "$LAUNCH_SHORT" --project-git-branch a \
    --project-git-repo "$LAUNCH_SRC"
assert_rc 0 "the short-branch launch exits 0"
assert_grep '^Container: pdd-a$' "pads a one-character name to Docker's minimum"

group "launch_container.py: API key file failures (K1-K7)"

# The launcher reads the raw key from Path.home()/.mistral_key only, so the
# failure cases run in a dedicated home that never gets the happy-path key
# file; each case writes (or removes) the file and asserts exit 3 plus no
# docker run. The checks follow the design's validation order: exists,
# regular file, mode, readable, non-empty, single line, not an assignment.
LAUNCH_KEYLESS="$LAUNCH_DIR/keyless-home"
KEY_FILE="$LAUNCH_KEYLESS/.mistral_key"
rm -rf "$LAUNCH_KEYLESS"
mkdir -p "$LAUNCH_KEYLESS"
LAUNCH_KEYLESS_ENV=(env -u MISTRAL_API_KEY PATH="$LAUNCH_BIN:$PATH" \
    HOME="$LAUNCH_KEYLESS" XDG_CONFIG_HOME="$LAUNCH_KEYLESS/.config" \
    GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$LAUNCH_IDENTITY" \
    DOCKER_STUB_LOG="$LAUNCH_LOG")

: > "$LAUNCH_LOG"
run_split "${LAUNCH_KEYLESS_ENV[@]}" "$LAUNCH" "${LAUNCH_ARGS[@]}"
assert_rc 3 "K1: a missing .mistral_key exits 3"
assert_err_grep 'MISTRAL_API_KEY is not set' "K1: explains the missing key file"
assert_err_grep "editor .*chmod 600 $KEY_FILE" \
    "K1: names the key file and the chmod remedy"
assert_out_is "" "K1: prints no report without the key file"
assert_file_not_grep '^run ' "$LAUNCH_LOG" "K1: does not start the container"

LAUNCH_KEYLESS_CHECKOUT="$LAUNCH_DIR/keyless-checkout"
mkdir -p "$LAUNCH_KEYLESS_CHECKOUT"
: > "$LAUNCH_LOG"
run_split "${LAUNCH_KEYLESS_ENV[@]}" "$LAUNCH" \
    --checkout-root "$LAUNCH_KEYLESS_CHECKOUT" --project-git-branch feature/login
assert_rc 3 "K1: the key check runs before the run-directory check"
assert_err_grep 'MISTRAL_API_KEY is not set' \
    "K1: reports the key before a missing run directory"
assert_file_not_grep '^run ' "$LAUNCH_LOG" \
    "K1: does not start for a keyless checkout without a run directory"

mkdir -p "$KEY_FILE"
: > "$LAUNCH_LOG"
run_split "${LAUNCH_KEYLESS_ENV[@]}" "$LAUNCH" "${LAUNCH_ARGS[@]}"
assert_rc 3 "K2: a .mistral_key directory exits 3"
assert_err_grep 'cannot read' "K2: explains the unreadable key path"
assert_err_grep 'not a regular file' "K2: names the regular-file requirement"
assert_file_not_grep '^run ' "$LAUNCH_LOG" "K2: does not start the container"
rmdir "$KEY_FILE"

printf 'fixture-key\n' > "$KEY_FILE"
chmod 644 "$KEY_FILE"
: > "$LAUNCH_LOG"
run_split "${LAUNCH_KEYLESS_ENV[@]}" "$LAUNCH" "${LAUNCH_ARGS[@]}"
assert_rc 3 "K3: a mode 644 .mistral_key exits 3"
assert_err_grep 'must have mode 600 \(got 0644\)' "K3: reports the wrong mode"
assert_err_grep "chmod 600 $KEY_FILE" "K3: prints the chmod remedy"
assert_file_not_grep '^run ' "$LAUNCH_LOG" "K3: does not start the container"
rm -f "$KEY_FILE"

# K4 is the OSError branch. A mode-000 file cannot model it (the suite user
# owns the file, and root ignores the bits), but a self-referential symlink
# raises ELOOP for every user, so the case stays hermetic.
ln -s .mistral_key "$KEY_FILE"
: > "$LAUNCH_LOG"
run_split "${LAUNCH_KEYLESS_ENV[@]}" "$LAUNCH" "${LAUNCH_ARGS[@]}"
assert_rc 3 "K4: an unreadable .mistral_key exits 3"
assert_err_grep 'cannot read' "K4: explains the unreadable key file"
assert_file_not_grep '^run ' "$LAUNCH_LOG" "K4: does not start the container"
rm -f "$KEY_FILE"

# An undecodable file and a NUL-bearing file must stay inside the exit-3
# contract: no Python traceback (exit 1) and the usual launcher message.
printf '\377\376fixture-key\n' > "$KEY_FILE"
chmod 600 "$KEY_FILE"
: > "$LAUNCH_LOG"
run_split "${LAUNCH_KEYLESS_ENV[@]}" "$LAUNCH" "${LAUNCH_ARGS[@]}"
assert_rc 3 "a non-UTF-8 .mistral_key exits 3"
assert_err_grep 'cannot read' "explains the undecodable key file"
assert_err_not_grep 'Traceback' "prints no traceback for a non-UTF-8 key"
assert_file_not_grep '^run ' "$LAUNCH_LOG" "does not start the container"

printf 'fixture-key\000x\n' > "$KEY_FILE"
chmod 600 "$KEY_FILE"
: > "$LAUNCH_LOG"
run_split "${LAUNCH_KEYLESS_ENV[@]}" "$LAUNCH" "${LAUNCH_ARGS[@]}"
assert_rc 3 "a NUL byte in .mistral_key exits 3"
assert_err_grep 'without NUL bytes' "explains the NUL byte"
assert_err_not_grep 'Traceback' "prints no traceback for a NUL byte"
assert_file_not_grep '^run ' "$LAUNCH_LOG" "does not start the container"
rm -f "$KEY_FILE"

: > "$KEY_FILE"
chmod 600 "$KEY_FILE"
: > "$LAUNCH_LOG"
run_split "${LAUNCH_KEYLESS_ENV[@]}" "$LAUNCH" "${LAUNCH_ARGS[@]}"
assert_rc 3 "K5: an empty .mistral_key exits 3"
assert_err_grep 'MISTRAL_API_KEY is not set' "K5: keeps the missing-key substring"
assert_err_grep 'is empty' "K5: says the key file is empty"
assert_file_not_grep '^run ' "$LAUNCH_LOG" "K5: does not start the container"

printf 'fixture-key\nsecond-line\n' > "$KEY_FILE"
chmod 600 "$KEY_FILE"
: > "$LAUNCH_LOG"
run_split "${LAUNCH_KEYLESS_ENV[@]}" "$LAUNCH" "${LAUNCH_ARGS[@]}"
assert_rc 3 "K6: a two-line .mistral_key exits 3"
assert_err_grep 'single line' "K6: names the single-line requirement"
assert_file_not_grep '^run ' "$LAUNCH_LOG" "K6: does not start the container"

printf 'MISTRAL_API_KEY=fixture-key\n' > "$KEY_FILE"
chmod 600 "$KEY_FILE"
: > "$LAUNCH_LOG"
run_split "${LAUNCH_KEYLESS_ENV[@]}" "$LAUNCH" "${LAUNCH_ARGS[@]}"
assert_rc 3 "K7: a MISTRAL_API_KEY= paste exits 3"
assert_err_grep 'raw key only' "K7: asks for the raw key"
assert_file_not_grep '^run ' "$LAUNCH_LOG" "K7: does not start the container"

printf 'export MISTRAL_API_KEY=fixture-key\n' > "$KEY_FILE"
chmod 600 "$KEY_FILE"
: > "$LAUNCH_LOG"
run_split "${LAUNCH_KEYLESS_ENV[@]}" "$LAUNCH" "${LAUNCH_ARGS[@]}"
assert_rc 3 "K7: an export MISTRAL_API_KEY= paste exits 3"
assert_err_grep 'raw key only' "K7: rejects the export form too"
assert_file_not_grep '^run ' "$LAUNCH_LOG" "K7: does not start the container"
rm -f "$KEY_FILE"

group "launch_container.py: the key file wins over the ambient environment"

# R1: an exported MISTRAL_API_KEY is neither required nor consulted. The keyless
# home has no key file, so the run must fail on the file even with the variable
# exported by the caller.
LAUNCH_KEYLESS_AMBIENT_ENV=(env PATH="$LAUNCH_BIN:$PATH" HOME="$LAUNCH_KEYLESS" \
    XDG_CONFIG_HOME="$LAUNCH_KEYLESS/.config" GIT_CONFIG_NOSYSTEM=1 \
    GIT_CONFIG_GLOBAL="$LAUNCH_IDENTITY" DOCKER_STUB_LOG="$LAUNCH_LOG" \
    MISTRAL_API_KEY="stale-ambient-key")

: > "$LAUNCH_LOG"
run_split "${LAUNCH_KEYLESS_AMBIENT_ENV[@]}" "$LAUNCH" "${LAUNCH_ARGS[@]}"
assert_rc 3 "an exported MISTRAL_API_KEY does not stand in for the key file"
assert_err_grep "MISTRAL_API_KEY is not set: $KEY_FILE is missing" \
    "names the missing key file, not the exported variable"
assert_file_not_grep '^run ' "$LAUNCH_LOG" \
    "does not start the container from the exported key"

# The file is the single source of truth: a BOM saved by an editor is stripped
# and the file's key replaces the exported one, seen in the docker client's
# inherited environment (the only place the value exists before Step 2).
printf '\357\273\277fixture-key\n' > "$KEY_FILE"
chmod 600 "$KEY_FILE"
printf 'fixture-key' > "$LAUNCH_DIR/key-expected"
: > "$LAUNCH_LOG"
run_split "${LAUNCH_KEYLESS_AMBIENT_ENV[@]}" \
    DOCKER_STUB_ENV_DUMP="$LAUNCH_DIR/key-env.dump" "$LAUNCH" "${LAUNCH_ARGS[@]}"
assert_rc 0 "a BOM-prefixed key file launches the container"
assert_files_eq "$LAUNCH_DIR/key-expected" "$LAUNCH_DIR/key-env.dump" \
    "strips the BOM and exports the file key instead of the ambient one"
rm -f "$KEY_FILE"

# The design follows symlinks, so a dotfile-managed key must keep working: the
# target's mode is what the launcher checks. The e2e suite points
# $E2E_HOME/.mistral_key at the operator's key exactly this way, so the live
# suite never writes a second copy of the live key into the checkout (R7).
mkdir -p "$LAUNCH_DIR/secret-store"
printf 'fixture-key\n' > "$LAUNCH_DIR/secret-store/key"
chmod 600 "$LAUNCH_DIR/secret-store/key"
ln -s "$LAUNCH_DIR/secret-store/key" "$KEY_FILE"
: > "$LAUNCH_LOG"
run_split "${LAUNCH_KEYLESS_ENV[@]}" "$LAUNCH" "${LAUNCH_ARGS[@]}"
assert_rc 0 "a symlinked .mistral_key launches the container"
assert_file_grep '--env MISTRAL_API_KEY' "$LAUNCH_LOG" \
    "passes the symlinked key by name only"
assert_file_not_grep 'fixture-key' "$LAUNCH_LOG" \
    "keeps the symlinked key value out of the docker argv"
rm -f "$KEY_FILE"

group "launch_container.py: fail-fast environment checks"

LAUNCH_BARE="$LAUNCH_DIR/bare-checkout"
git clone --no-local "$LAUNCH_SRC" "$LAUNCH_BARE" >/dev/null 2>&1
git -C "$LAUNCH_BARE" checkout -q feature/login
: > "$LAUNCH_LOG"
run_split "${LAUNCH_ENV[@]}" "$LAUNCH" \
    --checkout-root "$LAUNCH_BARE" --project-git-branch feature/login \
    --project-git-repo "$LAUNCH_SRC"
assert_rc 2 "a missing generated run directory exits 2"
assert_err_grep 'gen_container_config\.py' "points at the generator"
assert_file_not_grep '^run ' "$LAUNCH_LOG" "does not start without the generated config"

# Generate a matching run directory for a read-only path that does not exist,
# then launch with the same parameters: the mount check must fire, not the
# parameter-drift check.
run_split "$GEN_CONFIG" \
    --checkout-root "$LAUNCH_BARE" --project-git-branch feature/login \
    --read-only-mount-paths "$LAUNCH_DIR/no-such-mount"
assert_rc 0 "the missing-mount fixture's run directory generates"
: > "$LAUNCH_LOG"
run_split "${LAUNCH_ENV[@]}" "$LAUNCH" \
    --checkout-root "$LAUNCH_BARE" --project-git-branch feature/login \
    --project-git-repo "$LAUNCH_SRC" \
    --read-only-mount-paths "$LAUNCH_DIR/no-such-mount"
assert_rc 2 "a missing read-only mount exits 2"
assert_err_grep "read_only_mount_paths entry does not exist: $LAUNCH_DIR/no-such-mount" \
    "names the missing read-only mount"
assert_file_not_grep '^run ' "$LAUNCH_LOG" "does not start with a missing read-only mount"

rm "$LAUNCH_BARE.run/params.json"
: > "$LAUNCH_LOG"
run_split "${LAUNCH_ENV[@]}" "$LAUNCH" \
    --checkout-root "$LAUNCH_BARE" --project-git-branch feature/login \
    --project-git-repo "$LAUNCH_SRC" \
    --read-only-mount-paths "$LAUNCH_DIR/no-such-mount"
assert_rc 2 "a run directory without params.json exits 2"
assert_err_grep 'params\.json' "names the missing parameter record"
assert_err_grep 'gen_container_config\.py' "points at the generator"
assert_file_not_grep '^run ' "$LAUNCH_LOG" "does not start without the parameter record"

group "launch_container.py: generated-parameter drift"

: > "$LAUNCH_LOG"
run_split "${LAUNCH_ENV[@]}" "$LAUNCH" \
    "${LAUNCH_ARGS[@]}" --max-design-review-rounds 5
assert_rc 2 "a drifted design budget exits 2"
assert_err_grep 'max_design_review_rounds' "names the drifted design budget"
assert_file_not_grep '^run ' "$LAUNCH_LOG" "does not start with a drifted budget"

: > "$LAUNCH_LOG"
run_split "${LAUNCH_ENV[@]}" "$LAUNCH" \
    "${LAUNCH_ARGS[@]}" --project-git-branch other
assert_rc 2 "a drifted branch exits 2"
assert_err_grep 'project_git_branch' "names the drifted branch"
assert_file_not_grep '^run ' "$LAUNCH_LOG" "does not start with a drifted branch"

: > "$LAUNCH_LOG"
run_split "${LAUNCH_ENV[@]}" "$LAUNCH" \
    "${LAUNCH_ARGS[@]}" --read-only-mount-paths "$LAUNCH_DIR/other-dep"
assert_rc 2 "drifted read-only paths exit 2"
assert_err_grep 'read_only_mount_paths' "names the drifted read-only paths"
assert_file_not_grep '^run ' "$LAUNCH_LOG" "does not start with drifted read-only paths"

: > "$LAUNCH_LOG"
run_split "${LAUNCH_ENV[@]}" "$LAUNCH" \
    "${LAUNCH_ARGS[@]}" --max-coding-rounds-per-coder 5
assert_rc 2 "a drifted coding-round limit exits 2"
assert_err_grep 'max_coding_rounds_per_coder' "names the drifted coding-round limit"
assert_file_not_grep '^run ' "$LAUNCH_LOG" "does not start with a drifted coding-round limit"

: > "$LAUNCH_LOG"
run_split "${LAUNCH_ENV[@]}" "$LAUNCH" \
    "${LAUNCH_ARGS[@]}" --max-review-rounds-per-reviewer 1
assert_rc 2 "a drifted reviewer-round limit exits 2"
assert_err_grep 'max_review_rounds_per_reviewer' "names the drifted reviewer-round limit"
assert_file_not_grep '^run ' "$LAUNCH_LOG" "does not start with a drifted reviewer-round limit"

# A run directory generated before the two respawn limits existed has a
# params.json without them; the launcher refuses it (naming the field) until
# it is regenerated, which is the documented resume path.
cp "$LAUNCH_RUN/params.json" "$LAUNCH_DIR/params.json.bak"
cat > "$LAUNCH_RUN/params.json" <<OLD
{
  "max_design_review_rounds": 4,
  "max_final_review_rounds": 2,
  "max_impl_step_review_rounds": 3,
  "project_git_branch": "feature/login",
  "read_only_mount_paths": [
    "$LAUNCH_DIR/ro-src/dep"
  ]
}
OLD
: > "$LAUNCH_LOG"
run_split "${LAUNCH_ENV[@]}" "$LAUNCH" \
    "${LAUNCH_ARGS[@]}"
assert_rc 2 "an old-format params.json exits 2"
assert_err_grep 'max_coding_rounds_per_coder' "names the first missing respawn limit"
assert_err_grep 'gen_container_config\.py' "points at the generator for the old format"
assert_file_not_grep '^run ' "$LAUNCH_LOG" \
    "does not start from an old-format params.json"
cp "$LAUNCH_DIR/params.json.bak" "$LAUNCH_RUN/params.json"

: > "$LAUNCH_LOG"
run_split "${LAUNCH_ENV[@]}" DOCKER_STUB_RUN_FAIL=1 \
    "$LAUNCH" "${LAUNCH_ARGS[@]}"
assert_rc 3 "a failed docker run exits 3"
assert_err_grep 'docker run failed' "explains the failed docker run"
assert_err_grep 'simulated docker run failure' "passes through docker's stderr"
assert_out_is "" "prints no report when docker run fails"

LAUNCH_NO_DOCKER="$LAUNCH_DIR/no-docker-bin"
mkdir -p "$LAUNCH_NO_DOCKER"
ln -sf "$(command -v python3)" "$LAUNCH_NO_DOCKER/python3"
run_split env PATH="$LAUNCH_NO_DOCKER" "$LAUNCH" "${LAUNCH_ARGS[@]}"
assert_rc 3 "a missing docker exits 3"
assert_err_grep 'docker is required' "explains the missing docker"

LAUNCH_NO_GIT="$LAUNCH_DIR/no-git-bin"
mkdir -p "$LAUNCH_NO_GIT"
ln -sf "$(command -v python3)" "$LAUNCH_NO_GIT/python3"
ln -sf "$LAUNCH_BIN/docker" "$LAUNCH_NO_GIT/docker"
run_split env PATH="$LAUNCH_NO_GIT" "$LAUNCH" "${LAUNCH_ARGS[@]}"
assert_rc 3 "a missing git exits 3"
assert_err_grep 'git is required' "explains the missing git"

group "launch_container.py: conditional git identity"

LAUNCH_NOID_ENV=(env -u MISTRAL_API_KEY PATH="$LAUNCH_BIN:$PATH" HOME="$LAUNCH_HOME" \
    XDG_CONFIG_HOME="$LAUNCH_HOME/.config" GIT_CONFIG_NOSYSTEM=1 \
    GIT_CONFIG_GLOBAL=/dev/null DOCKER_STUB_LOG="$LAUNCH_LOG")
: > "$LAUNCH_LOG"
run_split "${LAUNCH_NOID_ENV[@]}" "$LAUNCH" \
    "${LAUNCH_ARGS[@]}" \
    --git-user-name "Param User" --git-user-email param@example.com
assert_rc 0 "parameter identity launches the container"
assert_file_grep '-e GIT_AUTHOR_NAME=Param User' "$LAUNCH_LOG" \
    "passes GIT_AUTHOR_NAME from the parameter"
assert_file_grep '-e GIT_COMMITTER_NAME=Param User' "$LAUNCH_LOG" \
    "passes GIT_COMMITTER_NAME from the parameter"
assert_file_grep '-e GIT_AUTHOR_EMAIL=param@example.com' "$LAUNCH_LOG" \
    "passes GIT_AUTHOR_EMAIL from the parameter"
assert_file_grep '-e GIT_COMMITTER_EMAIL=param@example.com' "$LAUNCH_LOG" \
    "passes GIT_COMMITTER_EMAIL from the parameter"

: > "$LAUNCH_LOG"
run_split "${LAUNCH_NOID_ENV[@]}" "$LAUNCH" \
    "${LAUNCH_ARGS[@]}"
assert_rc 3 "no identity anywhere exits 3"
assert_err_grep 'no git identity' "explains the missing identity"
assert_file_not_grep '^run ' "$LAUNCH_LOG" "does not start without an identity"

LAUNCH_NAMEONLY="$LAUNCH_HOME/gitconfig-name"
git config --file "$LAUNCH_NAMEONLY" user.name "Global Name"
LAUNCH_NAMEONLY_ENV=(env -u MISTRAL_API_KEY PATH="$LAUNCH_BIN:$PATH" HOME="$LAUNCH_HOME" \
    XDG_CONFIG_HOME="$LAUNCH_HOME/.config" GIT_CONFIG_NOSYSTEM=1 \
    GIT_CONFIG_GLOBAL="$LAUNCH_NAMEONLY" DOCKER_STUB_LOG="$LAUNCH_LOG")
: > "$LAUNCH_LOG"
run_split "${LAUNCH_NAMEONLY_ENV[@]}" "$LAUNCH" \
    "${LAUNCH_ARGS[@]}" --git-user-email param@example.com
assert_rc 0 "a per-field identity mix launches the container"
assert_file_grep '-e GIT_AUTHOR_NAME=Global Name' "$LAUNCH_LOG" \
    "passes the clone-derived name"
assert_file_grep '-e GIT_COMMITTER_NAME=Global Name' "$LAUNCH_LOG" \
    "passes the clone-derived committer name"
assert_file_grep '-e GIT_AUTHOR_EMAIL=param@example.com' "$LAUNCH_LOG" \
    "passes the parameter email"
assert_file_grep '-e GIT_COMMITTER_EMAIL=param@example.com' "$LAUNCH_LOG" \
    "passes the parameter committer email"

LAUNCH_XDG="$LAUNCH_DIR/xdg-home"
mkdir -p "$LAUNCH_XDG/.config/git"
git config --file "$LAUNCH_XDG/.config/git/config" user.name "XDG User"
git config --file "$LAUNCH_XDG/.config/git/config" user.email xdg@example.com
LAUNCH_XDG_ENV=(env -u MISTRAL_API_KEY -u GIT_CONFIG_GLOBAL PATH="$LAUNCH_BIN:$PATH" \
    HOME="$LAUNCH_XDG" XDG_CONFIG_HOME="$LAUNCH_XDG/.config" \
    GIT_CONFIG_NOSYSTEM=1 DOCKER_STUB_LOG="$LAUNCH_LOG")
# The launcher resolves Path.home()/.mistral_key, so the XDG home needs its own
# mode-600 key file.
printf 'fixture-key\n' > "$LAUNCH_XDG/.mistral_key"
chmod 600 "$LAUNCH_XDG/.mistral_key"
: > "$LAUNCH_LOG"
run_split "${LAUNCH_XDG_ENV[@]}" "$LAUNCH" \
    "${LAUNCH_ARGS[@]}"
assert_rc 0 "an XDG-scoped identity launches the container"
assert_file_grep '-e GIT_AUTHOR_NAME=XDG User' "$LAUNCH_LOG" \
    "passes an identity the container cannot otherwise see"
assert_file_grep '-e GIT_AUTHOR_EMAIL=xdg@example.com' "$LAUNCH_LOG" \
    "passes the XDG-resolved email"

group "launch_container.py: publish command cases"

LAUNCH_REMOTE="$LAUNCH_DIR/remote-checkout"
git clone --no-local "file://$LAUNCH_SRC" "$LAUNCH_REMOTE" >/dev/null 2>&1
git -C "$LAUNCH_REMOTE" checkout -q feature/login
mkdir -p "$LAUNCH_REMOTE/.agents/planning/feature/login"
run_split "$GEN_CONFIG" \
    --checkout-root "$LAUNCH_REMOTE" \
    --project-git-branch feature/login
assert_rc 0 "the remote-clone fixture's run directory generates"
: > "$LAUNCH_LOG"
run_split "${LAUNCH_ENV[@]}" "$LAUNCH" \
    --checkout-root "$LAUNCH_REMOTE" --project-git-branch feature/login \
    --project-git-repo "file://$LAUNCH_SRC"
assert_rc 0 "the remote-clone launch exits 0"
assert_not_grep 'remote set-url' "does not rewrite a remote origin"
assert_grep "git -C $LAUNCH_REMOTE push -u origin feature/login" \
    "prints the push command for a remote origin"

LAUNCH_NOSRC="$LAUNCH_DIR/no-origin-source"
LAUNCH_NOSRC_CHECKOUT="$LAUNCH_DIR/no-origin-checkout"
new_repo "$LAUNCH_NOSRC"
git -C "$LAUNCH_NOSRC" branch feature/nosrc
git clone --no-local "$LAUNCH_NOSRC" "$LAUNCH_NOSRC_CHECKOUT" >/dev/null 2>&1
git -C "$LAUNCH_NOSRC_CHECKOUT" checkout -q feature/nosrc
mkdir -p "$LAUNCH_NOSRC_CHECKOUT/.agents/planning/feature/nosrc"
run_split "$GEN_CONFIG" \
    --checkout-root "$LAUNCH_NOSRC_CHECKOUT" \
    --project-git-branch feature/nosrc
assert_rc 0 "the no-origin fixture's run directory generates"
: > "$LAUNCH_LOG"
run_split "${LAUNCH_ENV[@]}" "$LAUNCH" \
    --checkout-root "$LAUNCH_NOSRC_CHECKOUT" --project-git-branch feature/nosrc \
    --project-git-repo "$LAUNCH_NOSRC"
assert_rc 0 "the no-origin launch exits 0"
assert_grep 'has no origin remote' "hints to add a source origin"
assert_not_grep 'remote set-url' "prints no set-url without a source origin"
assert_grep "git -C $LAUNCH_NOSRC_CHECKOUT push -u origin feature/nosrc" \
    "still prints the push command"

group "launch_container.py: missing default tool configs are skipped"

LAUNCH_SPARSE="$LAUNCH_DIR/sparse-home"
mkdir -p "$LAUNCH_SPARSE"
printf 'registry=https://example.com\n' > "$LAUNCH_SPARSE/.npmrc"
LAUNCH_SPARSE_ENV=(env -u MISTRAL_API_KEY PATH="$LAUNCH_BIN:$PATH" HOME="$LAUNCH_SPARSE" \
    XDG_CONFIG_HOME="$LAUNCH_SPARSE/.config" GIT_CONFIG_NOSYSTEM=1 \
    GIT_CONFIG_GLOBAL="$LAUNCH_IDENTITY" DOCKER_STUB_LOG="$LAUNCH_LOG")
# The sparse home carries only what the launcher requires: the .npmrc mount
# fixture and the mode-600 key file.
printf 'fixture-key\n' > "$LAUNCH_SPARSE/.mistral_key"
chmod 600 "$LAUNCH_SPARSE/.mistral_key"
: > "$LAUNCH_LOG"
run_split "${LAUNCH_SPARSE_ENV[@]}" "$LAUNCH" \
    "${LAUNCH_ARGS[@]}"
assert_rc 0 "the sparse-home launch exits 0"
assert_file_grep "-v $LAUNCH_SPARSE/.npmrc:/home/agent/.npmrc:ro,z" \
    "$LAUNCH_LOG" "mounts the present default config"
assert_file_not_grep '\.cargo' "$LAUNCH_LOG" "skips a missing .cargo"
assert_file_not_grep '\.gradle' "$LAUNCH_LOG" "skips a missing .gradle"
assert_file_not_grep '\.m2' "$LAUNCH_LOG" "skips a missing .m2"

group "launch_container.py: guards"

run_split "$LAUNCH" --help
assert_rc 0 "launcher --help exits 0"
assert_grep 'usage: launch_container\.py' "launcher --help prints usage"

run_split "$LAUNCH" --project-git-branch main
assert_rc 2 "a missing checkout root exits 2"
assert_err_grep 'checkout-root is required' "names the missing checkout root"

run_split "$LAUNCH" --checkout-root "$LAUNCH_CHECKOUT"
assert_rc 2 "a missing branch exits 2"
assert_err_grep 'project-git-branch is required' "names the missing branch"

run_split "$LAUNCH" --checkout-root "$LAUNCH_CHECKOUT" \
    --project-git-branch main --harness opencode
assert_rc 2 "an unsupported launcher harness exits 2"
assert_err_grep 'unsupported harness: opencode' "names the unsupported harness"

run_split "$LAUNCH" --checkout-root "$LAUNCH_CHECKOUT" \
    --project-git-branch feature/login --max-final-review-rounds 0
assert_rc 2 "a zero launcher budget exits 2"
assert_err_grep 'positive integer' "explains the positive integer requirement"

run_split "$LAUNCH" --checkout-root "$LAUNCH_CHECKOUT" \
    --project-git-branch feature/login --max-coding-rounds-per-coder 0
assert_rc 2 "a zero launcher coding-round limit exits 2"
assert_err_grep 'positive integer' "explains the launcher coding-round integer requirement"

run_split "$LAUNCH" --checkout-root "$LAUNCH_CHECKOUT" \
    --project-git-branch feature/login --max-review-rounds-per-reviewer x
assert_rc 2 "a non-integer launcher reviewer-round limit exits 2"
assert_err_grep 'positive integer' "explains the launcher reviewer-round integer requirement"

run_split "$LAUNCH" --unknown
assert_rc 2 "an unknown launcher option exits 2"
assert_err_grep 'unknown option' "names the unknown launcher option"

# --- build_image.py ---------------------------------------------------------

group "build_image.py: build invocation"

BUILD_LOG="$LAUNCH_DIR/build.log"
: > "$BUILD_LOG"
run_split env PATH="$LAUNCH_BIN:$PATH" DOCKER_STUB_LOG="$BUILD_LOG" "$BUILD_IMAGE"
assert_rc 0 "the image build exits 0"
assert_out_is $'autonomous-pdd:v0.1.0\nautonomous-pdd:latest' \
    "prints the version and latest tags on stdout"
assert_err_grep 'stub build progress' "forwards docker's build output to stderr"
assert_file_grep \
    "^build -f $SKILL_DIR/assets/Dockerfile -t autonomous-pdd:v0\\.1\\.0 -t autonomous-pdd:latest $REPO_ROOT/skills$" \
    "$BUILD_LOG" "builds the skills context with the skill Dockerfile and both tags"

: > "$BUILD_LOG"
run_split env PATH="$LAUNCH_BIN:$PATH" DOCKER_STUB_LOG="$BUILD_LOG" \
    DOCKER_STUB_BUILD_FAIL=1 "$BUILD_IMAGE"
assert_rc 3 "a failed image build exits 3"
assert_err_grep 'simulated docker build failure' \
    "passes through docker's build error"
assert_err_grep 'docker build failed' "explains the failed build"
assert_out_is "" "prints no tags when the build fails"

BUILD_NO_DOCKER="$LAUNCH_DIR/build-no-docker-bin"
mkdir -p "$BUILD_NO_DOCKER"
ln -sf "$(command -v python3)" "$BUILD_NO_DOCKER/python3"
run_split env PATH="$BUILD_NO_DOCKER" "$BUILD_IMAGE"
assert_rc 3 "a missing docker exits the build with 3"
assert_err_grep 'docker is required' "explains the missing docker for the build"

run_split "$BUILD_IMAGE" --help
assert_rc 0 "build_image.py --help exits 0"
assert_grep 'usage: build_image\.py' "build_image.py --help prints usage"

run_split "$BUILD_IMAGE" --unknown
assert_rc 2 "an unknown build option exits 2"
assert_err_grep 'unrecognized arguments' "names the unknown build option"

group "build_image.py: incomplete installation guard"

BUILD_INSTALL="$WORK_DIR/build-image-install"
rm -rf "$BUILD_INSTALL"
mkdir -p "$BUILD_INSTALL"
cp -R "$REPO_ROOT/skills" "$BUILD_INSTALL/skills"
rm -rf "$BUILD_INSTALL/skills/pdd"
: > "$BUILD_LOG"
run_split env PATH="$LAUNCH_BIN:$PATH" DOCKER_STUB_LOG="$BUILD_LOG" \
    "$BUILD_INSTALL/skills/autonomous-pdd/scripts/build_image.py"
assert_rc 3 "a missing COPY source exits 3"
assert_err_grep 'the skill installation is incomplete' \
    "explains the incomplete installation"
assert_err_grep "$BUILD_INSTALL/skills/pdd" "names the missing COPY source"
assert_file_not_grep '^build ' "$BUILD_LOG" \
    "does not invoke docker with an incomplete installation"

# --- assets/Dockerfile ------------------------------------------------------

group "Dockerfile: base image and user"

assert_file_grep '^FROM debian:bookworm-slim$' "$DOCKERFILE" \
    "uses the bookworm-slim base"
assert_file_grep '^[[:space:]]+python3 \\$' "$DOCKERFILE" \
    "installs python3 for the entrypoint"
assert_file_grep 'useradd .*--home-dir /home/agent' "$DOCKERFILE" \
    "creates the agent user with a fixed home"
assert_file_grep '^USER agent$' "$DOCKERFILE" "switches to the agent user"
assert_file_grep '^ENV HOME=/home/agent \\$' "$DOCKERFILE" "fixes HOME"
assert_file_grep 'PATH=/home/agent/\.local/bin:/home/agent/\.opencode/bin' \
    "$DOCKERFILE" "puts the per-user tool installs on PATH"
assert_file_not_grep '^USER root' "$DOCKERFILE" "never returns to root"
assert_file_grep '^WORKDIR /workspace$' "$DOCKERFILE" \
    "starts sessions in the checkout"

assert_file_grep '^[[:space:]]+procps \\$' "$DOCKERFILE" \
    "installs procps for sdkman"
assert_file_grep '^[[:space:]]+libatomic1 \\$' "$DOCKERFILE" \
    "installs libatomic1 for the LTS Node binary"
assert_file_grep '^[[:space:]]+ripgrep \\$' "$DOCKERFILE" "installs ripgrep"

assert_file_grep '^RUN curl -LsSf https://astral\.sh/uv/install\.sh \| sh$' \
    "$DOCKERFILE" "installs uv as the agent user"
assert_file_grep '^RUN curl -s "https://get\.sdkman\.io" \| bash$' "$DOCKERFILE" \
    "installs sdkman"
assert_file_grep 'nvm-sh/nvm/v0\.41\.0/install\.sh' "$DOCKERFILE" \
    "installs the pinned nvm version"
assert_file_grep 'nvm install --lts' "$DOCKERFILE" \
    "installs the LTS Node line"
assert_file_grep 'NVM_BIN="\$\(nvm which default \| xargs dirname\)"' \
    "$DOCKERFILE" "links node, npm, and npx outside the nvm shell"
assert_file_grep 'for t in node npm npx; do ln -sf' "$DOCKERFILE" \
    "links exactly node, npm, and npx"
assert_file_grep 'command -v npx >/dev/null; npx --version' "$DOCKERFILE" \
    "fails the build when npx is not on PATH"
assert_file_grep '^RUN curl -fsSL https://opencode\.ai/install \| bash$' \
    "$DOCKERFILE" "installs opencode"

group "Dockerfile: baked skills and scripts"

assert_file_grep '^COPY pdd /opt/skills/pdd$' "$DOCKERFILE" \
    "bakes the pdd skill"
assert_file_grep '^COPY ponytail-review /opt/skills/ponytail-review$' \
    "$DOCKERFILE" "bakes the ponytail-review skill"
assert_file_grep '^COPY codebase-summary /opt/skills/codebase-summary$' \
    "$DOCKERFILE" "bakes the codebase-summary skill"
assert_file_grep '^COPY lint-markdown /opt/skills/lint-markdown$' \
    "$DOCKERFILE" "bakes the lint-markdown skill"
assert_file_not_grep 'ponytail-review-pdd' "$DOCKERFILE" \
    "does not bake ponytail-review-pdd"
assert_file_grep \
    '^COPY autonomous-pdd/scripts/verdict\.py /opt/skills/verdict\.py$' \
    "$DOCKERFILE" "bakes verdict.py"
assert_file_grep \
    '^COPY autonomous-pdd/scripts/run_manager\.py /opt/skills/run_manager\.py$' \
    "$DOCKERFILE" "bakes the entrypoint script"
assert_file_grep \
    '^ENTRYPOINT \["python3", "/opt/skills/run_manager\.py"\]$' \
    "$DOCKERFILE" "runs run_manager.py through python3"

group "Dockerfile: Vibe pin and layer order"

assert_file_grep '^ARG VIBE_VERSION=3\.1\.5$' "$DOCKERFILE" \
    "pins the Vibe CLI via ARG"
assert_file_grep \
    'uv tool install --python 3\.14 mistral-vibe==\$\{VIBE_VERSION\}' \
    "$DOCKERFILE" "installs the pinned Vibe CLI"
assert_file_grep "^RUN bash -c 'set -e; source .*nvm\.sh; nvm use --lts" \
    "$DOCKERFILE" "stamps the versions from a shell that loads nvm"
assert_file_grep 'vibe --version;' "$DOCKERFILE" "records vibe --version"
assert_file_grep 'opencode --version;' "$DOCKERFILE" "records opencode --version"
assert_file_grep 'node --version;' "$DOCKERFILE" "records node --version"
assert_file_grep 'npx --version;' "$DOCKERFILE" "records npx --version"
assert_line_after 'nvm install --lts' 'for t in node npm npx; do ln -sf' \
    "$DOCKERFILE" "exposes npx after installing Node"
assert_line_after 'for t in node npm npx; do ln -sf' \
    '^COPY lint-markdown /opt/skills/lint-markdown$' "$DOCKERFILE" \
    "bakes lint-markdown after npx is on PATH"
assert_line_after 'astral\.sh/uv/install\.sh' \
    'uv tool install --python 3\.14 mistral-vibe' "$DOCKERFILE" \
    "installs Vibe after uv"
assert_line_after 'get\.sdkman\.io' \
    'uv tool install --python 3\.14 mistral-vibe' "$DOCKERFILE" \
    "installs Vibe after sdkman"
assert_line_after 'nvm-sh/nvm' \
    'uv tool install --python 3\.14 mistral-vibe' "$DOCKERFILE" \
    "installs Vibe after nvm and Node"
assert_line_after 'opencode\.ai/install' \
    'uv tool install --python 3\.14 mistral-vibe' "$DOCKERFILE" \
    "installs Vibe after opencode"
assert_line_after 'uv tool install --python 3\.14 mistral-vibe' \
    '^RUN bash -c .*harness-versions' "$DOCKERFILE" \
    "stamps the versions after the Vibe install"

# --- run_manager.py ---------------------------------------------------------

group "run_manager.py: entrypoint flag construction"

RUNNER_DIR="$WORK_DIR/run-manager"
RUNNER_BIN="$RUNNER_DIR/bin"
RUNNER_WORK="$RUNNER_DIR/work"
RUNNER_LOG="$RUNNER_DIR/vibe.log"
rm -rf "$RUNNER_DIR"
mkdir -p "$RUNNER_BIN" "$RUNNER_WORK"

cat > "$RUNNER_BIN/vibe" <<'STUB'
#!/usr/bin/env bash
{
    printf '%s\n' "$*"
    printf 'cwd=%s\n' "$PWD"
} > "${VIBE_STUB_LOG:?}"
echo "stub vibe streaming output"
exit "${VIBE_STUB_EXIT:-0}"
STUB
chmod +x "$RUNNER_BIN/vibe"

RUNNER_ENV=(env -u PDD_RO_PATHS PATH="$RUNNER_BIN:$PATH" \
    PDD_CHECKOUT="$RUNNER_WORK" VIBE_STUB_LOG="$RUNNER_LOG")

: > "$RUNNER_LOG"
run_split "${RUNNER_ENV[@]}" PDD_RO_PATHS="/ro/dep,/ro/other" "$RUN_MANAGER"
assert_rc 0 "the manager session exits 0"
assert_out_is "stub vibe streaming output" "forwards the session's stdout"
assert_err_grep 'starting pdd-manager' "announces the session on stderr"
assert_eq \
    "--agent pdd-manager --trust --output streaming --add-dir /opt/skills --add-dir /ro/dep --add-dir /ro/other --output-dir /home/agent/.vibe --prompt-file /home/agent/.vibe/manager-prompt.md --max-turns 400" \
    "$(sed -n 1p "$RUNNER_LOG")" "composes the R5 session flags in order"
assert_eq "cwd=$RUNNER_WORK" "$(sed -n 2p "$RUNNER_LOG")" \
    "runs in the project checkout"

: > "$RUNNER_LOG"
run_split "${RUNNER_ENV[@]}" PDD_RO_PATHS=' , ' "$RUN_MANAGER"
assert_rc 0 "an empty PDD_RO_PATHS exits 0"
assert_file_not_grep '--add-dir /ro/' "$RUNNER_LOG" \
    "adds no reference --add-dir grants without PDD_RO_PATHS"
assert_file_grep '--add-dir /opt/skills' "$RUNNER_LOG" \
    "keeps the fixed /opt/skills grant"

RUNNER_NO_VIBE="$RUNNER_DIR/no-vibe-bin"
mkdir -p "$RUNNER_NO_VIBE"
ln -sf "$(command -v python3)" "$RUNNER_NO_VIBE/python3"
run_split env PATH="$RUNNER_NO_VIBE" PDD_CHECKOUT="$RUNNER_WORK" "$RUN_MANAGER"
assert_rc 3 "a missing vibe exits 3"
assert_err_grep 'vibe is not installed' "explains the missing vibe"

run_split env PATH="$RUNNER_BIN:$PATH" PDD_CHECKOUT="$RUNNER_DIR/missing" \
    VIBE_STUB_LOG="$RUNNER_LOG" "$RUN_MANAGER"
assert_rc 3 "a missing PDD_CHECKOUT exits 3"
assert_err_grep 'PDD_CHECKOUT is not a directory' "names the unusable checkout"

: > "$RUNNER_LOG"
run_split "${RUNNER_ENV[@]}" PDD_RO_PATHS="" VIBE_STUB_EXIT=2 "$RUN_MANAGER"
assert_rc 2 "propagates vibe's exit code"

# --- Step 7 deliverables ----------------------------------------------------

group "skill documents: SOP, manual, references, license"

assert_exists "$SKILL_DIR/SKILL.md" "ships the SOP"
assert_exists "$SKILL_DIR/README.md" "ships the user manual"
assert_exists "$SKILL_DIR/LICENSE" "ships the license sidecar"
assert_exists "$SKILL_DIR/references/references.md" "ships the references"

SKILL_LINES="$(wc -l < "$SKILL_DIR/SKILL.md")"
if [[ "$SKILL_LINES" -lt 500 ]]; then
    ok "SKILL.md is under 500 lines ($SKILL_LINES)"
else
    fail "SKILL.md is under 500 lines ($SKILL_LINES)"
fi

run_split python3 "$VALIDATOR" --procedural "$SKILL_DIR"
assert_rc 0 "validate-skill.py exits 0"
assert_grep 'Errors: 0' "the validator reports no errors"
assert_grep 'Warnings: 0' "the validator reports no warnings"
assert_not_grep '❌' "the validator reports no failures"

SKILL_VERSION="$(sed -n 's/^  version: "\(.*\)"$/\1/p' "$SKILL_DIR/SKILL.md" | head -n 1)"
SCRIPT_VERSION="$(sed -n 's/^VERSION = "\(.*\)"$/\1/p' "$SKILL_DIR/scripts/build_image.py")"
assert_eq "$SCRIPT_VERSION" "$SKILL_VERSION" \
    "the skill metadata version matches build_image.py VERSION"
assert_eq "0.1.0" "$SCRIPT_VERSION" "the image version is pinned to 0.1.0"

assert_file_not_grep 'never exists inside the container' "$SKILL_DIR/README.md" \
    "the manual does not repeat the overstated key-file claim"
assert_file_not_grep 'stays out of `docker inspect`' "$SKILL_DIR/README.md" \
    "the manual does not claim the key is absent from docker inspect"

# R10: every skill document tells the operator story the code implements — a
# raw key in ~/.mistral_key (mode 600, nothing sourced or exported) — and no
# document may still describe the removed env.txt/~/.mistral.env flow (R3, R7).
for DOC in SKILL.md README.md references/references.md; do
    assert_file_grep '~/\.mistral_key' "$SKILL_DIR/$DOC" \
        "$DOC names ~/.mistral_key"
    assert_file_grep 'chmod 600' "$SKILL_DIR/$DOC" \
        "$DOC documents the mode-600 requirement"
    assert_file_grep 'chat\.mistral\.ai/code/extensions' "$SKILL_DIR/$DOC" \
        "$DOC links the API key page"
    assert_file_grep '\*\*Advanced\*\*' "$SKILL_DIR/$DOC" \
        "$DOC names the Advanced button"
    assert_file_not_grep 'env\.txt' "$SKILL_DIR/$DOC" \
        "$DOC mentions no env.txt"
    assert_file_not_grep 'mistral\.env' "$SKILL_DIR/$DOC" \
        "$DOC mentions no ~/.mistral.env key file"
    assert_file_not_grep '\-\-env-file' "$SKILL_DIR/$DOC" \
        "$DOC mentions no --env-file transport"
    assert_file_not_grep 'source ~/\.mistral' "$SKILL_DIR/$DOC" \
        "$DOC tells no one to source the key"
    assert_file_not_grep 'export MISTRAL_API_KEY' "$SKILL_DIR/$DOC" \
        "$DOC tells no one to export the key"
    # The wrapper-work-tree refusal is gone; the phrase itself is what must not
    # return, because a checkout inside another work tree is now supported.
    assert_file_not_grep 'is not ignored there|does not ignore it' \
        "$SKILL_DIR/$DOC" "$DOC keeps no wrapper-work-tree refusal"
    assert_file_not_grep 'move the checkout outside any' "$SKILL_DIR/$DOC" \
        "$DOC keeps no move-the-checkout remedy"
done
assert_file_grep '\-\-env MISTRAL_API_KEY' "$SKILL_DIR/SKILL.md" \
    "the SOP documents the name-only passthrough"
assert_file_grep '\-\-env MISTRAL_API_KEY' "$SKILL_DIR/README.md" \
    "the manual documents the name-only passthrough"
for DOC in SKILL.md README.md; do
    assert_file_grep 'docker inspect' "$SKILL_DIR/$DOC" \
        "$DOC keeps the docker inspect exposure honest"
    assert_file_grep '/proc/self/environ' "$SKILL_DIR/$DOC" \
        "$DOC keeps the /proc exposure honest"
    assert_file_grep 'DEBUG logs' "$SKILL_DIR/$DOC" \
        "$DOC names Vibe's DEBUG logs as the residual"
    # R7/R8: the honest scope. The docs may not extend the absolute claim to
    # the whole run directory (Vibe's own DEBUG logs there may hold the key),
    # and they must say what to do about it before sharing a run.
    assert_file_grep 'only intentional on-disk copy' "$SKILL_DIR/$DOC" \
        "$DOC scopes the on-disk claim to the one intentional copy"
    assert_file_grep 'before you share or archive' "$SKILL_DIR/$DOC" \
        "$DOC says what to do with a run directory before sharing it"
    assert_file_not_grep 'holds no secret' "$SKILL_DIR/$DOC" \
        "$DOC does not call the run directory secret-free"
    assert_file_not_grep 'nothing to clean up' "$SKILL_DIR/$DOC" \
        "$DOC does not promise there is nothing left on disk"
    assert_file_not_grep 'no cleanup is needed' "$SKILL_DIR/$DOC" \
        "$DOC does not promise no cleanup after a run"
done

group "setup.py: local install"

SETUP_DIR="$WORK_DIR/setup"
SETUP_TARGET="$SETUP_DIR/target"
SETUP_LOG="$SETUP_DIR/docker.log"
rm -rf "$SETUP_DIR"
mkdir -p "$SETUP_TARGET"
: > "$SETUP_LOG"
run_split env PATH="$LAUNCH_BIN:$PATH" DOCKER_STUB_LOG="$SETUP_LOG" \
    "$SETUP" "$SETUP_TARGET"
assert_rc 0 "the local setup exits 0"
assert_exists "$SETUP_TARGET/.agents/skills/autonomous-pdd/SKILL.md" \
    "installs the skill"
assert_exists "$SETUP_TARGET/.agents/skills/autonomous-pdd/README.md" \
    "installs the manual"
assert_exists "$SETUP_TARGET/.agents/skills/autonomous-pdd/LICENSE" \
    "installs the license sidecar"
assert_exists "$SETUP_TARGET/.agents/skills/autonomous-pdd/references/references.md" \
    "installs the references"
assert_exists "$SETUP_TARGET/.agents/skills/autonomous-pdd/scripts/setup.py" \
    "installs the setup script"
assert_exists "$SETUP_TARGET/.agents/skills/autonomous-pdd/scripts/build_image.py" \
    "installs the build script"
assert_exists "$SETUP_TARGET/.agents/skills/autonomous-pdd/assets/Dockerfile" \
    "installs the Dockerfile"
assert_exists "$SETUP_TARGET/.agents/skills/autonomous-pdd/harness/vibe/config.toml.tpl" \
    "installs the harness templates with the skill"
assert_exists "$SETUP_TARGET/.vibe/autonomous-pdd/config.toml.tpl" \
    "installs the Vibe config template"
assert_exists "$SETUP_TARGET/.vibe/autonomous-pdd/agents/pdd-manager.toml.tpl" \
    "installs the Vibe agent templates"
assert_exists "$SETUP_TARGET/.vibe/autonomous-pdd/manager-prompt.md.tpl" \
    "installs the Manager prompt template"
assert_grep '^Installed skill: ' "prints the installed skill path"
assert_grep '^Installed vibe templates: ' "prints the installed template path"
assert_grep 'autonomous-pdd:v0\.1\.0' "builds the versioned image"
assert_file_grep "^build .*$REPO_ROOT/skills$" "$SETUP_LOG" \
    "builds from the repository skills context"

group "setup.py: reinstall replaces the installed tree"

printf 'stale\n' > "$SETUP_TARGET/.agents/skills/autonomous-pdd/scripts/obsolete.py"
printf 'stale\n' > "$SETUP_TARGET/.vibe/autonomous-pdd/obsolete.tpl"
: > "$SETUP_LOG"
run_split env PATH="$LAUNCH_BIN:$PATH" DOCKER_STUB_LOG="$SETUP_LOG" \
    "$SETUP" "$SETUP_TARGET"
assert_rc 0 "the reinstall exits 0"
assert_missing "$SETUP_TARGET/.agents/skills/autonomous-pdd/scripts/obsolete.py" \
    "removes a stale skill file on reinstall"
assert_missing "$SETUP_TARGET/.vibe/autonomous-pdd/obsolete.tpl" \
    "removes a stale harness file on reinstall"
assert_exists "$SETUP_TARGET/.agents/skills/autonomous-pdd/SKILL.md" \
    "keeps the current skill files on reinstall"

group "setup.py: global install"

SETUP_HOME="$SETUP_DIR/home"
SETUP_CWD="$SETUP_DIR/cwd"
mkdir -p "$SETUP_HOME" "$SETUP_CWD"
: > "$SETUP_LOG"
run_in_split "$SETUP_CWD" env PATH="$LAUNCH_BIN:$PATH" HOME="$SETUP_HOME" \
    DOCKER_STUB_LOG="$SETUP_LOG" "$SETUP" -g
assert_rc 0 "the global setup exits 0"
assert_exists "$SETUP_HOME/.agents/skills/autonomous-pdd/SKILL.md" \
    "installs the skill under the home skills root"
assert_exists "$SETUP_HOME/.vibe/autonomous-pdd/config.toml.tpl" \
    "installs the templates under the home Vibe root"
assert_missing "$SETUP_CWD/.agents" "does not install into the current directory with -g"
assert_missing "$SETUP_CWD/.vibe" "does not create a local Vibe directory with -g"

group "setup.py: guards"

SETUP_BAD="$SETUP_DIR/bad-target"
mkdir -p "$SETUP_BAD"
run_split env PATH="$LAUNCH_BIN:$PATH" DOCKER_STUB_LOG="$SETUP_LOG" \
    "$SETUP" -harness opencode "$SETUP_BAD"
assert_rc 2 "an unsupported harness exits 2"
assert_err_grep 'unsupported harness: opencode' "names the unsupported harness"
assert_missing "$SETUP_BAD/.agents" "installs nothing for an unsupported harness"

run_split env PATH="$LAUNCH_BIN:$PATH" DOCKER_STUB_LOG="$SETUP_LOG" \
    "$SETUP" -g "$SETUP_BAD"
assert_rc 2 "-g with a target exits 2"
assert_err_grep 'cannot be combined with -g' "explains the -g conflict"

run_split env PATH="$LAUNCH_BIN:$PATH" DOCKER_STUB_LOG="$SETUP_LOG" \
    "$SETUP" "$SETUP_DIR/missing-target"
assert_rc 2 "a missing TARGET_DIR exits 2"
assert_err_grep 'TARGET_DIR is not a directory' "names the missing target"

run_split "$SETUP" --help
assert_rc 0 "setup.py --help exits 0"
assert_grep 'usage: setup\.py' "setup.py --help prints usage"

SETUP_FAIL_TARGET="$SETUP_DIR/fail-target"
mkdir -p "$SETUP_FAIL_TARGET"
: > "$SETUP_LOG"
run_split env PATH="$LAUNCH_BIN:$PATH" DOCKER_STUB_LOG="$SETUP_LOG" \
    DOCKER_STUB_BUILD_FAIL=1 "$SETUP" "$SETUP_FAIL_TARGET"
assert_rc 3 "a failed image build exits 3"
assert_err_grep 'docker build failed' "passes through the build failure"
assert_err_grep 'the files are installed, but the image build failed' \
    "says the files were installed before the build failure"
assert_exists "$SETUP_FAIL_TARGET/.agents/skills/autonomous-pdd/SKILL.md" \
    "keeps the installed files after a failed build"

echo
echo "Test workspace (kept for inspection): $WORK_DIR"
finish
