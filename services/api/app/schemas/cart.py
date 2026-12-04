"""Schemas do simulador de carrinho multi-itens entre as três plataformas."""

import math

from pydantic import BaseModel, Field, field_validator

from app.schemas.search import PlatformName


class CartItemInput(BaseModel):
    canonical_item_id: str = Field(min_length=1, max_length=64)
    quantity: int = Field(ge=1, le=50)


class CartCompareRequest(BaseModel):
    canonical_restaurant_id: str = Field(min_length=1, max_length=64)
    latitude: float = Field(ge=-90.0, le=90.0)
    longitude: float = Field(ge=-180.0, le=180.0)
    items: list[CartItemInput] = Field(min_length=1, max_length=40)

    @field_validator("latitude", "longitude")
    @classmethod
    def check_finite_coord(cls, v: float) -> float:
        if not math.isfinite(v):
            raise ValueError("Coordenada inválida.")
        return v


class CartPlatformBreakdownDTO(BaseModel):
    platform: PlatformName
    is_available: bool
    all_items_available: bool
    missing_item_names: list[str] = []
    subtotal_cents: int
    delivery_fee_cents: int
    service_fee_cents: int
    free_delivery_applied: bool
    total_cents: int
    min_order_cents: int
    meets_min_order: bool
    eta_min_minutes: int
    eta_max_minutes: int
    is_cheapest: bool = False
    is_fastest: bool = False
    deep_link_url: str
    web_fallback_url: str


class CartCompareResponse(BaseModel):
    canonical_restaurant_id: str
    restaurant_name: str
    best_platform: PlatformName | None = None
    potential_savings_cents: int = 0
    platforms: list[CartPlatformBreakdownDTO]
