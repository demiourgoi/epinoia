from importlib.metadata import entry_points
from importlib.metadata import version as pkg_version

from aletheia_mcp.main import app


def test_version() -> None:
    assert pkg_version("epinoia-aletheia")


def test_console_script_registered() -> None:
    eps = entry_points()
    scripts = eps.select(group="console_scripts") if hasattr(eps, "select") else eps
    aletheia = [ep for ep in scripts if ep.name == "aletheia"]
    assert aletheia, "console script 'aletheia' must be registered"
    assert aletheia[0].value == "aletheia_mcp.main:app"


def test_main_app_is_cyclopts() -> None:
    assert app.name == ("aletheia",) and app.version
