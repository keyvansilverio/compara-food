"""Entidades SQLAlchemy 2.0 do comparador."""

import uuid
from datetime import UTC, datetime

from sqlalchemy import (
    Boolean,
    DateTime,
    Float,
    ForeignKey,
    Index,
    Integer,
    String,
    Text,
    UniqueConstraint,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.core.database import Base


def _utcnow() -> datetime:
    return datetime.now(UTC)


def _uuid() -> str:
    return str(uuid.uuid4())


class User(Base):
    """Conta opcional para sincronizar favoritos, alertas e endereços."""

    __tablename__ = "users"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid)
    email: Mapped[str] = mapped_column(String(255), unique=True, nullable=False, index=True)
    name: Mapped[str | None] = mapped_column(String(120))
    password_hash: Mapped[str] = mapped_column(String(255), nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)

    devices: Mapped[list["GuestDevice"]] = relationship(back_populates="user")


class GuestDevice(Base):
    """Sessão anônima baseada em dispositivo (guest-first)."""

    __tablename__ = "guest_devices"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid)
    device_fingerprint: Mapped[str] = mapped_column(String(128), unique=True, nullable=False, index=True)
    platform: Mapped[str] = mapped_column(String(16), default="android")  # android | ios
    push_token: Mapped[str | None] = mapped_column(String(255))
    user_id: Mapped[str | None] = mapped_column(ForeignKey("users.id", ondelete="SET NULL"))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)

    user: Mapped[User | None] = relationship(back_populates="devices")


class UserAddress(Base):
    """Endereços salvos em São Paulo (de guest ou usuário)."""

    __tablename__ = "user_addresses"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid)
    owner_type: Mapped[str] = mapped_column(String(16), nullable=False, index=True)  # guest | user
    owner_id: Mapped[str] = mapped_column(String(36), nullable=False, index=True)
    label: Mapped[str] = mapped_column(String(60), default="Meu endereço")
    cep: Mapped[str | None] = mapped_column(String(10))
    street: Mapped[str] = mapped_column(String(180), nullable=False)
    number: Mapped[str | None] = mapped_column(String(24))
    neighborhood: Mapped[str] = mapped_column(String(120), nullable=False)
    city: Mapped[str] = mapped_column(String(80), default="São Paulo")
    state: Mapped[str] = mapped_column(String(2), default="SP")
    latitude: Mapped[float] = mapped_column(Float, nullable=False)
    longitude: Mapped[float] = mapped_column(Float, nullable=False)
    is_default: Mapped[bool] = mapped_column(Boolean, default=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)


class CanonicalRestaurant(Base):
    """Restaurante unificado entre iFood, 99 Food e Keeta."""

    __tablename__ = "canonical_restaurants"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid)
    name: Mapped[str] = mapped_column(String(160), nullable=False, index=True)
    slug: Mapped[str] = mapped_column(String(180), unique=True, nullable=False)
    cuisine_tags: Mapped[str] = mapped_column(String(255), nullable=False)  # CSV normalizado
    neighborhood: Mapped[str] = mapped_column(String(120), nullable=False, index=True)
    address_line: Mapped[str] = mapped_column(String(200), nullable=False)
    latitude: Mapped[float] = mapped_column(Float, nullable=False)
    longitude: Mapped[float] = mapped_column(Float, nullable=False)
    avg_rating: Mapped[float] = mapped_column(Float, default=4.6)
    image_url: Mapped[str | None] = mapped_column(String(500))
    is_sponsored: Mapped[bool] = mapped_column(Boolean, default=False)
    sponsor_priority: Mapped[int] = mapped_column(Integer, default=0)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)

    listings: Mapped[list["PlatformListing"]] = relationship(
        back_populates="restaurant", cascade="all, delete-orphan"
    )
    menu_items: Mapped[list["CanonicalMenuItem"]] = relationship(
        back_populates="restaurant", cascade="all, delete-orphan"
    )


class PlatformListing(Base):
    """Presença e condições de entrega de uma loja em cada plataforma."""

    __tablename__ = "platform_listings"
    __table_args__ = (
        UniqueConstraint("platform", "external_store_id", name="uq_platform_external_store"),
        Index("ix_listing_restaurant_platform", "canonical_restaurant_id", "platform"),
    )

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid)
    canonical_restaurant_id: Mapped[str] = mapped_column(
        ForeignKey("canonical_restaurants.id", ondelete="CASCADE"), nullable=False
    )
    platform: Mapped[str] = mapped_column(String(16), nullable=False)  # ifood | 99food | keeta
    external_store_id: Mapped[str] = mapped_column(String(120), nullable=False)
    display_name: Mapped[str] = mapped_column(String(160), nullable=False)
    match_confidence: Mapped[float] = mapped_column(Float, default=1.0)

    base_delivery_fee_cents: Mapped[int] = mapped_column(Integer, default=0)
    service_fee_cents: Mapped[int] = mapped_column(Integer, default=0)
    min_order_cents: Mapped[int] = mapped_column(Integer, default=0)
    free_delivery_over_cents: Mapped[int | None] = mapped_column(Integer)
    eta_min_minutes: Mapped[int] = mapped_column(Integer, default=25)
    eta_max_minutes: Mapped[int] = mapped_column(Integer, default=40)

    deep_link_url: Mapped[str] = mapped_column(String(500), nullable=False)
    web_fallback_url: Mapped[str] = mapped_column(String(500), nullable=False)
    is_open: Mapped[bool] = mapped_column(Boolean, default=True)
    last_synced_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)

    restaurant: Mapped[CanonicalRestaurant] = relationship(back_populates="listings")
    items: Mapped[list["PlatformMenuItem"]] = relationship(
        back_populates="listing", cascade="all, delete-orphan"
    )


