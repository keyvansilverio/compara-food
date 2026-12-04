"""Suíte de segurança (OWASP API Top 10), hardening HTTP, LGPD e edge cases de negócio."""

from __future__ import annotations

import math
from datetime import UTC, datetime, timedelta

import jwt
import pytest
from fastapi.testclient import TestClient
from pydantic import ValidationError
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.connectors.base import DeliveryPlatformConnector, PlatformQuoteResult
from app.connectors.registry import ConnectorRegistry
from app.core.config import Settings, get_settings
from app.core.security import create_access_token, hash_password, verify_password
from app.core.url_validation import (
    UnsafeClickoutURLError,
    validate_deep_link_url,
    validate_web_fallback_url,
)
from app.models.entities import (
    CanonicalMenuItem,
    CanonicalRestaurant,
    ClickoutEvent,
    Favorite,
    GuestDevice,
    PlatformListing,
    PriceAlert,
    SearchHistory,
    User,
    UserAddress,
)


def _create_guest(client: TestClient, fingerprint: str) -> dict[str, str]:
    res = client.post(
        "/v1/auth/guest",
        json={"device_fingerprint": fingerprint, "platform": "android"},
    )
    assert res.status_code == 200
    return {"Authorization": f"Bearer {res.json()['access_token']}"}


def _create_user(client: TestClient, fingerprint: str, email: str, password: str = "SenhaForte123") -> dict:
    guest_headers = _create_guest(client, fingerprint)
    up = client.post(
        "/v1/auth/upgrade",
        headers=guest_headers,
        json={"email": email, "password": password, "name": "Usuario Teste"},
    )
    assert up.status_code == 201
    return {
        "guest_headers": guest_headers,
        "user_headers": {"Authorization": f"Bearer {up.json()['access_token']}"},
        "owner_id": up.json()["owner_id"],
    }


def test_security_headers_and_correlation_id_sanitization(client: TestClient) -> None:
    res = client.get("/health/live", headers={"X-Correlation-ID": "valid-cid_123"})
    assert res.status_code == 200
    assert res.headers["X-Correlation-ID"] == "valid-cid_123"
    assert res.headers["X-Request-ID"] == "valid-cid_123"
    assert res.headers["X-Content-Type-Options"] == "nosniff"
    assert res.headers["X-Frame-Options"] == "DENY"
    assert res.headers["Referrer-Policy"] == "strict-origin-when-cross-origin"
    assert "geolocation=()" in res.headers["Permissions-Policy"]
    assert res.headers["Cross-Origin-Opener-Policy"] == "same-origin"
    assert res.headers["Cross-Origin-Resource-Policy"] == "same-origin"
    assert "frame-ancestors 'none'" in res.headers["Content-Security-Policy"]

    # Injeta header malicioso com CRLF / caracteres inválidos -> deve ser substituído por UUID limpo
    evil = client.get("/health/live", headers={"X-Correlation-ID": "bad value\r\nX-Injected: 1"})
    assert evil.status_code == 200
    cid = evil.headers["X-Correlation-ID"]
    assert cid != "bad value\r\nX-Injected: 1"
    assert len(cid) == 36

    # Rotas de autenticação devem proibir cache
    auth_res = client.post(
        "/v1/auth/guest",
        json={"device_fingerprint": "sec-cache-device-01", "platform": "android"},
    )
    assert auth_res.status_code == 200
    assert auth_res.headers.get("Cache-Control") == "no-store"


def test_cors_does_not_allow_arbitrary_origin_with_credentials(client: TestClient) -> None:
    res = client.options(
        "/v1/search",
        headers={
            "Origin": "https://evil.example.com",
            "Access-Control-Request-Method": "GET",
        },
    )
    assert res.headers.get("access-control-allow-origin") != "https://evil.example.com"
    assert res.headers.get("access-control-allow-credentials") != "true"


