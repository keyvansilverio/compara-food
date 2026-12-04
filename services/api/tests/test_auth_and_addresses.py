"""Testes de sessão guest-first, upgrade de conta e endereços em São Paulo."""

from fastapi.testclient import TestClient


def test_guest_session_resolve_sp_address_and_upgrade(client: TestClient) -> None:
    guest_res = client.post(
        "/v1/auth/guest",
        json={"device_fingerprint": "iphone-sp-999", "platform": "ios"},
    )
    assert guest_res.status_code == 200
    guest_data = guest_res.json()
    assert guest_data["is_guest"] is True
    headers = {"Authorization": f"Bearer {guest_data['access_token']}"}

    # Resolve CEP de Pinheiros
    addr_res = client.post(
        "/v1/addresses/resolve",
        headers=headers,
        json={"cep": "05422-001", "number": "640", "label": "Trabalho"},
    )
    assert addr_res.status_code == 200
    addr = addr_res.json()
    assert addr["neighborhood"] == "Pinheiros"
    assert addr["city"] == "São Paulo"
    assert addr["id"] is not None

    # Faz upgrade da sessão guest para conta definitiva e verifica migração do endereço
    up_res = client.post(
        "/v1/auth/upgrade",
        headers=headers,
        json={"email": "paulista@comparafood.com.br", "password": "segredo123", "name": "Ana"},
    )
    assert up_res.status_code == 201
    user_data = up_res.json()
    assert user_data["is_guest"] is False

    user_headers = {"Authorization": f"Bearer {user_data['access_token']}"}
    saved = client.get("/v1/addresses", headers=user_headers)
    assert saved.status_code == 200
    assert len(saved.json()) == 1
    assert saved.json()[0]["neighborhood"] == "Pinheiros"

    # Login com a conta criada vinculando novo dispositivo e atualizando push token
    login_res = client.post(
        "/v1/auth/login",
        json={
            "email": "paulista@comparafood.com.br",
            "password": "segredo123",
            "device_fingerprint": "android-sp-second-device",
        },
    )
    assert login_res.status_code == 200
    assert login_res.json()["owner_id"] == user_data["owner_id"]

    push_res = client.post(
        "/v1/auth/push-token",
        headers=user_headers,
        json={
            "push_token": "fcm-valid-token-123456",
            "device_fingerprint": "android-sp-second-device",
            "platform": "android",
        },
    )
    assert push_res.status_code == 200
    assert push_res.json()["status"] == "ok"

    # Exclusão de conta / dados (LGPD)
    del_res = client.delete("/v1/auth/me", headers=user_headers)
    assert del_res.status_code == 204

    login_after_del = client.post(
        "/v1/auth/login",
        json={"email": "paulista@comparafood.com.br", "password": "segredo123"},
    )
    assert login_after_del.status_code == 401


def test_rejects_coordinates_outside_sao_paulo(client: TestClient) -> None:
    res = client.post(
        "/v1/addresses/resolve",
        json={"latitude": -22.9068, "longitude": -43.1729, "save": False},
    )
    assert res.status_code == 422
