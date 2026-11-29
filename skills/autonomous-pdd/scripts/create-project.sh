#!/usr/bin/env bash
# create-project.sh — SOP step 1: create or verify the local project checkout.
#
# Usage:
#   create-project.sh --project-git-branch BRANCH [options]
#   create-project.sh --help
#
# stdout carries the absolute checkout path on success; progress, hints and
# errors go to stderr.
#
# Exit codes: 0 success; 2 bad parameters or an unsafe/failed git operation;
# 3 missing tool or no resolvable git identity.
#
# A new checkout is cloned with `git clone --no-local` (a real file copy),
# switched to the requested branch (created when new), and then receives the
# source's untracked, non-ignored files plus `untracked_include`, minus
# `untracked_exclude`. An existing checkout is verified (git working tree, on
# the requested branch, clean) and receives the same untracked copy from a
# local source; it is never re-cloned.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=git-identity.sh
. "$SCRIPT_DIR/git-identity.sh"

usage() {
    cat <<'EOF'
Usage: create-project.sh --project-git-branch BRANCH [options]

Options:
  --project-git-repo PATH|URL   source repository (default: the git repository
                                containing the current directory)
  --project-git-branch BRANCH   branch to check out (required)
  --checkout-root DIR           checkout location (default:
                                ../{repo}-checkouts/{branch}, a sibling of the
                                source repo; required for a remote URL)
  --untracked-include PATHS     comma-separated gitignored paths to copy too
  --untracked-exclude PATHS     comma-separated untracked paths to skip
  --git-user-name NAME          identity fallback when the clone has none
  --git-user-email EMAIL        identity fallback when the clone has none
  -h, --help                    show this help
EOF
}

die() {
    local status=$1
    shift
    echo "create-project.sh: $*" >&2
    exit "$status"
}

is_remote_url() {
    case "$1" in
        *://*|git@*:*) return 0 ;;
        *) return 1 ;;
    esac
}

