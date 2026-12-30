"""Trusted-root helpers: the git-root lookup and path containment.

The recorder hook refuses paths outside the trusted project root before
recording them, and the server re-checks the same invariant (defense in
depth). Paths are authorized only inside the git repository root of the
working directory, falling back to the working directory itself — the
same criterion the Vibe CLI applies to file tools inside its workspace
roots.
"""

from __future__ import annotations

import subprocess
from pathlib import Path


def git_root(directory: Path) -> Path | None:
    """The git repository root containing `directory`, if any."""
    try:
        output = subprocess.run(  # noqa: S603 - invoking git by name is the point here
            ["git", "-C", str(directory), "rev-parse", "--show-toplevel"],  # noqa: S607
            capture_output=True,
            text=True,
            check=True,
            timeout=10,
        )
    except subprocess.CalledProcessError, subprocess.TimeoutExpired, OSError:
        return None
    return Path(output.stdout.strip()).resolve()


def trusted_root(working_dir: Path) -> Path:
    """The trusted root for a recording: the git repository root of the
    working directory, falling back to the working directory."""
    return git_root(working_dir) or working_dir.resolve()


def contains(root: Path, path: Path) -> bool:
    """True when `path` (already resolved, symlinks followed) is inside
    or equal to `root`. `..`, absolute-outside and symlink-escape spellings
    fail alike because containment is checked after resolution."""
    try:
        path.relative_to(root)
    except ValueError:
        return False
    return True
