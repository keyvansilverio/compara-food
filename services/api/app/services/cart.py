"""Simulador de carrinho completo entre iFood, 99 Food e Keeta."""

from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.connectors.registry import ConnectorRegistry
from app.models.entities import CanonicalMenuItem, CanonicalRestaurant
from app.schemas.cart import CartCompareRequest, CartCompareResponse, CartPlatformBreakdownDTO
from app.services.geo import haversine_km


async def compare_cart(
    db: Session,
    registry: ConnectorRegistry,
    payload: CartCompareRequest,
) -> CartCompareResponse | None:
    """Calcula o custo total de múltiplos itens em cada plataforma e aponta a melhor economia."""
    stmt = (
        select(CanonicalRestaurant)
        .where(
            CanonicalRestaurant.id == payload.canonical_restaurant_id, CanonicalRestaurant.is_active.is_(True)
        )
        .options(
            selectinload(CanonicalRestaurant.listings),
            selectinload(CanonicalRestaurant.menu_items).selectinload(CanonicalMenuItem.platform_items),
        )
    )
    rest = db.scalar(stmt)
    if rest is None:
        return None

    menu_by_id: dict[str, CanonicalMenuItem] = {item.id: item for item in rest.menu_items}
    dist = haversine_km(payload.latitude, payload.longitude, rest.latitude, rest.longitude)
    quotes, _ = await registry.quote_listings(rest.listings, dist)

    breakdowns: list[CartPlatformBreakdownDTO] = []
    for listing in rest.listings:
        quote = quotes.get(listing.platform)
        if quote is None:
            continue

        subtotal = 0
        missing_names: list[str] = []

        for cart_item in payload.items:
            canonical_item = menu_by_id.get(cart_item.canonical_item_id)
            if canonical_item is None:
                missing_names.append(cart_item.canonical_item_id)
                continue

            pi = next(
                (
                    p
                    for p in canonical_item.platform_items
                    if p.platform_listing_id == listing.id and p.is_available
                ),
                None,
            )
            if pi is None:
                missing_names.append(canonical_item.name)
                continue

            unit_price = pi.promo_price_cents if pi.promo_price_cents is not None else pi.price_cents
            subtotal += unit_price * cart_item.quantity

        all_items_available = len(missing_names) == 0
        free_applied = (
            quote.free_delivery_over_cents is not None
            and subtotal >= quote.free_delivery_over_cents
            and subtotal > 0
        )
        delivery_fee = 0 if free_applied else quote.delivery_fee_cents
        total = subtotal + delivery_fee + quote.service_fee_cents if subtotal > 0 else 0

        breakdowns.append(
            CartPlatformBreakdownDTO(
                platform=listing.platform,  # type: ignore[arg-type]
                is_available=quote.is_open,
                all_items_available=all_items_available,
                missing_item_names=missing_names,
                subtotal_cents=subtotal,
                delivery_fee_cents=delivery_fee,
                service_fee_cents=quote.service_fee_cents,
                free_delivery_applied=free_applied,
                total_cents=total,
                min_order_cents=quote.min_order_cents,
                meets_min_order=subtotal >= quote.min_order_cents if subtotal > 0 else False,
                eta_min_minutes=quote.eta_min_minutes,
                eta_max_minutes=quote.eta_max_minutes,
                deep_link_url=quote.deep_link_url,
                web_fallback_url=quote.web_fallback_url,
            )
        )

    complete_options = [b for b in breakdowns if b.is_available and b.all_items_available]
    eligible = complete_options or [b for b in breakdowns if b.is_available and b.total_cents > 0]

    best_platform = None
    potential_savings = 0
    if eligible:
        cheapest = min(eligible, key=lambda b: b.total_cents)
        cheapest.is_cheapest = True
        best_platform = cheapest.platform

        fastest = min(eligible, key=lambda b: b.eta_min_minutes)
        fastest.is_fastest = True

        if len(eligible) >= 2:
            highest_total = max(b.total_cents for b in eligible)
            potential_savings = max(0, highest_total - cheapest.total_cents)

    breakdowns.sort(key=lambda b: (not b.all_items_available, b.total_cents))
    return CartCompareResponse(
        canonical_restaurant_id=rest.id,
        restaurant_name=rest.name,
        best_platform=best_platform,
        potential_savings_cents=potential_savings,
        platforms=breakdowns,
    )
