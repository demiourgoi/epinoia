#!/usr/bin/env python3
"""Deterministic approval parser for PDD review files.

Usage: verdict.py <review-file>

stdout carries exactly one word, "ship" or "fix", on success (exit 0).
Exit 1 means "no parseable signal" (a missing or unreadable file included);
the Manager answers it with its judgment fallback. Exit 2 is a usage error.

Verdict grammar (case-insensitive; markdown **bold** tolerated; the verdict
and no-findings lines must start at column zero):
  ship  a "Verdict: Ship..." line, or the no-findings ending
        "Looks good. Ship."
  fix   a "Verdict: fix..." line, or a numbered finding under a "Must fix"
        heading or group label when no verdict line is present

Precedence: an explicit fix verdict wins over an explicit ship verdict (a
contradictory review is not a clean approval); an explicit verdict wins over
the Must fix fallback; the fallback wins over "Looks good. Ship.".
"""

from __future__ import annotations

import os
import re
import sys

RE_MUST_FIX_HEADER = re.compile(r"^\s*(?:#+\s*|[-+]\s+)?must\s+fix(?:\s*:|\s*$)")
RE_GROUP_END = re.compile(
    r"^\s*(?:[-+]\s+)?(?:should\s+fix|nice\s+to\s+have)(?:\s*:|\s*$)"
)
RE_HEADING = re.compile(r"^\s*#+\s")
RE_VERDICT_LINE = re.compile(r"^verdict\s*:")
RE_NUMBERED = re.compile(r"^\s*[0-9]+[.)](?:\s|$)")
RE_VERDICT = re.compile(r"^verdict\s*:\s*(.*)$")
RE_SHIP = re.compile(r"^ship(?:[^a-z0-9]|$)")
RE_FIX = re.compile(r"^fix(?:[^a-z0-9]|$)")
RE_LOOKS_GOOD = re.compile(r"^looks\s+good\.\s+ship\.?\s*$")


def usage() -> None:
    print("Usage: verdict.py <review-file>", file=sys.stderr)


def fail(message: str) -> None:
    print(f"verdict.py: {message}", file=sys.stderr)
    sys.exit(1)


def main(argv: list[str]) -> int:
    if len(argv) != 1:
        usage()
        return 2

    path = argv[0]
    if not os.path.isfile(path):
        fail(f"review file not found: {path}")

    try:
        with open(path, "r", encoding="utf-8", errors="replace") as review:
            lines = review.readlines()
    except OSError as exc:
        fail(f"review file not readable: {path}: {exc}")

    ship_line = False
    fix_line = False
    must_fix_finding = False
    looks_good = False
    in_must_fix = False

    for raw_line in lines:
        line = raw_line.rstrip("\r\n").replace("*", "")
        lower = line.lower()

        if RE_MUST_FIX_HEADER.match(lower):
            in_must_fix = True
        elif in_must_fix:
            if (
                RE_GROUP_END.match(lower)
                or RE_HEADING.match(lower)
                or RE_VERDICT_LINE.match(lower)
            ):
                in_must_fix = False
            elif RE_NUMBERED.match(lower):
                must_fix_finding = True

        verdict = RE_VERDICT.match(lower)
        if verdict:
            value = verdict.group(1)
            if RE_SHIP.match(value):
                ship_line = True
            if RE_FIX.match(value):
                fix_line = True

        if RE_LOOKS_GOOD.match(lower):
            looks_good = True

    if fix_line:
        print("fix")
        return 0
    if ship_line:
        print("ship")
        return 0
    if must_fix_finding:
        print("fix")
        return 0
    if looks_good:
        print("ship")
        return 0

    fail(f"no approval or fix verdict found in: {path}")
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
