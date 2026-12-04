"""Testes do simulador de carrinho multi-itens entre iFood, 99 Food e Keeta."""

from fastapi.testclient import TestClient


def test_cart_simulator_calculates_savings_and_missing_items(client: TestClient) -> None:
    # Busca Pinheiros Smash House
    search = client.get(
        "/v1/search",
        params={"lat": -23.5663, "lng": -46.6828, "q": "Pinheiros Smash"},
    )
    assert search.status_code == 200
    rest_id = search.json()["restaurants"][0]["canonical_id"]

    detail = client.get(
        f"/v1/restaurants/{rest_id}",
        params={"lat": -23.5663, "lng": -46.6828},
    ).json()
    combo = next(i for i in detail["menu_items"] if "Combo" in i["name"])
    burger = next(i for i in detail["menu_items"] if "Double Smash" in i["name"])
    milkshake = next(i for i in detail["menu_items"] if "Milkshake" in i["name"])

    # Cenário 1: itens disponíveis nas 3 plataformas (atingindo frete grátis >= R$75,00)
    compare_ok = client.post(
        "/v1/cart/compare",
        json={
            "canonical_restaurant_id": rest_id,
            "latitude": -23.5663,
            "longitude": -46.6828,
            "items": [
                {"canonical_item_id": combo["canonical_item_id"], "quantity": 1},
                {"canonical_item_id": burger["canonical_item_id"], "quantity": 1},
            ],
        },
    )
    assert compare_ok.status_code == 200
    cart_ok = compare_ok.json()
    assert cart_ok["best_platform"] == "keeta"
    assert cart_ok["potential_savings_cents"] > 0
    keeta_row = next(p for p in cart_ok["platforms"] if p["platform"] == "keeta")
    assert keeta_row["all_items_available"] is True
    assert keeta_row["is_cheapest"] is True

    # Cenário 2: inclui Milkshake (indisponível na Keeta) -> deve sinalizar item faltante
    compare_missing = client.post(
        "/v1/cart/compare",
        json={
            "canonical_restaurant_id": rest_id,
            "latitude": -23.5663,
            "longitude": -46.6828,
            "items": [
                {"canonical_item_id": burger["canonical_item_id"], "quantity": 1},
                {"canonical_item_id": milkshake["canonical_item_id"], "quantity": 1},
            ],
        },
    )
    assert compare_missing.status_code == 200
    cart_missing = compare_missing.json()
    keeta_missing = next(p for p in cart_missing["platforms"] if p["platform"] == "keeta")
    assert keeta_missing["all_items_available"] is False
    assert "Milkshake Ovomaltine 400ml" in keeta_missing["missing_item_names"]
    assert cart_missing["best_platform"] in {"99food", "ifood"}
