#!/usr/bin/env bash
# Hermetic tests for the autonomous-pdd helper scripts: the verdict grammar
# that gates every review loop (verdict.py), the project-checkout script
# (create_project.py), and the PDD project scaffold (scaffold_pdd.py). No
# network, no model calls.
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

run_split "$SCAFFOLD" --unknown
assert_rc 2 "an unknown scaffold option exits 2"
assert_err_grep "unknown option" "names the unknown scaffold option"

# --- gen_container_config.py -------------------------------------------------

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
assert_exists "$GC_RUN/env.txt" "writes env.txt as an unmounted sibling"
assert_missing "$GC_RUN/vibe/env.txt" "never puts env.txt inside the mounted subtree"
assert_mode 600 "$GC_RUN/env.txt" "env.txt is mode 600"
assert_file_grep '^MISTRAL_API_KEY=fixture-key-123$' "$GC_RUN/env.txt" \
    "env.txt carries the key"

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
for ALIAS in manager architect reviewer-basic reviewer-advanced coder; do
    assert_file_grep "^alias = \"$ALIAS\"$" "$GC_CONFIG" "defines the $ALIAS alias"
done
assert_file_grep '^name = "zai-glm-5-3"$' "$GC_CONFIG" "uses the GLM 5.3 model id"
assert_file_grep '^name = "mistral-large-4-0"$' "$GC_CONFIG" "uses the Mistral Large 4 model id"
assert_file_grep '^name = "deepseek-v4.1-flash"$' "$GC_CONFIG" "uses the DeepSeek v4.1 Flash model id"
assert_file_grep '^thinking = "high"$' "$GC_CONFIG" "pins the architect's thinking level"

group "gen_container_config.py: agent permissions"

for AGENT in pdd-manager pdd-architect pdd-reviewer-basic pdd-reviewer-advanced pdd-coder; do
    GC_AGENT="$GC_RUN/vibe/agents/$AGENT.toml"
    for DENIED in "git push" "git fetch" "git pull" "git remote" "git clone" \
        "git branch" "git checkout" "git reset" "git clean" "rm" "sed" "awk" \
        "git -C" "git --git-dir" "git --work-tree" "cd" "pushd"; do
        assert_file_grep "^  \"$DENIED\",$" "$GC_AGENT" "$AGENT denylists $DENIED"
    done
    assert_file_grep '^  "git status",$' "$GC_AGENT" "$AGENT allows read-only git status"
    assert_file_grep '^  "git diff",$' "$GC_AGENT" "$AGENT allows read-only git diff"
done

assert_file_grep '^  "git add",$' "$GC_RUN/vibe/agents/pdd-manager.toml" \
    "the manager may git add"
assert_file_grep '^  "git commit",$' "$GC_RUN/vibe/agents/pdd-manager.toml" \
    "the manager may git commit"
assert_file_grep '^  "python3 /opt/skills/verdict.py",$' \
    "$GC_RUN/vibe/agents/pdd-manager.toml" "the manager may run the verdict script"
assert_file_grep 'python3 \{\{verdict_script\}\}' \
    "$SKILL_DIR/harness/vibe/agents/pdd-manager.toml.tpl" \
    "the manager template uses the verdict-script placeholder"
for AGENT in pdd-architect pdd-reviewer-basic pdd-reviewer-advanced pdd-coder; do
    assert_file_not_grep '^  "git add",$' "$GC_RUN/vibe/agents/$AGENT.toml" \
        "$AGENT cannot git add"
    assert_file_not_grep '^  "git commit",$' "$GC_RUN/vibe/agents/$AGENT.toml" \
        "$AGENT cannot git commit"
done
assert_file_grep 'Union rule' "$GC_RUN/vibe/agents/pdd-manager.toml" \
    "the manager documents the union rule"
assert_file_grep 'never widen' "$GC_RUN/vibe/agents/pdd-manager.toml" \
    "the union rule states that subagent rules only narrow"
assert_file_grep 'There is no grep tool' "$GC_RUN/vibe/agents/pdd-manager.toml" \
    "the manager carries the no-grep workaround"
assert_file_grep 'There is no grep tool' "$GC_RUN/vibe/agents/pdd-coder.toml" \
    "the coder carries the no-grep workaround"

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
assert_file_grep 'load the pdd and codebase-summary skills' \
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

group "gen_container_config.py: reviewer write allowlist"

GC_REVIEWER="$GC_RUN/vibe/agents/pdd-reviewer-advanced.toml"
assert_file_grep 'review-v\[0-9\]\.md' "$GC_REVIEWER" \
    "the allowlist covers one-digit rounds"
