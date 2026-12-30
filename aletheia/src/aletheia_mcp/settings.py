"""Application configuration, read from `ALETHEIA_*` environment variables."""

from pydantic import field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Aletheia configuration.

    - `ALETHEIA_HOST`: bind host for the review web server. Default
      `127.0.0.1`. The review GUI is a loopback service, only reachable
      from the machine running the agent: only loopback addresses are
      accepted (choose between `127.0.0.1`, `::1`, and `localhost`),
      anything else fails at startup. The port is autodetected (a free
      OS-assigned port) and published via the machine-wide port file
      (`ALETHEIA_PORT_FILE` overrides its path).
    """

    model_config = SettingsConfigDict(env_prefix="ALETHEIA_")

    host: str = "127.0.0.1"

    @field_validator("host")
    @classmethod
    def _loopback_only(cls, value: str) -> str:
        if value not in {"127.0.0.1", "::1", "localhost"}:
            msg = (
                f"ALETHEIA_HOST must be a loopback address (127.0.0.1, ::1, or localhost), got {value!r}: "
                "the review API is loopback-only by design."
            )
            raise ValueError(msg)
        return value


settings = Settings()


def get_settings() -> Settings:
    """Return the process-wide settings singleton (env read once at import)."""
    return settings
