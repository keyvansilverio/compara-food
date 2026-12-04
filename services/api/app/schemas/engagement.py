"""Schemas de clickout (deep link), favoritos, histórico e alertas."""

from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field

from app.schemas.search import PlatformName


class ClickoutRequest(BaseModel):
    canonical_restaurant_id: str = Field(min_length=1, max_length=64)
    platform: PlatformName
    estimated_total_cents: int = Field(default=0, ge=0, le=100_000_000)


class ClickoutResponse(BaseModel):
    clickout_id: str
    platform: PlatformName
    deep_link_url: str
    web_fallback_url: str


class FavoriteCreateRequest(BaseModel):
    canonical_restaurant_id: str = Field(min_length=1, max_length=64)


class FavoriteItemDTO(BaseModel):
    id: str
    canonical_restaurant_id: str
    restaurant_name: str
    neighborhood: str
    avg_rating: float
    created_at: datetime


class SearchHistoryDTO(BaseModel):
    id: str
    query_text: str
    neighborhood: str | None = None
    created_at: datetime


class PriceAlertCreateRequest(BaseModel):
    canonical_restaurant_id: str = Field(min_length=1, max_length=64)
    canonical_menu_item_id: str | None = Field(default=None, min_length=1, max_length=64)
    alert_type: Literal["price_drop", "free_delivery"]
    target_value_cents: int = Field(default=0, ge=0, le=100_000_000)


class PriceAlertUpdateRequest(BaseModel):
    is_active: bool | None = None
    target_value_cents: int | None = Field(default=None, ge=0, le=100_000_000)


class PriceAlertDTO(BaseModel):
    id: str
    canonical_restaurant_id: str
    restaurant_name: str
    canonical_menu_item_id: str | None = None
    alert_type: str
    target_value_cents: int
    is_active: bool
    last_triggered_at: datetime | None = None
    created_at: datetime