class CanonicalMenuItem(Base):
    """Prato/produto canônico do restaurante."""

    __tablename__ = "canonical_menu_items"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid)
    canonical_restaurant_id: Mapped[str] = mapped_column(
        ForeignKey("canonical_restaurants.id", ondelete="CASCADE"), nullable=False, index=True
    )
    name: Mapped[str] = mapped_column(String(160), nullable=False, index=True)
    description: Mapped[str] = mapped_column(Text, default="")
    category: Mapped[str] = mapped_column(String(80), nullable=False)
    image_url: Mapped[str | None] = mapped_column(String(500))

    restaurant: Mapped[CanonicalRestaurant] = relationship(back_populates="menu_items")
    platform_items: Mapped[list["PlatformMenuItem"]] = relationship(
        back_populates="canonical_item", cascade="all, delete-orphan"
    )


class PlatformMenuItem(Base):
    """Oferta do prato canônico em uma plataforma específica."""

    __tablename__ = "platform_menu_items"
    __table_args__ = (
        UniqueConstraint("platform_listing_id", "canonical_menu_item_id", name="uq_listing_canonical_item"),
    )

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid)
    platform_listing_id: Mapped[str] = mapped_column(
        ForeignKey("platform_listings.id", ondelete="CASCADE"), nullable=False
    )
    canonical_menu_item_id: Mapped[str] = mapped_column(
        ForeignKey("canonical_menu_items.id", ondelete="CASCADE"), nullable=False, index=True
    )
    external_item_id: Mapped[str] = mapped_column(String(120), nullable=False)
    price_cents: Mapped[int] = mapped_column(Integer, nullable=False)
    promo_price_cents: Mapped[int | None] = mapped_column(Integer)
    is_available: Mapped[bool] = mapped_column(Boolean, default=True)
    match_confidence: Mapped[float] = mapped_column(Float, default=1.0)
    last_synced_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)

    listing: Mapped[PlatformListing] = relationship(back_populates="items")
    canonical_item: Mapped[CanonicalMenuItem] = relationship(back_populates="platform_items")


class Favorite(Base):
    """Restaurante ou prato favoritado pelo usuário/dispositivo."""

    __tablename__ = "favorites"
    __table_args__ = (
        UniqueConstraint("owner_id", "canonical_restaurant_id", name="uq_owner_fav_restaurant"),
    )

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid)
    owner_type: Mapped[str] = mapped_column(String(16), nullable=False)
    owner_id: Mapped[str] = mapped_column(String(36), nullable=False, index=True)
    canonical_restaurant_id: Mapped[str] = mapped_column(
        ForeignKey("canonical_restaurants.id", ondelete="CASCADE"), nullable=False
    )
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)


class SearchHistory(Base):
    """Histórico recente de buscas do usuário/dispositivo."""

    __tablename__ = "search_history"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid)
    owner_type: Mapped[str] = mapped_column(String(16), nullable=False)
    owner_id: Mapped[str] = mapped_column(String(36), nullable=False, index=True)
    query_text: Mapped[str] = mapped_column(String(160), nullable=False)
    neighborhood: Mapped[str | None] = mapped_column(String(120))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)


class PriceAlert(Base):
    """Alertas de queda de preço ou frete grátis monitorados pelo worker."""

    __tablename__ = "price_alerts"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid)
    owner_type: Mapped[str] = mapped_column(String(16), nullable=False)
    owner_id: Mapped[str] = mapped_column(String(36), nullable=False, index=True)
    canonical_restaurant_id: Mapped[str] = mapped_column(
        ForeignKey("canonical_restaurants.id", ondelete="CASCADE"), nullable=False
    )
    canonical_menu_item_id: Mapped[str | None] = mapped_column(
        ForeignKey("canonical_menu_items.id", ondelete="CASCADE")
    )
    alert_type: Mapped[str] = mapped_column(String(32), nullable=False)  # price_drop | free_delivery
    target_value_cents: Mapped[int] = mapped_column(Integer, default=0)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)
    last_triggered_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)


class ClickoutEvent(Base):
    """Registro de redirecionamento via deep link (base para atribuição/afiliados)."""

    __tablename__ = "clickout_events"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid)
    owner_type: Mapped[str] = mapped_column(String(16), nullable=False)
    owner_id: Mapped[str] = mapped_column(String(36), nullable=False, index=True)
    canonical_restaurant_id: Mapped[str] = mapped_column(
        ForeignKey("canonical_restaurants.id", ondelete="CASCADE"), nullable=False
    )
    platform: Mapped[str] = mapped_column(String(16), nullable=False, index=True)
    estimated_total_cents: Mapped[int] = mapped_column(Integer, default=0)
    target_url: Mapped[str] = mapped_column(String(500), nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)
