"""Command line entry point.

`aletheia serve` runs the review server; the `hook-*` commands are the
Vibe hook entry points (stdin payload in, JSON response on stdout,
exit 0 — fail-open by contract).
"""

from cyclopts import App

from aletheia_mcp import __version__
from aletheia_mcp.settings import get_settings
from aletheia_mcp.web.server import run_forever

app = App(
    name="aletheia",
    help="Asynchronous change review for the Vibe CLI: baselines, a live diff GUI, approve/reject feedback.",
    version=__version__,
)


@app.default
def serve() -> None:
    """Run the review web server (loopback; publishes the machine-wide port file)."""
    run_forever(get_settings())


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


if __name__ == "__main__":  # pragma: no cover
    app()