# A repo-relative path without a leading ./, /, or a trailing /.
normalize_rel_path() {
    local path=$1
    path=${path#./}
    path=${path#/}
    while [[ "$path" == */ ]]; do
        path=${path%/}
    done
    printf '%s' "$path"
}

# Prints comma-separated items one per line, trimmed, without empties.
split_csv() {
    local raw=$1 item
    local -a parts=()
    [[ -n "$raw" ]] || return 0
    IFS=',' read -r -a parts <<< "$raw"
    for item in "${parts[@]}"; do
        item="${item#"${item%%[![:space:]]*}"}"
        item="${item%"${item##*[![:space:]]}"}"
        if [[ -n "$item" ]]; then
            printf '%s\n' "$item"
        fi
    done
}

is_excluded() {
    local rel=$1
    shift
    local exclude
    for exclude in "$@"; do
        if [[ "$rel" == "$exclude" || "$rel" == "$exclude/"* ]]; then
            return 0
        fi
    done
    return 1
}

verify_existing_checkout() {
    local root=$1 status_output current_branch

    [[ -d "$root" ]] ||
        die 2 "checkout_root exists but is not a directory: $root"
    git -C "$root" rev-parse --is-inside-work-tree >/dev/null 2>&1 ||
        die 2 "checkout_root exists but is not a git working tree: $root (fix --checkout-root or remove the directory)"

    current_branch=$(git -C "$root" symbolic-ref --short -q HEAD || true)
    if [[ "$current_branch" != "$project_git_branch" ]]; then
        die 2 "checkout_root is on '${current_branch:-detached HEAD}', expected '$project_git_branch' (fix --checkout-root or remove the directory)"
    fi

    if ! status_output=$(git -C "$root" status --porcelain 2>/dev/null); then
        die 2 "cannot read git status in $root"
    fi
    if [[ -n "$status_output" ]]; then
        if [[ -e "${root}.run" ]]; then
            die 2 "checkout_root is dirty and ${root}.run exists: this looks like an interrupted run; resume by re-running launch-container.sh only, do not re-run create-project.sh"
        fi
        die 2 "checkout_root is dirty: commit or stash the changes in $root first (untracked files copied by create-project.sh count; the PDD setup commit, the next SOP step, clears them)"
    fi
}

check_source_clean() {
    local status_output
    if ! status_output=$(git -C "$source_root" status --porcelain --untracked-files=no 2>/dev/null); then
        die 2 "cannot read git status in $source_root"
    fi
    if [[ -n "$status_output" ]]; then
        die 2 "the source working copy has uncommitted tracked changes; commit or stash them first: $source_root"
    fi
}

checkout_branch() {
    local root=$1 branch=$2
    if git -C "$root" show-ref --verify --quiet "refs/heads/$branch"; then
        git -C "$root" checkout --quiet "$branch" 1>&2
    elif git -C "$root" show-ref --verify --quiet "refs/remotes/origin/$branch"; then
        git -C "$root" checkout --quiet -b "$branch" --track "origin/$branch" 1>&2
    else
        git -C "$root" checkout --quiet -b "$branch" 1>&2
    fi
}

resolve_identity_or_die() {
    local root=$1
    local -a missing=()

    if resolve_git_identity "$root" "$git_user_name" "$git_user_email"; then
        return 0
    fi
    if [[ -z "$GIT_ID_NAME" ]]; then
        missing+=("user.name (--git-user-name)")
    fi
    if [[ -z "$GIT_ID_EMAIL" ]]; then
        missing+=("user.email (--git-user-email)")
    fi
    die 3 "no git identity in $root: missing ${missing[*]}; the Manager's first commit would fail unattended"
}

# Copies the source's untracked files into the checkout: non-ignored untracked
# files always, plus the gitignored paths named by untracked_include, minus
# untracked_exclude. Paths are repo-relative; an include path must exist.
copy_untracked_files() {
    local src=$1 dest=$2 include_raw=$3 exclude_raw=$4
    local -a includes=() excludes=() normalized_includes=() normalized_excludes=()
    local -a candidates=()
    local item rel
    local -A seen=()

    mapfile -t includes < <(split_csv "$include_raw")
    mapfile -t excludes < <(split_csv "$exclude_raw")

    for item in "${includes[@]}"; do
        item=$(normalize_rel_path "$item")
        if [[ -n "$item" ]]; then
            normalized_includes+=("$item")
        fi
    done
    for item in "${excludes[@]}"; do
        item=$(normalize_rel_path "$item")
        if [[ -n "$item" ]]; then
            normalized_excludes+=("$item")
        fi
    done

    while IFS= read -r -d '' rel; do
        candidates+=("$rel")
    done < <(git -C "$src" ls-files --others --exclude-standard -z)

    for item in "${normalized_includes[@]}"; do
        if [[ ! -e "$src/$item" ]]; then
            die 2 "untracked_include path not found: $src/$item"
        fi
        while IFS= read -r -d '' rel; do
            candidates+=("$rel")
        done < <(git -C "$src" ls-files --others --ignored --exclude-standard -z -- "$item")
    done

    for rel in "${candidates[@]}"; do
        if [[ ${#normalized_excludes[@]} -gt 0 ]] &&
            is_excluded "$rel" "${normalized_excludes[@]}"; then
            continue
        fi
        # A path untracked in the source can be tracked on the target branch;
        # never overwrite the branch's content with a working-copy file.
        if git -C "$dest" ls-files --error-unmatch -- "$rel" >/dev/null 2>&1; then
            echo "create-project.sh: skipping untracked file tracked in the checkout: $rel" >&2
            continue
        fi
        if [[ -n "${seen[$rel]:-}" ]]; then
            continue
        fi
        seen[$rel]=1
        if ! mkdir -p "$dest/$(dirname "$rel")"; then
            die 2 "failed to create the directory for untracked file: $rel"
        fi
        if ! cp -a -- "$src/$rel" "$dest/$rel"; then
            die 2 "failed to copy untracked file: $rel"
        fi
    done
}

project_git_repo=""
project_git_branch=""
checkout_root=""
untracked_include=""
untracked_exclude=""
git_user_name=""
git_user_email=""

need_value() {
    [[ $# -ge 2 ]] || die 2 "option $1 requires a value (see --help)"
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --project-git-repo)
            need_value "$@"; project_git_repo=$2; shift 2 ;;
        --project-git-branch)
            need_value "$@"; project_git_branch=$2; shift 2 ;;
        --checkout-root)
            need_value "$@"; checkout_root=$2; shift 2 ;;
        --untracked-include)
            need_value "$@"; untracked_include=$2; shift 2 ;;
        --untracked-exclude)
            need_value "$@"; untracked_exclude=$2; shift 2 ;;
        --git-user-name)
            need_value "$@"; git_user_name=$2; shift 2 ;;
        --git-user-email)
            need_value "$@"; git_user_email=$2; shift 2 ;;
        -h|--help)
            usage; exit 0 ;;
        *)
            die 2 "unknown option: $1 (see --help)" ;;
    esac
