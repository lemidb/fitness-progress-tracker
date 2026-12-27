from pydantic_settings import BaseSettings, SettingsConfigDict
from functools import lru_cache
from pathlib import Path
from urllib.parse import urlsplit


def _is_public_https_origin(origin: str) -> bool:
    parts = urlsplit(origin)
    host = parts.hostname or ""
    local = host in {"localhost", "0.0.0.0", "::1"} or host.startswith("127.") or host.endswith(".localhost")
    return parts.scheme == "https" and bool(host) and "*" not in host and not local


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        case_sensitive=False,
        extra="ignore",
    )

    # ── App ──────────────────────────────────────────────────────────────────
    app_env: str = "development"
    app_debug: bool = False
    app_title: str = "JemawLift API"
    app_version: str = "1.0.0"

    # Comma-separated browser origins allowed by CORS, e.g. "https://app.example.com".
    # The mobile app is not a browser and needs no entry here.
    cors_origins: str = ""

    # Public contact shown on the privacy and account deletion pages. Keep in step with
    # supportEmail in the app (lib/core/config/app_config.dart).
    support_email: str = "lemimelkamu@gmail.com"

    # ── Google ───────────────────────────────────────────────────────────────
    google_credentials_file: str = "credentials/google_oauth.json"
    google_token_file: str = "credentials/token.json"
    google_service_account_file: str = ""
    google_oauth_client_id: str = ""
    google_oauth_client_secret: str = ""
    google_calendar_id: str = "primary"

    # ── Database ─────────────────────────────────────────────────────────────
    database_url: str = ""
    redis_url: str = "redis://localhost:6379/0"

    # ── Supabase ─────────────────────────────────────────────────────────────
    supabase_url: str = ""
    supabase_anon_key: str = ""
    supabase_service_role_key: str = ""

    # ── AI ───────────────────────────────────────────────────────────────────
    openai_api_key: str = ""
    gemini_api_key: str = ""
    gemini_model: str = "gemini-3.8-flash"
    gemini_fallback_model: str = "gemini-3.5-flash-lite"
    gemini_mock_mode: bool = False
    model_path: str = "models/"

    @property
    def is_production(self) -> bool:
        return self.app_env.strip().lower() in {"production", "prod"}

    @property
    def debug_enabled(self) -> bool:
        """Debug output is never enabled in production, whatever APP_DEBUG says."""
        return self.app_debug and not self.is_production

    @property
    def allowed_cors_origins(self) -> list[str]:
        """Only public https origins in production; any origin is accepted elsewhere if unset."""
        origins = [item.strip().rstrip("/") for item in self.cors_origins.split(",") if item.strip()]
        if self.is_production:
            return [origin for origin in origins if _is_public_https_origin(origin)]
        return origins or ["*"]

    @property
    def credentials_dir(self) -> Path:
        return Path(self.google_credentials_file).parent


@lru_cache
def get_settings() -> Settings:
    return Settings()
