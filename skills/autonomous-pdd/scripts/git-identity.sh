#!/usr/bin/env bash
# Shared git-identity resolution for the autonomous-pdd scripts.
#
# Source this file from a script; it only defines functions and globals and
# never changes the caller's shell options.
#
# resolve_git_identity <clone-dir> <git_user_name> <git_user_email>
#
#   Reads user.name and user.email in <clone-dir> (local and global config),
#   then fills each missing value from the corresponding parameter.
#
#   On return:
#     GIT_ID_NAME, GIT_ID_EMAIL            effective values ("" if unresolved)
#     GIT_ID_NAME_SOURCE, GIT_ID_EMAIL_SOURCE
#                                          clone | parameter | missing
#   Returns 0 when both effective values are non-empty, 1 otherwise.

# Reads one git config value from the clone; empty when unset.
git_identity_config_value() {
    local clone_dir=$1 key=$2 value
    value=$(git -C "$clone_dir" config --get "$key" 2>/dev/null || true)
    value="${value#"${value%%[![:space:]]*}"}"
    value="${value%"${value##*[![:space:]]}"}"
    printf '%s' "$value"
}

resolve_git_identity() {
    local clone_dir=$1 param_name=$2 param_email=$3

    GIT_ID_NAME=$(git_identity_config_value "$clone_dir" user.name)
    GIT_ID_EMAIL=$(git_identity_config_value "$clone_dir" user.email)

    if [[ -n "$GIT_ID_NAME" ]]; then
        GIT_ID_NAME_SOURCE=clone
    elif [[ -n "$param_name" ]]; then
        GIT_ID_NAME=$param_name
        GIT_ID_NAME_SOURCE=parameter
    else
        GIT_ID_NAME_SOURCE=missing
    fi

    if [[ -n "$GIT_ID_EMAIL" ]]; then
        GIT_ID_EMAIL_SOURCE=clone
    elif [[ -n "$param_email" ]]; then
        GIT_ID_EMAIL=$param_email
        GIT_ID_EMAIL_SOURCE=parameter
    else
        GIT_ID_EMAIL_SOURCE=missing
    fi

    [[ -n "$GIT_ID_NAME" && -n "$GIT_ID_EMAIL" ]]
}
