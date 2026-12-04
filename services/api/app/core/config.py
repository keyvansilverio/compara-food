"""Configurações da aplicação carregadas via variáveis de ambiente."""

from functools import lru_cache
from typing import Annotated

from pydantic import Field, field_validator, model_validator
from pydantic_settings import BaseSettings, NoDecode, SettingsConfigDict

_DEFAULT_DEV_JWT_SECRET = "dev-secret-change-in-production-32chars-min"  # nosec B105
_ALLOWED_JWT_ALGORITHMS = {"HS256", "HS384", "HS512"}


class Settings(BaseSettings):
    """Configurações tipadas da API e do worker."""

    app_env: str = "development"
    app_name: str = "Compara Food API"
    log_level: str = "INFO"

    jwt_secret_key: str = _DEFAULT_DEV_JWT_SECRET
    jwt_algorithm: str = "HS256"
    jwt_expire_minutes: int = 43200  # 30 dias para sessão guest
    jwt_issuer: str = "compara-food-api"
    jwt_audience: str = "compara-food-client"

    # CORS, Hosts e Hardening HTTP
    cors_allowed_origins: Annotated[list[str], NoDecode] = Field(
        default_factory=lambda: ["http://localhost:3000", "http://127.0.0.1:3000"]
    )
    trusted_hosts: Annotated[list[str], NoDecode] = Field(default_factory=lambda: ["*"])
    enable_api_docs: bool | None = None
    trust_proxy_headers: bool = False
    max_request_body_bytes: int = 1_048_576  # 1 MiB

    # Rate Limiting
    rate_limit_enabled: bool = True
    rate_limit_default_per_minute: int = 120
    rate_limit_auth_per_minute: int = 20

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

    @field_validator("cors_allowed_origins", "trusted_hosts", mode="before")
    @classmethod
    def _parse_csv_or_list(cls, value: object) -> list[str]:
        if isinstance(value, str):
            stripped = value.strip()
            if not stripped:
                return []
            if stripped.startswith("["):
                import json

                parsed = json.loads(stripped)
                if isinstance(parsed, list):
                    return [str(item).strip() for item in parsed if str(item).strip()]
            return [item.strip() for item in stripped.split(",") if item.strip()]
        if isinstance(value, list):
            return [str(item).strip() for item in value if str(item).strip()]
        return []

    @property
    def is_production(self) -> bool:
        return self.app_env.strip().lower() not in {"development", "dev", "test", "testing"}

    @property
    def docs_enabled(self) -> bool:
        if self.enable_api_docs is not None:
            return self.enable_api_docs
        return not self.is_production

    @model_validator(mode="after")
    def _validate_security_settings(self) -> "Settings":
        if self.jwt_algorithm not in _ALLOWED_JWT_ALGORITHMS:
            raise ValueError(f"Algoritmo JWT não permitido: {self.jwt_algorithm}")
        if self.jwt_expire_minutes <= 0:
            raise ValueError("jwt_expire_minutes deve ser positivo.")
        if self.max_request_body_bytes < 1024:
            raise ValueError("max_request_body_bytes deve ser >= 1024 bytes.")

        if self.is_production:
            secret = self.jwt_secret_key.strip()
            if secret == _DEFAULT_DEV_JWT_SECRET or len(secret) < 32:
                raise ValueError(
                    "JWT_SECRET_KEY insegura para ambiente não-desenvolvimento (mínimo 32 caracteres)."
                )
            if "*" in self.cors_allowed_origins:
                raise ValueError(
                    "CORS_ALLOWED_ORIGINS não pode conter wildcard '*' fora de desenvolvimento."
                )
        return self


@lru_cache
def get_settings() -> Settings:
    """Retorna instância cacheada das configurações."""
    return Settings()