assert_file_grep 'review-v\[0-9\]\[0-9\]\.md' "$GC_REVIEWER" \
    "the allowlist covers two-digit rounds"
REV_GLOB_1='/workspace/.agents/planning/**/*-review-v[0-9].md'
REV_GLOB_2='/workspace/.agents/planning/**/*-review-v[0-9][0-9].md'
assert_matches "/workspace/.agents/planning/feature/gen/design/detailed-design-review-v1.md" \
    "$REV_GLOB_1" "a one-digit design review matches"
assert_matches "/workspace/.agents/planning/feature/gen/implementation/step-3-review-v42.md" \
    "$REV_GLOB_2" "a two-digit step review matches"
assert_matches "/workspace/.agents/planning/feature/gen/summary-review-v9.md" \
    "$REV_GLOB_1" "a one-digit final review matches"
assert_not_matches \
    "/workspace/.agents/planning/feature/gen/implementation/step-3-review-v1-rebuttal.md" \
    "$REV_GLOB_1" "a one-digit rebuttal is rejected"
assert_not_matches \
    "/workspace/.agents/planning/feature/gen/implementation/step-3-review-v42-rebuttal.md" \
    "$REV_GLOB_2" "a two-digit rebuttal is rejected"
assert_not_matches "/workspace/notes-review-v1.md" "$REV_GLOB_1" \
    "a review outside the planning tree is rejected"

group "gen_container_config.py: env-var table"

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
assert_not_grep '/deps/alpha' "host paths do not leak into the container table"

assert_file_grep 'flowchart TD' "$GC_RUN/vibe/manager-prompt.md" \
    "the manager prompt embeds the workflow diagram"
assert_file_grep 'Exit 2: a caller bug' "$GC_RUN/vibe/manager-prompt.md" \
    "the manager prompt pins the exit-2 contract"
assert_file_grep 'Judgment fallback' "$GC_RUN/vibe/manager-prompt.md" \
    "the manager prompt documents the judgment fallback"
assert_file_grep 'Reconstruct the current state' "$GC_RUN/vibe/manager-prompt.md" \
    "the manager prompt carries the resume clause"
assert_file_grep 'git add -f' "$GC_RUN/vibe/manager-prompt.md" \
    "the manager prompt scopes git add -f"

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

group "gen_container_config.py: env.txt only with MISTRAL_API_KEY"

GC_NOKEY="$GC_DIR/nokey-checkout"
GC_NOKEY_RUN="${GC_NOKEY}.run"
mkdir -p "$GC_NOKEY/.agents/planning/main"
run_split env MISTRAL_API_KEY="secret-value" "$GEN_CONFIG" \
    --checkout-root "$GC_NOKEY" \
    --project-git-branch main
assert_rc 0 "the keyed fixture exits 0"
assert_exists "$GC_NOKEY_RUN/env.txt" "writes env.txt when the key is set"
if grep -rq 'secret-value' "$GC_NOKEY_RUN/vibe"; then
    fail "the key never appears in the mounted vibe subtree"
else
    ok "the key never appears in the mounted vibe subtree"
fi
run_split env -u MISTRAL_API_KEY "$GEN_CONFIG" \
    --checkout-root "$GC_NOKEY" \
    --project-git-branch main
assert_rc 0 "the generator still succeeds without the key"
assert_err_grep 'MISTRAL_API_KEY is not set' "warns that the key is missing"
assert_missing "$GC_NOKEY_RUN/env.txt" "removes a stale env.txt"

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

run_split env MISTRAL_API_KEY=x "$GEN_CONFIG" \
    --checkout-root "$GC_CHECKOUT" \
    --project-git-branch main \
    --harness opencode
assert_rc 2 "an unsupported harness exits 2"
assert_err_grep "unsupported harness: opencode" "names the unsupported harness"

run_split env MISTRAL_API_KEY=x "$GEN_CONFIG" \
    --checkout-root "$GC_CHECKOUT" \
    --project-git-branch main \
    --read-only-mount-paths "/"
assert_rc 2 "the root path as a read-only mount exits 2"
assert_err_grep 'invalid read_only_mount_paths entry' "names the invalid mount path"

run_split env MISTRAL_API_KEY=x "$GEN_CONFIG" \
    --checkout-root "$GC_CHECKOUT" \
    --project-git-branch main \
    --max-final-review-rounds 0
assert_rc 2 "a zero review budget exits 2"
assert_err_grep 'positive integer' "explains the positive integer requirement"

run_split "$GEN_CONFIG" --unknown
assert_rc 2 "an unknown generator option exits 2"
assert_err_grep 'unknown option' "names the unknown generator option"

echo
echo "Test workspace (kept for inspection): $WORK_DIR"
finish
