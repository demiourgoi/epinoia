"""Aletheia: asynchronous change review for terminal coding agents."""

try:
    from importlib.metadata import PackageNotFoundError, version

    try:
        __version__ = version("epinoia-aletheia")
    except PackageNotFoundError:  # running from source without install
        __version__ = "0.0.0.dev0"
except Exception:  # pragma: no cover
    __version__ = "0.0.0.dev0"