def test_production_settings_rejects_weak_jwt_and_wildcard_cors() -> None:
    with pytest.raises(ValidationError):
        Settings(app_env="production")

    with pytest.raises(ValidationError):
        Settings(
            app_env="production",
            jwt_secret_key="short",
            cors_allowed_origins=["https://app.comparafood.com.br"],
        )

    with pytest.raises(ValidationError):
        Settings(
            app_env="production",
            jwt_secret_key="A" * 40,
            cors_allowed_origins=["*"],
        )

    ok = Settings(
        app_env="production",
        jwt_secret_key="S" * 48,
        cors_allowed_origins="https://app.comparafood.com.br,https://admin.comparafood.com.br",
    )
    assert ok.is_production is True
    assert ok.docs_enabled is False
    assert ok.cors_allowed_origins == [
        "https://app.comparafood.com.br",
        "https://admin.comparafood.com.br",
    ]


def test_jwt_hardening_rejects_forged_expired_wrong_claims_and_deleted_subject(
    client: TestClient,
) -> None:
    settings = get_settings()

    # Token com assinatura inválida
    assert (
        client.get("/v1/favorites", headers={"Authorization": "Bearer invalid.jwt.token"}).status_code == 401
    )

    # Token assinado com algoritmo 'none'
    none_token = jwt.encode(
        {"sub": "fake", "owner_type": "user"},
        "",
        algorithm="none",
    )
    assert client.get("/v1/favorites", headers={"Authorization": f"Bearer {none_token}"}).status_code == 401

    # Token expirado
    expired_token = create_access_token(
        "nonexistent-id",
        "user",
        expires_delta=timedelta(minutes=-5),
    )
    res_expired = client.get(
        "/v1/favorites",
        headers={"Authorization": f"Bearer {expired_token}"},
    )
    assert res_expired.status_code == 401

    # Token com audience errada
    wrong_aud = jwt.encode(
        {
            "sub": "123",
            "owner_type": "user",
            "iss": settings.jwt_issuer,
            "aud": "other-client",
            "jti": "jti-1",
            "iat": int(datetime.now(UTC).timestamp()),
            "nbf": int(datetime.now(UTC).timestamp()),
            "exp": int((datetime.now(UTC) + timedelta(minutes=10)).timestamp()),
        },
        settings.jwt_secret_key,
        algorithm=settings.jwt_algorithm,
    )
    assert client.get("/v1/favorites", headers={"Authorization": f"Bearer {wrong_aud}"}).status_code == 401

    # Token com owner_type adulterado ("admin")
    forged_role = create_access_token("some-id", "admin")
    assert client.get("/v1/favorites", headers={"Authorization": f"Bearer {forged_role}"}).status_code == 401

    # Token válido criptograficamente, mas cujo usuário não existe no banco
    ghost_token = create_access_token("00000000-0000-0000-0000-000000000000", "user")
    assert client.get("/v1/favorites", headers={"Authorization": f"Bearer {ghost_token}"}).status_code == 401


def test_guest_endpoint_cannot_takeover_upgraded_user_account(client: TestClient) -> None:
    account = _create_user(client, "device-takeover-01", "vitima@comparafood.com.br")

    # Atacante conhece o device_fingerprint da vítima e chama /v1/auth/guest
    takeover = client.post(
        "/v1/auth/guest",
        json={"device_fingerprint": "device-takeover-01", "platform": "android"},
    )
    assert takeover.status_code == 409
    assert "access_token" not in takeover.json()

    # Token guest antigo da sessão já promovida também não pode mais ser usado como guest
    assert client.get("/v1/addresses", headers=account["guest_headers"]).status_code == 401


def test_device_fingerprint_hijack_blocked_on_login_and_push_token(client: TestClient) -> None:
    user_a = _create_user(client, "victim-device-fp-01", "usera@comparafood.com.br")
    user_b = _create_user(client, "attacker-device-fp-02", "userb@comparafood.com.br")

    # Usuário B tenta vincular dispositivo do Usuário A via push-token
    push_hijack = client.post(
        "/v1/auth/push-token",
        headers=user_b["user_headers"],
        json={
            "push_token": "evil-push-token-123456",
            "device_fingerprint": "victim-device-fp-01",
            "platform": "android",
        },
    )
    assert push_hijack.status_code == 403

    # Usuário B tenta tomar posse do dispositivo do Usuário A no login
    login_hijack = client.post(
        "/v1/auth/login",
        json={
            "email": "userb@comparafood.com.br",
            "password": "SenhaForte123",
            "device_fingerprint": "victim-device-fp-01",
        },
    )
    assert login_hijack.status_code == 403

    # Usuário A continua operando normalmente seu dispositivo
    ok_push = client.post(
        "/v1/auth/push-token",
        headers=user_a["user_headers"],
        json={
            "push_token": "legit-push-token-123456",
            "device_fingerprint": "victim-device-fp-01",
            "platform": "android",
        },
    )
    assert ok_push.status_code == 200


