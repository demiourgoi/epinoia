"""Shared git-identity resolution for the autonomous-pdd-spec-kit scripts.

`resolve_git_identity(clone_dir, param_name, param_email)` reads user.name
and user.email in the clone (local and global config), then fills each
missing value from the corresponding parameter. It returns a `GitIdentity`
with the effective values and each field's source: "clone", "parameter" or
"missing".

This module is imported by `launch_container.py`, so identity resolution
matches the autonomous-pdd skill's host scripts exactly.
"""

from __future__ import annotations

import subprocess
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class GitIdentity:
    name: str
    email: str
    name_source: str
    email_source: str

    @property
    def resolved(self) -> bool:
        return bool(self.name and self.email)


def _config_value(clone_dir: Path, key: str) -> str:
    result = subprocess.run(
        ["git", "-C", str(clone_dir), "config", "--get", key],
        capture_output=True,
        text=True,
        errors="surrogateescape",
        check=False,
    )
    if result.returncode != 0:
        return ""
    return result.stdout.strip()


def resolve_git_identity(
    clone_dir: Path | str, param_name: str = "", param_email: str = ""
) -> GitIdentity:
    clone = Path(clone_dir)
    name = _config_value(clone, "user.name")
    email = _config_value(clone, "user.email")

    if name:
        name_source = "clone"
    elif param_name:
        name = param_name
        name_source = "parameter"
    else:
        name_source = "missing"

    if email:
        email_source = "clone"
    elif param_email:
        email = param_email
        email_source = "parameter"
    else:
        email_source = "missing"

    return GitIdentity(name, email, name_source, email_source)
