"""Install the bundled Aletheia plugin into a project (`aletheia plugin`).

The plugin directory ships inside the wheel; the command copies it into
the project's `.vibe/plugins/aletheia/` — the location Vibe loads
project plugins from, in trusted folders only, which matches Aletheia's
trust model. Opting a repository into Aletheia means committing the
copied directory; teammates get it from the checkout.

Idempotent: our own marker (the manifest's `name`) recognizes a
previous install and replaces the directory wholesale, so an upgrade is
one copy too. A same-named directory without our manifest is foreign
and refused rather than clobbered.
"""

from __future__ import annotations

import json
import shutil
from pathlib import Path

PLUGIN_NAME = "aletheia"


def bundled_plugin_dir() -> Path:
    """The plugin directory shipped in the wheel."""
    return Path(__file__).resolve().parent / "plugin"


def project_plugins_dir(directory: Path) -> Path:
    """The `.vibe/plugins` directory of the project containing `directory`.

    Like the old installer, the copy lands at the git root of the
    target when one exists: Vibe loads project plugins from the working
    directory's `.vibe/`, and a subdirectory install may be invisible.
    """
    from aletheia_mcp.review import roots

    base = roots.git_root(directory.resolve()) or directory.resolve()
    return base / ".vibe" / "plugins"


def install_plugin(directory: Path) -> Path:
    """Copy the bundled plugin under `<project>/.vibe/plugins/aletheia/`.

    Returns the installed directory. Raises `ValueError` for a foreign
    same-named directory.
    """
    source = bundled_plugin_dir()
    target = project_plugins_dir(directory) / PLUGIN_NAME
    if target.exists() and not _is_ours(target):
        msg = (
            f"{target} already exists and is not an Aletheia plugin "
            "(no matching plugin.json); refusing to overwrite it."
        )
        raise ValueError(msg)
    if target.exists():
        shutil.rmtree(target)
    shutil.copytree(source, target)
    return target


def _is_ours(target: Path) -> bool:
    try:
        manifest = json.loads((target / "plugin.json").read_text(encoding="utf-8"))
    except OSError, ValueError:
        return False
    return isinstance(manifest, dict) and manifest.get("name") == PLUGIN_NAME