def test_idor_isolation_between_users(client: TestClient, db_session: Session) -> None:
    user_a = _create_user(client, "idor-device-a", "idora@comparafood.com.br")
    user_b = _create_user(client, "idor-device-b", "idorb@comparafood.com.br")

    rest = db_session.scalars(select(CanonicalRestaurant)).first()
    assert rest is not None

    # Usuário A cria endereço, favorito, busca e alerta
    assert (
        client.post(
            "/v1/addresses/resolve",
            headers=user_a["user_headers"],
            json={"cep": "05422-001", "label": "Casa A"},
        ).status_code
        == 200
    )
    assert (
        client.post(
            "/v1/favorites",
            headers=user_a["user_headers"],
            json={"canonical_restaurant_id": rest.id},
        ).status_code
        == 201
    )
    assert (
        client.get(
            "/v1/search",
            headers=user_a["user_headers"],
            params={"lat": -23.5632, "lng": -46.6542, "q": "Smash"},
        ).status_code
        == 200
    )
    alert_res = client.post(
        "/v1/alerts",
        headers=user_a["user_headers"],
        json={
            "canonical_restaurant_id": rest.id,
            "alert_type": "free_delivery",
            "target_value_cents": 500,
        },
    )
    assert alert_res.status_code == 201
    alert_id = alert_res.json()["id"]

    # Usuário B não enxerga nada de A
    assert client.get("/v1/addresses", headers=user_b["user_headers"]).json() == []
    assert client.get("/v1/favorites", headers=user_b["user_headers"]).json() == []
    assert client.get("/v1/history", headers=user_b["user_headers"]).json() == []
    assert client.get("/v1/alerts", headers=user_b["user_headers"]).json() == []

    # Usuário B não consegue alterar ou deletar alerta de A
    assert (
        client.patch(
            f"/v1/alerts/{alert_id}",
            headers=user_b["user_headers"],
            json={"is_active": False},
        ).status_code
        == 404
    )
    assert client.delete(f"/v1/alerts/{alert_id}", headers=user_b["user_headers"]).status_code == 404

    # Usuário B não consegue remover favorito de A
    assert client.delete(f"/v1/favorites/{rest.id}", headers=user_b["user_headers"]).status_code == 204
    assert len(client.get("/v1/favorites", headers=user_a["user_headers"]).json()) == 1
    assert len(client.get("/v1/alerts", headers=user_a["user_headers"]).json()) == 1


