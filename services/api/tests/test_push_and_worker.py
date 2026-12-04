"""Testes do cliente FCM HTTP v1 e do worker periódico de alertas."""

from __future__ import annotations

import json
from datetime import UTC, datetime, timedelta

import httpx
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from fastapi.testclient import TestClient
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.config import Settings
from app.models.entities import CanonicalMenuItem, CanonicalRestaurant, GuestDevice, PriceAlert
from app.services.push import FCMClient, PushMessage
from app.worker.alerts_worker import evaluate_alerts_once


def _generate_test_service_account_json() -> str:
    private_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    pem = private_key.private_bytes(
        encoding=serialization.Encoding.PEM,
        format=serialization.PrivateFormat.PKCS8,
        encryption_algorithm=serialization.NoEncryption(),
    ).decode("utf-8")
    return json.dumps(
        {
            "project_id": "compara-food-test",
            "client_email": "fcm-worker@compara-food-test.iam.gserviceaccount.com",
            "private_key": pem,
            "token_uri": "https://oauth2.googleapis.com/token",
        }
    )


def test_fcm_client_simulated_mode() -> None:
    client = FCMClient(settings=Settings(fcm_enabled=False))
    try:
        res = client.send(
            PushMessage(
                token="fake-token-123456789",
                title="Frete grátis",
                body="Entrega grátis no Keeta!",
                data={"route": "/restaurant/123"},
            )
        )
        assert res.success is True
        assert res.simulated is True
        assert res.message_id == "simulated"
    finally:
        client.close()


def test_fcm_client_http_v1_oauth_cache_retry_and_unregistered() -> None:
    sa_json = _generate_test_service_account_json()
    calls: list[str] = []
    fcm_attempts = 0

    def handler(request: httpx.Request) -> httpx.Response:
        nonlocal fcm_attempts
        url = str(request.url)
        calls.append(url)
        if url == "https://oauth2.googleapis.com/token":
            return httpx.Response(200, json={"access_token": f"tok-{len(calls)}", "expires_in": 3600})
        if url == "https://fcm.googleapis.com/v1/projects/compara-food-test/messages:send":
            fcm_attempts += 1
            body = json.loads(request.content.decode("utf-8"))
            token = body["message"]["token"]
            if fcm_attempts == 1:
                return httpx.Response(401, json={"error": {"message": "Expired"}})
            if token == "dead-device-token":
                return httpx.Response(
                    404,
                    json={"error": {"status": "NOT_FOUND", "message": "UNREGISTERED"}},
                )
            return httpx.Response(200, json={"name": "projects/compara-food-test/messages/msg-1"})
        return httpx.Response(500)

    http_client = httpx.Client(transport=httpx.MockTransport(handler))
    settings = Settings(
        fcm_enabled=True,
        fcm_project_id="compara-food-test",
        fcm_service_account_json=sa_json,
    )
    client = FCMClient(settings=settings, http_client=http_client)

    # Primeira chamada recebe 401, renova token e envia com sucesso
    res_ok = client.send(PushMessage(token="valid-token-abc", title="Oferta", body="Teste"))
    assert res_ok.success is True
    assert res_ok.message_id == "projects/compara-food-test/messages/msg-1"
    assert calls.count("https://oauth2.googleapis.com/token") == 2

    # Segunda chamada reutiliza o token cacheado e detecta UNREGISTERED
    res_dead = client.send(PushMessage(token="dead-device-token", title="Oferta", body="Teste"))
    assert res_dead.success is False
    assert res_dead.invalid_token is True
    assert calls.count("https://oauth2.googleapis.com/token") == 2


def test_worker_dispatches_push_for_user_price_drop_and_cleans_invalid_token(
    client: TestClient,
    db_session: Session,
) -> None:
    # Cria guest com push token e faz upgrade para usuário
    guest_res = client.post(
        "/v1/auth/guest",
        json={
            "device_fingerprint": "worker-push-device-01",
            "platform": "android",
            "push_token": "fcm-token-dead-0001",
        },
    )
    assert guest_res.status_code == 200
    g_headers = {"Authorization": f"Bearer {guest_res.json()['access_token']}"}

    up_res = client.post(
        "/v1/auth/upgrade",
        headers=g_headers,
        json={"email": "worker@comparafood.com.br", "password": "secret123", "name": "Carlos"},
    )
    assert up_res.status_code == 201
    u_headers = {"Authorization": f"Bearer {up_res.json()['access_token']}"}

    rest = db_session.scalars(select(CanonicalRestaurant)).first()
    assert rest is not None
    item = db_session.scalars(
        select(CanonicalMenuItem).where(CanonicalMenuItem.canonical_restaurant_id == rest.id)
    ).first()
    assert item is not None

    # Cria alerta de queda de preço com target alto para garantir match imediato
    alert_res = client.post(
        "/v1/alerts",
        headers=u_headers,
        json={
            "canonical_restaurant_id": rest.id,
            "canonical_menu_item_id": item.id,
            "alert_type": "price_drop",
            "target_value_cents": 50000,
        },
    )
    assert alert_res.status_code == 201
    alert_id = alert_res.json()["id"]

    sa_json = _generate_test_service_account_json()
    sent_messages: list[dict] = []

    def handler(request: httpx.Request) -> httpx.Response:
        if str(request.url) == "https://oauth2.googleapis.com/token":
            return httpx.Response(200, json={"access_token": "oauth-ok", "expires_in": 3600})
        payload = json.loads(request.content.decode("utf-8"))
        sent_messages.append(payload["message"])
        return httpx.Response(404, json={"error": {"message": "UNREGISTERED"}})

    fcm = FCMClient(
        settings=Settings(
            fcm_enabled=True,
            fcm_project_id="compara-food-test",
            fcm_service_account_json=sa_json,
        ),
        http_client=httpx.Client(transport=httpx.MockTransport(handler)),
    )

    triggered = evaluate_alerts_once(db_session, push_client=fcm)
    assert triggered == 1
    assert len(sent_messages) == 1
    assert sent_messages[0]["notification"]["title"].startswith("Preço caiu em ")
    assert sent_messages[0]["data"]["route"] == f"/restaurant/{rest.id}"

    # Token inválido deve ter sido limpo no GuestDevice
    device = db_session.scalar(
        select(GuestDevice).where(GuestDevice.device_fingerprint == "worker-push-device-01")
    )
    assert device is not None
    assert device.push_token is None

    # Segunda execução imediata respeita cooldown de 6h
    assert evaluate_alerts_once(db_session, push_client=fcm) == 0

    # Forçando timestamp antigo volta a disparar
    alert_row = db_session.get(PriceAlert, alert_id)
    assert alert_row is not None
    alert_row.last_triggered_at = datetime.now(UTC) - timedelta(hours=7)
    db_session.commit()
    assert evaluate_alerts_once(db_session, push_client=fcm) == 1
