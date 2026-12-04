"""Cliente de notificações push via Firebase Cloud Messaging (HTTP v1)."""

from __future__ import annotations

import json
import logging
import time
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

import httpx
import jwt

from app.core.config import Settings, get_settings

logger = logging.getLogger(__name__)

_FCM_SCOPE = "https://www.googleapis.com/auth/firebase.messaging"


@dataclass(frozen=True, slots=True)
class PushMessage:
    """Payload de notificação push para um dispositivo registrado."""

    token: str
    title: str
    body: str
    data: dict[str, str] = field(default_factory=dict)


@dataclass(frozen=True, slots=True)
class PushDeliveryResult:
    """Resultado do envio de uma notificação push."""

    success: bool
    message_id: str | None = None
    invalid_token: bool = False
    error: str | None = None
    simulated: bool = False


class FCMClient:
    """Cliente FCM HTTP v1 com cache de token OAuth2 e fallback simulado para dev."""

    def __init__(
        self,
        settings: Settings | None = None,
        http_client: httpx.Client | None = None,
    ) -> None:
        self._settings = settings or get_settings()
        self._owns_client = http_client is None
        self._http = http_client or httpx.Client(timeout=10.0)
        self._cached_access_token: str | None = None
        self._token_expires_at: float = 0.0
        self._credentials: dict[str, Any] | None = None

    def close(self) -> None:
        """Fecha o cliente HTTP caso tenha sido instanciado internamente."""
        if self._owns_client:
            self._http.close()

    def _load_credentials(self) -> dict[str, Any] | None:
        if self._credentials is not None:
            return self._credentials

        raw_json = self._settings.fcm_service_account_json.strip()
        if raw_json:
            self._credentials = json.loads(raw_json)
            return self._credentials

        sa_path = self._settings.fcm_service_account_path.strip()
        if sa_path:
            path = Path(sa_path)
            if path.is_file():
                self._credentials = json.loads(path.read_text(encoding="utf-8"))
                return self._credentials
        return None

    def _get_access_token(self) -> str:
        now = time.time()
        if self._cached_access_token and now < (self._token_expires_at - 60):
            return self._cached_access_token

        creds = self._load_credentials()
        if not creds or "client_email" not in creds or "private_key" not in creds:
            raise ValueError("Credenciais de Service Account FCM inválidas ou ausentes.")

        token_uri = str(creds.get("token_uri") or self._settings.fcm_token_uri)
        if not token_uri.startswith("https://"):
            raise ValueError("token_uri do FCM deve usar HTTPS.")
        issued_at = int(now)
        assertion_payload = {
            "iss": creds["client_email"],
            "scope": _FCM_SCOPE,
            "aud": token_uri,
            "iat": issued_at,
            "exp": issued_at + 3600,
        }
        assertion = jwt.encode(assertion_payload, creds["private_key"], algorithm="RS256")
        resp = self._http.post(
            token_uri,
            data={
                "grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
                "assertion": assertion,
            },
        )
        resp.raise_for_status()
        body = resp.json()
        access_token = str(body["access_token"])
        expires_in = int(body.get("expires_in", 3600))
        self._cached_access_token = access_token
        self._token_expires_at = now + expires_in
        return access_token

    def _is_invalid_token_error(self, resp: httpx.Response) -> bool:
        if resp.status_code == 404:
            return True
        if resp.status_code != 400:
            return False
        text = resp.text.upper()
        return "UNREGISTERED" in text or "INVALID_ARGUMENT" in text or "REGISTRATION_TOKEN" in text

    def send(self, message: PushMessage) -> PushDeliveryResult:
        """Envia notificação FCM HTTP v1 (ou simula em modo desenvolvimento)."""
        if not self._settings.fcm_enabled:
            logger.info(
                "[FCM SIMULADO] token=%s title=%s body=%s data=%s",
                message.token[:12],
                message.title,
                message.body,
                message.data,
            )
            return PushDeliveryResult(success=True, message_id="simulated", simulated=True)

        creds = self._load_credentials()
        project_id = self._settings.fcm_project_id.strip() or str((creds or {}).get("project_id", "")).strip()
        if not project_id or not creds:
            logger.warning("FCM habilitado, mas credenciais ou FCM_PROJECT_ID não estão configurados.")
            return PushDeliveryResult(success=False, error="Credenciais FCM não configuradas.")

        endpoint = f"https://fcm.googleapis.com/v1/projects/{project_id}/messages:send"
        payload = {
            "message": {
                "token": message.token,
                "notification": {"title": message.title, "body": message.body},
                "data": message.data,
                "android": {
                    "priority": "HIGH",
                    "notification": {"channel_id": "price_alerts"},
                },
                "apns": {"payload": {"aps": {"sound": "default"}}},
            }
        }

        for attempt in range(2):
            try:
                access_token = self._get_access_token()
                resp = self._http.post(
                    endpoint,
                    headers={"Authorization": f"Bearer {access_token}"},
                    json=payload,
                )
            except Exception as exc:
                logger.exception("Erro de transporte/autenticação ao enviar push FCM")
                return PushDeliveryResult(success=False, error=str(exc))

            if resp.status_code == 401 and attempt == 0:
                self._cached_access_token = None
                self._token_expires_at = 0.0
                continue

            if resp.is_success:
                msg_id = str(resp.json().get("name", ""))
                return PushDeliveryResult(success=True, message_id=msg_id)

            invalid = self._is_invalid_token_error(resp)
            err_detail = f"HTTP {resp.status_code}: {resp.text[:300]}"
            logger.warning("Falha no envio FCM (invalid_token=%s): %s", invalid, err_detail)
            return PushDeliveryResult(success=False, invalid_token=invalid, error=err_detail)

        return PushDeliveryResult(success=False, error="Falha após renovação de token FCM.")
