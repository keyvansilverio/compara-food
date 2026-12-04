"""Testes dos probes de saúde da API."""

from fastapi.testclient import TestClient


def test_liveness_and_readiness(client: TestClient) -> None:
    live = client.get("/health/live")
    assert live.status_code == 200
    assert live.json() == {"status": "ok"}

    ready = client.get("/health/ready")
    assert ready.status_code == 200
    body = ready.json()
    assert body["status"] == "ready"
    assert body["database"] == "up"
    assert body["connectors"] == {"ifood": True, "99food": True, "keeta": True}
