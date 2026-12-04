"""Testes de clickout (deep link), favoritos, histórico e worker de alertas."""

from fastapi.testclient import TestClient
from sqlalchemy.orm import Session

from app.worker.alerts_worker import evaluate_alerts_once


def test_clickout_favorites_history_and_alerts(
    client: TestClient,
    guest_headers: dict[str, str],
    db_session: Session,
) -> None:
    search = client.get(
        "/v1/search",
        headers=guest_headers,
        params={"lat": -23.5632, "lng": -46.6542, "q": "Pizza"},
    )
    assert search.status_code == 200
    rest_id = search.json()["restaurants"][0]["canonical_id"]

    # Histórico salvo automaticamente
    history = client.get("/v1/history", headers=guest_headers)
    assert history.status_code == 200
    assert history.json()[0]["query_text"] == "Pizza"

    # Favoritos
    fav_add = client.post(
        "/v1/favorites",
        headers=guest_headers,
        json={"canonical_restaurant_id": rest_id},
    )
    assert fav_add.status_code == 201
    favs = client.get("/v1/favorites", headers=guest_headers).json()
    assert len(favs) == 1

    # Clickout / Deep Link
    click = client.post(
        "/v1/clickout",
        headers=guest_headers,
        json={
            "canonical_restaurant_id": rest_id,
            "platform": "keeta",
            "estimated_total_cents": 6080,
        },
    )
    assert click.status_code == 200
    click_data = click.json()
    assert click_data["deep_link_url"].startswith("keeta://")
    assert "utm_source=comparafood" in click_data["deep_link_url"]
    assert click_data["web_fallback_url"].startswith("https://")

    # Alerta de frete grátis e execução do worker
    alert_res = client.post(
        "/v1/alerts",
        headers=guest_headers,
        json={
            "canonical_restaurant_id": rest_id,
            "alert_type": "free_delivery",
            "target_value_cents": 1000,
        },
    )
    assert alert_res.status_code == 201
    triggered = evaluate_alerts_once(db_session)
    assert triggered == 1

    alerts = client.get("/v1/alerts", headers=guest_headers).json()
    assert alerts[0]["last_triggered_at"] is not None

    # Pausa e reativa alerta via PATCH /v1/alerts/{id}
    alert_id = alerts[0]["id"]
    patch_res = client.patch(
        f"/v1/alerts/{alert_id}",
        headers=guest_headers,
        json={"is_active": False, "target_value_cents": 500},
    )
    assert patch_res.status_code == 200
    assert patch_res.json()["is_active"] is False
    assert patch_res.json()["target_value_cents"] == 500

    # Remoção de alerta e favorito
    assert client.delete(f"/v1/alerts/{alert_id}", headers=guest_headers).status_code == 204
    assert client.get("/v1/alerts", headers=guest_headers).json() == []

    assert client.delete(f"/v1/favorites/{rest_id}", headers=guest_headers).status_code == 204
    assert client.get("/v1/favorites", headers=guest_headers).json() == []
