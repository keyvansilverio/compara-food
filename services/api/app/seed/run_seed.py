"""Executor idempotente do seed realista de São Paulo."""

import logging

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.database import Base, SessionLocal, engine
from app.models.entities import (
    CanonicalMenuItem,
    CanonicalRestaurant,
    PlatformListing,
    PlatformMenuItem,
)
from app.seed.sp_catalog import SP_SEED_RESTAURANTS

logger = logging.getLogger(__name__)


def seed_database(db: Session) -> int:
    """Popula restaurantes e cardápios de SP se ainda não existirem. Retorna quantidade criada."""
    created_count = 0
    for rest_data in SP_SEED_RESTAURANTS:
        existing = db.scalar(select(CanonicalRestaurant).where(CanonicalRestaurant.slug == rest_data.slug))
        if existing is not None:
            continue

        restaurant = CanonicalRestaurant(
            name=rest_data.name,
            slug=rest_data.slug,
            cuisine_tags=rest_data.cuisine_tags,
            neighborhood=rest_data.neighborhood,
            address_line=rest_data.address_line,
            latitude=rest_data.latitude,
            longitude=rest_data.longitude,
            avg_rating=rest_data.avg_rating,
            is_sponsored=rest_data.is_sponsored,
            sponsor_priority=rest_data.sponsor_priority,
            is_active=True,
        )
        db.add(restaurant)
        db.flush()

        listings_cfg = {
            "ifood": {
                "fee": rest_data.ifood_fee_cents,
                "service": rest_data.ifood_service_cents,
                "min_order": rest_data.ifood_min_order_cents,
                "eta_min": 28,
                "eta_max": 42,
                "deep": f"ifood://restaurant/{rest_data.slug}",
                "web": f"https://www.ifood.com.br/delivery/sao-paulo-sp/{rest_data.slug}",
            },
            "99food": {
                "fee": rest_data.ninety_nine_fee_cents,
                "service": rest_data.ninety_nine_service_cents,
                "min_order": rest_data.ninety_nine_min_order_cents,
                "eta_min": 25,
                "eta_max": 38,
                "deep": f"ninety9food://store/{rest_data.slug}",
                "web": f"https://99app.com/99food/sao-paulo/{rest_data.slug}",
            },
            "keeta": {
                "fee": rest_data.keeta_fee_cents,
                "service": rest_data.keeta_service_cents,
                "min_order": rest_data.keeta_min_order_cents,
                "eta_min": 22,
                "eta_max": 34,
                "deep": f"keeta://restaurant/{rest_data.slug}",
                "web": f"https://www.mykeeta.com/br/sao-paulo/{rest_data.slug}",
            },
        }

        listings: dict[str, PlatformListing] = {}
        for platform_name, cfg in listings_cfg.items():
            listing = PlatformListing(
                canonical_restaurant_id=restaurant.id,
                platform=platform_name,
                external_store_id=f"{platform_name}_{rest_data.slug}",
                display_name=rest_data.name,
                match_confidence=0.98,
                base_delivery_fee_cents=cfg["fee"],
                service_fee_cents=cfg["service"],
                min_order_cents=cfg["min_order"],
                free_delivery_over_cents=rest_data.free_delivery_over_cents,
                eta_min_minutes=cfg["eta_min"],
                eta_max_minutes=cfg["eta_max"],
                deep_link_url=cfg["deep"],
                web_fallback_url=cfg["web"],
                is_open=True,
            )
            db.add(listing)
            db.flush()
            listings[platform_name] = listing

        for idx, item_data in enumerate(rest_data.items, start=1):
            canonical_item = CanonicalMenuItem(
                canonical_restaurant_id=restaurant.id,
                name=item_data.name,
                description=item_data.description,
                category=item_data.category,
            )
            db.add(canonical_item)
            db.flush()

            platform_prices = {
                "ifood": (item_data.ifood_price_cents, item_data.ifood_promo_cents, True),
                "99food": (item_data.ninety_nine_price_cents, None, True),
                "keeta": (
                    item_data.keeta_price_cents,
                    item_data.keeta_promo_cents,
                    item_data.keeta_available,
                ),
            }
            for platform_name, (price, promo, available) in platform_prices.items():
                db.add(
                    PlatformMenuItem(
                        platform_listing_id=listings[platform_name].id,
                        canonical_menu_item_id=canonical_item.id,
                        external_item_id=f"{platform_name}_{rest_data.slug}_item_{idx}",
                        price_cents=price,
                        promo_price_cents=promo,
                        is_available=available,
                        match_confidence=0.97,
                    )
                )

        created_count += 1

    db.commit()
    return created_count


def main() -> None:
    Base.metadata.create_all(bind=engine)
    with SessionLocal() as db:
        count = seed_database(db)
    logger.info("Seed finalizado. Restaurantes inseridos: %s", count)


if __name__ == "__main__":
    main()