def test_complete_lgpd_deletion_removes_all_user_and_clickout_data(
    client: TestClient,
    db_session: Session,
) -> None:
    guest_headers = _create_guest(client, "lgpd-device-001")
    rest = db_session.scalars(select(CanonicalRestaurant)).first()
    assert rest is not None

    # Cria dados enquanto ainda é guest (inclusive clickout)
    assert (
        client.post(
            "/v1/addresses/resolve",
            headers=guest_headers,
            json={"cep": "01310-100"},
        ).status_code
        == 200
    )
    assert (
        client.post(
            "/v1/favorites",
            headers=guest_headers,
            json={"canonical_restaurant_id": rest.id},
        ).status_code
        == 201
    )
    assert (
        client.get(
            "/v1/search",
            headers=guest_headers,
            params={"lat": -23.5632, "lng": -46.6542, "q": "Burger"},
        ).status_code
        == 200
    )
    assert (
        client.post(
            "/v1/alerts",
            headers=guest_headers,
            json={
                "canonical_restaurant_id": rest.id,
                "alert_type": "free_delivery",
                "target_value_cents": 500,
            },
        ).status_code
        == 201
    )
    assert (
        client.post(
            "/v1/clickout",
            headers=guest_headers,
            json={"canonical_restaurant_id": rest.id, "platform": "ifood", "estimated_total_cents": 4500},
        ).status_code
        == 200
    )

    # Faz upgrade para usuário
    up = client.post(
        "/v1/auth/upgrade",
        headers=guest_headers,
        json={"email": "lgpd@comparafood.com.br", "password": "SenhaSegura123"},
    )
    assert up.status_code == 201
    user_id = up.json()["owner_id"]
    user_headers = {"Authorization": f"Bearer {up.json()['access_token']}"}

    # Confirma que clickout foi migrado para o user
    clickouts = db_session.scalars(select(ClickoutEvent).where(ClickoutEvent.owner_id == user_id)).all()
    assert len(clickouts) == 1

    # Executa exclusão LGPD
    assert client.delete("/v1/auth/me", headers=user_headers).status_code == 204

    # Token da conta excluída é imediatamente invalidado
    assert client.get("/v1/addresses", headers=user_headers).status_code == 401
    assert client.get("/v1/favorites", headers=user_headers).status_code == 401

    # Nenhum resquício no banco
    assert db_session.get(User, user_id) is None
    assert db_session.scalars(select(GuestDevice).where(GuestDevice.user_id == user_id)).all() == []
    for model in (UserAddress, Favorite, SearchHistory, PriceAlert, ClickoutEvent):
        assert db_session.scalars(select(model).where(model.owner_id == user_id)).all() == []


def test_clickout_url_allowlist_blocks_open_redirect_and_uri_injection(
    client: TestClient,
    db_session: Session,
) -> None:
    with pytest.raises(UnsafeClickoutURLError):
        validate_deep_link_url("ifood", "javascript:alert(1)")
    with pytest.raises(UnsafeClickoutURLError):
        validate_deep_link_url("ifood", "keeta://restaurant/wrong-platform")
    with pytest.raises(UnsafeClickoutURLError):
        validate_web_fallback_url("ifood", "http://www.ifood.com.br/inseguro")
    with pytest.raises(UnsafeClickoutURLError):
        validate_web_fallback_url("ifood", "https://ifood.com.br.evil.com/phish")
    with pytest.raises(UnsafeClickoutURLError):
        validate_web_fallback_url("keeta", "https://www.mykeeta.com@evil.com/phish")

    # Simula listing adulterado no banco e garante que POST /v1/clickout recusa sem gravar evento
    listing = db_session.scalars(select(PlatformListing).where(PlatformListing.platform == "ifood")).first()
    assert listing is not None
    listing.web_fallback_url = "https://evil.example.com/redirect"
    db_session.commit()

    before_count = len(db_session.scalars(select(ClickoutEvent)).all())
    res = client.post(
        "/v1/clickout",
        json={
            "canonical_restaurant_id": listing.canonical_restaurant_id,
            "platform": "ifood",
            "estimated_total_cents": 3200,
        },
    )
    assert res.status_code == 422
    after_count = len(db_session.scalars(select(ClickoutEvent)).all())
    assert after_count == before_count


