"""Command line entry point.

`aletheia serve` runs the review server; the `hook-*` commands are the
Vibe hook entry points (stdin payload in, JSON response on stdout,
exit 0 — fail-open by contract).
"""

import sys
from pathlib import Path

from cyclopts import App

from aletheia_mcp import __version__

app = App(
    name="aletheia",
    help="Asynchronous change review for the Vibe CLI: baselines, a live diff GUI, approve/reject feedback.",
    version=__version__,
)


@app.command
def serve() -> None:
    """Run the review web server (loopback; publishes the machine-wide port file)."""
    # Imported here, not at module level: every hook invocation loads this
    # module, and the hook contract (D9) keeps them free of the server stack
    # (uvicorn, starlette, pydantic) so they start fast.
    from aletheia_mcp.settings import get_settings
    from aletheia_mcp.web.server import run_forever

    run_forever(get_settings())


# Bare `aletheia` runs the server too; the named `serve` token must also
# resolve, because the launcher spawns `-m aletheia_mcp.main serve` and the
# README documents `aletheia serve`.
app.default_command = serve


@app.command
def hook_record() -> None:
    """pre_tool hook: record the file a built-in edit is about to change."""
    from aletheia_mcp.hooks import record

    raise SystemExit(record.main())


@app.command
def hook_notify() -> None:
    """post_tool hook: clean up failed edits, show the review URL once per turn."""
    from aletheia_mcp.hooks import notify

    raise SystemExit(notify.main())


@app.command
def hook_review() -> None:
    """post_agent hook: deny the turn when the user rejected files in the GUI."""
    from aletheia_mcp.hooks import review

    raise SystemExit(review.main())


@app.command
def hook_context() -> None:
    """session_start hook: inject the one-line review context for the model."""
    from aletheia_mcp.hooks import session

    raise SystemExit(session.main())


@app.command
def plugin(directory: Path = Path(".")) -> None:
    """Install the Aletheia Vibe plugin into the project's .vibe/plugins/."""
    from aletheia_mcp.plugin_install import install_plugin

    try:
        target = install_plugin(directory)
    except ValueError as error:
        print(f"aletheia: {error}", file=sys.stderr)
        raise SystemExit(1) from error
    print(f"Installed the aletheia plugin ({target}).")
    print("Commit it so the repository opts into Aletheia, then restart Vibe.")


if __name__ == "__main__":  # pragma: no cover
    app()