done

command -v git >/dev/null 2>&1 || die 3 "git is required"

[[ -n "$project_git_branch" ]] ||
    die 2 "--project-git-branch is required (see --help)"
if [[ "$project_git_branch" == -* ]]; then
    die 2 "invalid branch name: $project_git_branch"
fi
git check-ref-format "refs/heads/$project_git_branch" >/dev/null 2>&1 ||
    die 2 "invalid branch name: $project_git_branch"

source_is_remote=0
source_root=""
source_repo=""

if [[ -z "$project_git_repo" ]]; then
    project_git_repo=$(git rev-parse --show-toplevel 2>/dev/null) ||
        die 2 "not inside a git repository; pass --project-git-repo"
fi

if is_remote_url "$project_git_repo"; then
    source_is_remote=1
    source_repo=$project_git_repo
else
    [[ -d "$project_git_repo" ]] ||
        die 2 "project_git_repo not found: $project_git_repo"
    source_root=$(git -C "$project_git_repo" rev-parse --show-toplevel 2>/dev/null) ||
        die 2 "project_git_repo is not a git working tree: $project_git_repo"
    source_repo=$source_root
fi

if [[ -z "$checkout_root" ]]; then
    if [[ $source_is_remote -eq 1 ]]; then
        die 2 "--checkout-root is required when project_git_repo is a remote URL"
    fi
    checkout_root="$(dirname "$source_root")/$(basename "$source_root")-checkouts/$project_git_branch"
fi

while [[ "$checkout_root" == */ && "$checkout_root" != "/" ]]; do
    checkout_root=${checkout_root%/}
done
if [[ "$checkout_root" == "/" ]]; then
    die 2 "invalid --checkout-root: /"
fi
if [[ "$checkout_root" != /* ]]; then
    checkout_root="$PWD/$checkout_root"
fi

if [[ -e "$checkout_root" ]]; then
    verify_existing_checkout "$checkout_root"
else
    if [[ $source_is_remote -eq 0 ]]; then
        check_source_clean
    fi
    mkdir -p "$(dirname "$checkout_root")"

    clone_args=(clone --no-local)
    if [[ $source_is_remote -eq 0 && -f "$source_root/.gitmodules" ]]; then
        clone_args+=(--recurse-submodules)
    fi
    if ! git "${clone_args[@]}" -- "$source_repo" "$checkout_root" 1>&2; then
        die 2 "git clone failed: $source_repo -> $checkout_root (remove any partial checkout before retrying)"
    fi
    if ! checkout_branch "$checkout_root" "$project_git_branch"; then
        die 2 "failed to check out branch '$project_git_branch' in $checkout_root"
    fi
    if [[ -f "$checkout_root/.gitmodules" ]]; then
        if ! git -C "$checkout_root" submodule update --init --recursive --quiet 1>&2; then
            die 2 "failed to initialize submodules in $checkout_root"
        fi
    fi
fi

resolve_identity_or_die "$checkout_root"

if [[ $source_is_remote -eq 0 ]]; then
    copy_untracked_files "$source_root" "$checkout_root" \
        "$untracked_include" "$untracked_exclude"
fi

printf '%s\n' "$checkout_root"
