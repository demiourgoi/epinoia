"""Command line entry point: `aletheia serve` runs the review server."""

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
    """Run the review web server (loopback; publishes ~/.aletheia_port)."""
    run_forever(get_settings())


if __name__ == "__main__":  # pragma: no cover
    app()
