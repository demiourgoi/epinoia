"""The standalone review server (`aletheia serve`).

One process per machine: it binds a loopback socket (a free OS-assigned
port), writes the machine-wide port file so the lean hook processes can
find it, and serves until killed. The port file is written with an
atomic replace as soon as the socket accepts connections, and it is
never deleted on shutdown — readers health-check it instead
(`hooks/launcher.py`).
"""

from __future__ import annotations

import socket

import uvicorn

from aletheia_mcp import ports
from aletheia_mcp.errors import ServerStartError
from aletheia_mcp.settings import Settings
from aletheia_mcp.web.app import create_app


class _PortRecordingServer(uvicorn.Server):
    """A uvicorn server that publishes its bound port on startup."""

    async def startup(self, sockets: list[socket.socket] | None = None) -> None:
        await super().startup(sockets=sockets)
        _host, port = _socket_address(self)
        ports.write_port(port)


def run_forever(settings: Settings) -> None:
    """Serve the review app on a free loopback port until killed."""
    config = uvicorn.Config(
        create_app(),
        host=settings.host,
        port=0,  # the OS assigns a free port; it is published via the port file
        log_level="warning",
        access_log=False,
    )
    server = _PortRecordingServer(config)
    try:
        server.run()
    except OSError as error:
        msg = (
            f"Could not start the review web server on {settings.host} (autodetected free port). "
            "Check that the host is bindable and no firewall blocks loopback sockets."
        )
        raise ServerStartError(msg) from error


def _socket_address(server: uvicorn.Server) -> tuple[str, int]:
    sockets = server.servers[0].sockets if server.servers else []
    address = sockets[0].getsockname()
    return str(address[0]), int(address[1])
