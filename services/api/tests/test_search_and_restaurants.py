"""Testes de busca unificada e detalhe comparativo de restaurante."""

from fastapi.testclient import TestClient


def test_search_dish_and_compare_platforms(client: TestClient, guest_headers: dict[str, str]) -> None:
    # Busca por 'Temaki' próximo à Avenida Paulista
    res = client.get(
        "/v1/search",
        headers=guest_headers,
        params={"lat": -23.5632, "lng": -46.6542, "q": "Temaki", "sort": "best_price"},
    )
    assert res.status_code == 200
    data = res.json()
    assert data["total"] >= 1
    card = data["restaurants"][0]
    assert card["name"] == "Sushi Paulista Express"
    assert len(card["platforms"]) == 3
    assert card["cheapest_platform"] == "keeta"

    # Detalhe do restaurante
    detail_res = client.get(
        f"/v1/restaurants/{card['canonical_id']}",
        params={"lat": -23.5632, "lng": -46.6542},
    )
    assert detail_res.status_code == 200
    detail = detail_res.json()
    assert len(detail["menu_items"]) == 3
    temaki = next(i for i in detail["menu_items"] if "Temaki" in i["name"])
    assert temaki["best_platform"] == "keeta"
    assert temaki["best_price_cents"] == 2990


def test_search_free_delivery_filter(client: TestClient) -> None:
    res = client.get(
        "/v1/search",
        params={"lat": -23.5882, "lng": -46.6358, "sort": "free_delivery"},
    )
    assert res.status_code == 200
    restaurants = res.json()["restaurants"]
    assert len(restaurants) >= 1
    for rest in restaurants:
        assert any(p["delivery_fee_cents"] == 0 for p in rest["platforms"])
