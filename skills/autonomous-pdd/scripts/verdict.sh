#!/usr/bin/env bash
# verdict.sh — deterministic approval parser for PDD review files.
#
# Usage: verdict.sh <review-file>
#
# stdout carries exactly one word, "ship" or "fix", on success (exit 0).
# Exit 1 means "no parseable signal" (a missing or unreadable file included);
# the Manager answers it with its judgment fallback. Exit 2 is a usage error.
#
# Verdict grammar (case-insensitive; markdown **bold** tolerated; the
# verdict and no-findings lines must start at column zero):
#   ship  a "Verdict: Ship..." line, or the no-findings ending
#         "Looks good. Ship."
#   fix   a "Verdict: fix..." line, or a numbered finding under a "Must fix"
#         heading or group label when no verdict line is present
#
# Precedence: an explicit fix verdict wins over an explicit ship verdict (a
# contradictory review is not a clean approval); an explicit verdict wins
# over the Must fix fallback; the fallback wins over "Looks good. Ship.".
set -euo pipefail

usage() {
    echo "Usage: verdict.sh <review-file>" >&2
}

if [[ $# -ne 1 ]]; then
    usage
    exit 2
fi

review_file=$1
if [[ ! -f "$review_file" ]]; then
    echo "verdict.sh: review file not found: $review_file" >&2
    exit 1
fi
if [[ ! -r "$review_file" ]]; then
    echo "verdict.sh: review file not readable: $review_file" >&2
    exit 1
fi

# Exact-line patterns for the verdict grammar. Verdict and no-findings
# lines must start at column zero: a bullet, blockquote, or indented example
# is a quotation, not the reviewer's verdict, and falls through to the
# judgment fallback.
re_must_fix_header='^[[:space:]]*(#+[[:space:]]+|[-+][[:space:]]+)?must[[:space:]]+fix([[:space:]]*:|[[:space:]]*$)'
re_group_end='^[[:space:]]*(-[[:space:]]+)?(should[[:space:]]+fix|nice[[:space:]]+to[[:space:]]+have)([[:space:]]*:|[[:space:]]*$)'
re_heading='^[[:space:]]*#+[[:space:]]'
re_verdict_line='^verdict[[:space:]]*:'
re_numbered='^[[:space:]]*[0-9]+[.)]([[:space:]]|$)'
re_verdict='^verdict[[:space:]]*:[[:space:]]*(.*)$'
re_ship='^ship([^[:alnum:]]|$)'
re_fix='^fix([^[:alnum:]]|$)'
re_looks_good='^looks[[:space:]]+good\.[[:space:]]+ship\.?[[:space:]]*$'

ship_line=0
fix_line=0
must_fix_finding=0
looks_good=0
in_must_fix=0

# The reviewer's groups are written either as Markdown headings ("## Must
# fix") or as bold bullet labels ("- **Must fix:** ..."), so accept both.
# The label must end in a colon or the line, so prose such as "Must fix
# these first" is not a heading.
is_must_fix_header() {
    [[ $1 =~ $re_must_fix_header ]]
}

is_verdict_line() {
    [[ $1 =~ $re_verdict_line ]]
}

# Another finding group, a new heading, or the verdict trailer closes the
# Must fix section, so later numbered findings are not attributed to it.
ends_must_fix_section() {
    [[ $1 =~ $re_group_end ]] ||
        [[ $1 =~ $re_heading ]] ||
        is_verdict_line "$1"
}

while IFS= read -r raw_line || [[ -n "$raw_line" ]]; do
    # Drop a trailing CR (CRLF review files) and all Markdown bold markers.
    line=${raw_line%$'\r'}
    line=${line//\*/}
    lower=${line,,}

    if is_must_fix_header "$lower"; then
        in_must_fix=1
    elif [[ $in_must_fix -eq 1 ]]; then
        if ends_must_fix_section "$lower"; then
            in_must_fix=0
        elif [[ $lower =~ $re_numbered ]]; then
            must_fix_finding=1
        fi
    fi

    if [[ $lower =~ $re_verdict ]]; then
        value=${BASH_REMATCH[1]}
        if [[ $value =~ $re_ship ]]; then
            ship_line=1
        fi
        if [[ $value =~ $re_fix ]]; then
            fix_line=1
        fi
    fi

    if [[ $lower =~ $re_looks_good ]]; then
        looks_good=1
    fi
done < "$review_file"

if [[ $fix_line -eq 1 ]]; then
    printf 'fix\n'
    exit 0
fi
if [[ $ship_line -eq 1 ]]; then
    printf 'ship\n'
    exit 0
fi
if [[ $must_fix_finding -eq 1 ]]; then
    printf 'fix\n'
    exit 0
fi
if [[ $looks_good -eq 1 ]]; then
    printf 'ship\n'
    exit 0
fi

echo "verdict.sh: no approval or fix verdict found in: $review_file" >&2
exit 1
