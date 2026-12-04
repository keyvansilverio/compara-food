"""Schemas de busca unificada e comparação de restaurantes/cardápios."""

from datetime import datetime
from typing import Literal

from pydantic import BaseModel

PlatformName = Literal["ifood", "99food", "keeta"]


class PlatformSummaryDTO(BaseModel):
    platform: PlatformName
    display_name: str
    is_open: bool
    delivery_fee_cents: int
    service_fee_cents: int
    min_order_cents: int
    free_delivery_over_cents: int | None = None
    eta_min_minutes: int
    eta_max_minutes: int
    estimated_reference_total_cents: int | None = None
    deep_link_url: str
    web_fallback_url: str
    last_synced_at: datetime


class RestaurantComparisonCardDTO(BaseModel):
    canonical_id: str
    name: str
    cuisine_tags: list[str]
    neighborhood: str
    address_line: str
    distance_km: float
    avg_rating: float
    image_url: str | None = None
    is_sponsored: bool = False
    cheapest_platform: PlatformName | None = None
    fastest_platform: PlatformName | None = None
    platforms: list[PlatformSummaryDTO]


class SearchResponse(BaseModel):
    query: str | None = None
    total: int
    restaurants: list[RestaurantComparisonCardDTO]
    degraded_platforms: list[PlatformName] = []


class ItemPlatformPriceDTO(BaseModel):
    platform: PlatformName
    price_cents: int
    promo_price_cents: int | None = None
    effective_price_cents: int
    is_available: bool
    last_synced_at: datetime


class CanonicalMenuItemDTO(BaseModel):
    canonical_item_id: str
    name: str
    description: str
    category: str
    image_url: str | None = None
    best_platform: PlatformName | None = None
    best_price_cents: int | None = None
    prices: list[ItemPlatformPriceDTO]


class RestaurantDetailResponse(BaseModel):
    canonical_id: str
    name: str
    cuisine_tags: list[str]
    neighborhood: str
    address_line: str
    distance_km: float
    avg_rating: float
    image_url: str | None = None
    is_sponsored: bool = False
    platforms: list[PlatformSummaryDTO]
    menu_items: list[CanonicalMenuItemDTO]
