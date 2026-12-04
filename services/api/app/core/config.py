"""Configurações da aplicação carregadas via variáveis de ambiente."""

from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Configurações tipadas da API e do worker."""

    app_env: str = "development"
    app_name: str = "Compara Food API"
    log_level: str = "INFO"

    jwt_secret_key: str = "dev-secret-change-in-production-32chars-min"
    jwt_algorithm: str = "HS256"
    jwt_expire_minutes: int = 43200  # 30 dias para sessão guest

    database_url: str = "sqlite:///./compara_food_local.db"
    redis_url: str = "redis://localhost:6379/0"

    ifood_connector_mode: str = "simulated"
    ninetynine_connector_mode: str = "simulated"
    keeta_connector_mode: str = "simulated"
    connector_timeout_seconds: float = 2.5

    sentry_dsn: str = ""

    # Firebase Cloud Messaging (HTTP v1) e Worker
    fcm_enabled: bool = False
    fcm_project_id: str = ""
    fcm_service_account_json: str = ""
    fcm_service_account_path: str = ""
    fcm_token_uri: str = "https://oauth2.googleapis.com/token"
    alert_poll_interval_seconds: int = 300
    alert_cooldown_hours: int = 6
    run_seed_on_start: bool = False

    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )


@lru_cache
def get_settings() -> Settings:
    """Retorna instância cacheada das configurações."""
    return Settings()
