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


def test_serve_token_resolves() -> None:
    # The launcher spawns `-m aletheia_mcp.main serve` and the README
    # documents `aletheia serve`: the token must name a real command.
    command, _bound, _ignored = app.parse_args(["serve"])
    assert command.__name__ == "serve"


def test_no_tokens_runs_serve_by_default() -> None:
    command, _bound, _ignored = app.parse_args([])
    assert command.__name__ == "serve"


def test_hook_commands_import_no_server_stack() -> None:
    # D9: hook entry points stay lean. Importing the CLI module (which
    # every `aletheia hook-*` invocation does) must not pull in uvicorn,
    # starlette, or pydantic; those imports live inside `serve()`.
    import subprocess
    import sys

    code = (
        "import sys; import aletheia_mcp.main; "
        "heavy = [m for m in sys.modules if m.split('.')[0] in "
        "{'uvicorn', 'starlette', 'pydantic', 'pydantic_settings'}]; "
        "print('\\n'.join(sorted(heavy)))"
    )
    result = subprocess.run(
        [sys.executable, "-c", code],
        capture_output=True,
        text=True,
        check=True,
    )
    assert result.stdout.strip() == ""