def test_password_validation_sqli_nan_coords_oversized_body_and_alert_integrity(
    client: TestClient,
    guest_headers: dict[str, str],
    db_session: Session,
) -> None:
    # Senha fraca e e-mail inválido no upgrade -> 422 sem ecoar a senha na resposta
    weak = client.post(
        "/v1/auth/upgrade",
        headers=guest_headers,
        json={"email": "not-an-email", "password": "123"},
    )
    assert weak.status_code == 422
    assert "123" not in str(weak.json())

    # Hashing compatível com legado e proteção contra hashes inválidos
    assert verify_password("SenhaForte123", hash_password("SenhaForte123")) is True
    assert verify_password("errada", hash_password("SenhaForte123")) is False
    assert verify_password("qualquer", "malformed-hash") is False

    # SQLi na busca não quebra nem retorna erro 500
    sqli = client.get(
        "/v1/search",
        params={"lat": -23.5632, "lng": -46.6542, "q": "' OR 1=1; DROP TABLE users; --"},
    )
    assert sqli.status_code == 200

    # Coordenadas NaN/fora de faixa não causam 500 em nenhuma rota
    rest = db_session.scalars(select(CanonicalRestaurant)).first()
    assert rest is not None
    assert (
        client.get(
            f"/v1/restaurants/{rest.id}",
            params={"lat": "nan", "lng": -46.6542},
        ).status_code
        == 422
    )
    assert (
        client.post(
            "/v1/cart/compare",
            json={
                "canonical_restaurant_id": rest.id,
                "latitude": 999.0,
                "longitude": -46.6542,
                "items": [{"canonical_item_id": "item-1", "quantity": 1}],
            },
        ).status_code
        == 422
    )
    assert math.isfinite(rest.latitude)

    # Payload oversized (> 1 MiB) -> 413
    oversized = client.post(
        "/v1/addresses/resolve",
        content=b'{"query":"' + (b"a" * 1_100_000) + b'"}',
        headers={"Content-Type": "application/json"},
    )
    assert oversized.status_code == 413
    assert oversized.json()["error"]["code"] == "PAYLOAD_TOO_LARGE"

    # Alerta com item de outro restaurante deve retornar 404 (integridade referencial)
    restaurants = db_session.scalars(select(CanonicalRestaurant)).all()
    assert len(restaurants) >= 2
    other_item = db_session.scalars(
        select(CanonicalMenuItem).where(CanonicalMenuItem.canonical_restaurant_id == restaurants[1].id)
    ).first()
    assert other_item is not None
    bad_alert = client.post(
        "/v1/alerts",
        headers=guest_headers,
        json={
            "canonical_restaurant_id": restaurants[0].id,
            "canonical_menu_item_id": other_item.id,
            "alert_type": "price_drop",
            "target_value_cents": 2000,
        },
    )
    assert bad_alert.status_code == 404


def test_rate_limit_blocks_auth_brute_force_while_health_stays_up(client: TestClient) -> None:
    limit = get_settings().rate_limit_auth_per_minute
    for _ in range(limit):
        res = client.post(
            "/v1/auth/login",
            json={"email": "nobody@comparafood.com.br", "password": "wrongpassword"},
        )
        assert res.status_code == 401

    blocked = client.post(
        "/v1/auth/login",
        json={"email": "nobody@comparafood.com.br", "password": "wrongpassword"},
    )
    assert blocked.status_code == 429
    assert "Retry-After" in blocked.headers
    assert blocked.json()["error"]["code"] == "RATE_LIMIT_EXCEEDED"

    # Healthcheck nunca é bloqueado pelo rate limiter
    assert client.get("/health/live").status_code == 200


@pytest.mark.asyncio
async def test_connector_registry_circuit_breaker_degrades_gracefully(db_session: Session) -> None:
    class _FailingConnector(DeliveryPlatformConnector):
        platform = "keeta"

        async def quote_delivery(self, listing: PlatformListing, distance_km: float) -> PlatformQuoteResult:
            raise TimeoutError("Conector externo indisponível")

        def build_deep_link(
            self,
            listing: PlatformListing,
            clickout_id: str | None = None,
        ) -> tuple[str, str]:
            return listing.deep_link_url, listing.web_fallback_url

        async def health_check(self) -> bool:
            return False

    registry = ConnectorRegistry(timeout_seconds=1.0, failure_threshold=2, recovery_seconds=30.0)
    registry._connectors["keeta"] = _FailingConnector()

    rest = db_session.scalars(select(CanonicalRestaurant)).first()
    assert rest is not None

    # 2 falhas consecutivas abrem o circuit breaker para 'keeta', mantendo iFood e 99 Food ativos
    for _ in range(2):
        quotes, degraded = await registry.quote_listings(rest.listings, 1.2)
        assert "keeta" in degraded
        assert "ifood" in quotes
        assert "99food" in quotes

    assert registry._is_circuit_open("keeta") is True
