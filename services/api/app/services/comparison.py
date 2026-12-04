"""Serviço de busca unificada e comparação lado a lado entre plataformas."""

from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.connectors.registry import ConnectorRegistry
from app.models.entities import CanonicalMenuItem, CanonicalRestaurant, PlatformListing
from app.schemas.search import (
    CanonicalMenuItemDTO,
    ItemPlatformPriceDTO,
    PlatformSummaryDTO,
    RestaurantComparisonCardDTO,
    RestaurantDetailResponse,
    SearchResponse,
)
from app.services.geo import haversine_km, normalize_text


def _effective_price(price_cents: int, promo_price_cents: int | None) -> int:
    return promo_price_cents if promo_price_cents is not None else price_cents


async def search_restaurants(
    db: Session,
    registry: ConnectorRegistry,
    lat: float,
    lng: float,
    query: str | None = None,
    cuisine: str | None = None,
    sort: str = "best_price",
    radius_km: float = 12.0,
    limit: int = 20,
) -> SearchResponse:
    """Busca restaurantes próximos em SP e compara condições entre iFood, 99 Food e Keeta."""
    stmt = (
        select(CanonicalRestaurant)
        .where(CanonicalRestaurant.is_active.is_(True))
        .options(
            selectinload(CanonicalRestaurant.listings),
            selectinload(CanonicalRestaurant.menu_items).selectinload(CanonicalMenuItem.platform_items),
        )
    )
    restaurants = db.scalars(stmt).all()

    norm_query = normalize_text(query) if query else ""
    norm_cuisine = normalize_text(cuisine) if cuisine else ""

    cards: list[RestaurantComparisonCardDTO] = []
    degraded_all: set[str] = set()

    for rest in restaurants:
        dist = haversine_km(lat, lng, rest.latitude, rest.longitude)
        if dist > radius_km:
            continue

        cuisines = [c.strip() for c in rest.cuisine_tags.split(",") if c.strip()]
        if norm_cuisine and not any(norm_cuisine in normalize_text(c) for c in cuisines):
            continue

        # Determina item de referência caso usuário tenha buscado um prato específico
        matched_item: CanonicalMenuItem | None = None
        if norm_query:
            name_match = norm_query in normalize_text(rest.name)
            cuisine_match = norm_query in normalize_text(rest.cuisine_tags)
            neighborhood_match = norm_query in normalize_text(rest.neighborhood)
            for item in rest.menu_items:
                if norm_query in normalize_text(item.name) or norm_query in normalize_text(item.category):
                    matched_item = item
                    break
            if not (name_match or cuisine_match or neighborhood_match or matched_item):
                continue
        elif rest.menu_items:
            matched_item = rest.menu_items[0]

        quotes, degraded = await registry.quote_listings(rest.listings, dist)
        degraded_all.update(degraded)

        summaries: list[PlatformSummaryDTO] = []
        for listing in rest.listings:
            quote = quotes.get(listing.platform)
            if quote is None:
                continue

            ref_total: int | None = None
            if matched_item is not None:
                platform_item = next(
                    (
                        pi
                        for pi in matched_item.platform_items
                        if pi.platform_listing_id == listing.id and pi.is_available
                    ),
                    None,
                )
                if platform_item is not None:
                    item_price = _effective_price(platform_item.price_cents, platform_item.promo_price_cents)
                    delivery = (
                        0
                        if quote.free_delivery_over_cents is not None
                        and item_price >= quote.free_delivery_over_cents
                        else quote.delivery_fee_cents
                    )
                    ref_total = item_price + delivery + quote.service_fee_cents

            summaries.append(
                PlatformSummaryDTO(
                    platform=listing.platform,  # type: ignore[arg-type]
                    display_name=listing.display_name,
                    is_open=quote.is_open,
                    delivery_fee_cents=quote.delivery_fee_cents,
                    service_fee_cents=quote.service_fee_cents,
                    min_order_cents=quote.min_order_cents,
                    free_delivery_over_cents=quote.free_delivery_over_cents,
                    eta_min_minutes=quote.eta_min_minutes,
                    eta_max_minutes=quote.eta_max_minutes,
                    estimated_reference_total_cents=ref_total,
                    deep_link_url=quote.deep_link_url,
                    web_fallback_url=quote.web_fallback_url,
                    last_synced_at=listing.last_synced_at,
                )
            )

        if not summaries:
            continue

        if sort == "free_delivery" and not any(s.delivery_fee_cents == 0 for s in summaries):
            continue

        open_summaries = [s for s in summaries if s.is_open]
        candidates_price = [
            s for s in open_summaries if s.estimated_reference_total_cents is not None
        ] or open_summaries
        cheapest = (
            min(
                candidates_price,
                key=lambda s: (
                    s.estimated_reference_total_cents
                    if s.estimated_reference_total_cents is not None
                    else (s.delivery_fee_cents + s.service_fee_cents)
                ),
            ).platform
            if candidates_price
            else None
        )
        fastest = min(open_summaries, key=lambda s: s.eta_min_minutes).platform if open_summaries else None

        cards.append(
            RestaurantComparisonCardDTO(
                canonical_id=rest.id,
                name=rest.name,
                cuisine_tags=cuisines,
                neighborhood=rest.neighborhood,
                address_line=rest.address_line,
                distance_km=round(dist, 2),
                avg_rating=rest.avg_rating,
                image_url=rest.image_url,
                is_sponsored=rest.is_sponsored,
                cheapest_platform=cheapest,
                fastest_platform=fastest,
                platforms=sorted(summaries, key=lambda s: s.estimated_reference_total_cents or 999_999),
            )
        )

    def _sort_key(card: RestaurantComparisonCardDTO):
        sponsored_boost = 0 if card.is_sponsored else 1
        if sort == "fastest":
            min_eta = min((p.eta_min_minutes for p in card.platforms), default=999)
            return (sponsored_boost, min_eta, card.distance_km)
        if sort == "rating":
            return (sponsored_boost, -card.avg_rating, card.distance_km)
        min_total = min(
            (
                p.estimated_reference_total_cents
                if p.estimated_reference_total_cents is not None
                else (p.delivery_fee_cents + p.service_fee_cents)
                for p in card.platforms
            ),
            default=999_999,
        )
        return (sponsored_boost, min_total, card.distance_km)

    cards.sort(key=_sort_key)
    limited = cards[:limit]
    return SearchResponse(
        query=query,
        total=len(cards),
        restaurants=limited,
        degraded_platforms=sorted(degraded_all),  # type: ignore[arg-type]
    )


async def get_restaurant_detail(
    db: Session,
    registry: ConnectorRegistry,
    canonical_id: str,
    lat: float,
    lng: float,
) -> RestaurantDetailResponse | None:
    """Retorna detalhe do restaurante com comparação item a item nas 3 plataformas."""
    stmt = (
        select(CanonicalRestaurant)
        .where(CanonicalRestaurant.id == canonical_id, CanonicalRestaurant.is_active.is_(True))
        .options(
            selectinload(CanonicalRestaurant.listings),
            selectinload(CanonicalRestaurant.menu_items).selectinload(CanonicalMenuItem.platform_items),
        )
    )
    rest = db.scalar(stmt)
    if rest is None:
        return None

    dist = haversine_km(lat, lng, rest.latitude, rest.longitude)
    quotes, _ = await registry.quote_listings(rest.listings, dist)

    listing_by_id: dict[str, PlatformListing] = {listing.id: listing for listing in rest.listings}
    summaries: list[PlatformSummaryDTO] = []
    for listing in rest.listings:
        quote = quotes.get(listing.platform)
        if quote is None:
            continue
        summaries.append(
            PlatformSummaryDTO(
                platform=listing.platform,  # type: ignore[arg-type]
                display_name=listing.display_name,
                is_open=quote.is_open,
                delivery_fee_cents=quote.delivery_fee_cents,
                service_fee_cents=quote.service_fee_cents,
                min_order_cents=quote.min_order_cents,
                free_delivery_over_cents=quote.free_delivery_over_cents,
                eta_min_minutes=quote.eta_min_minutes,
                eta_max_minutes=quote.eta_max_minutes,
                deep_link_url=quote.deep_link_url,
                web_fallback_url=quote.web_fallback_url,
                last_synced_at=listing.last_synced_at,
            )
        )

    menu_dtos: list[CanonicalMenuItemDTO] = []
    for item in rest.menu_items:
        prices: list[ItemPlatformPriceDTO] = []
        for pi in item.platform_items:
            listing = listing_by_id.get(pi.platform_listing_id)
            if listing is None:
                continue
            eff = _effective_price(pi.price_cents, pi.promo_price_cents)
            prices.append(
                ItemPlatformPriceDTO(
                    platform=listing.platform,  # type: ignore[arg-type]
                    price_cents=pi.price_cents,
                    promo_price_cents=pi.promo_price_cents,
                    effective_price_cents=eff,
                    is_available=pi.is_available,
                    last_synced_at=pi.last_synced_at,
                )
            )
        available_prices = [p for p in prices if p.is_available]
        best = min(available_prices, key=lambda p: p.effective_price_cents) if available_prices else None
        menu_dtos.append(
            CanonicalMenuItemDTO(
                canonical_item_id=item.id,
                name=item.name,
                description=item.description,
                category=item.category,
                image_url=item.image_url,
                best_platform=best.platform if best else None,
                best_price_cents=best.effective_price_cents if best else None,
                prices=sorted(prices, key=lambda p: p.effective_price_cents),
            )
        )

    cuisines = [c.strip() for c in rest.cuisine_tags.split(",") if c.strip()]
    return RestaurantDetailResponse(
        canonical_id=rest.id,
        name=rest.name,
        cuisine_tags=cuisines,
        neighborhood=rest.neighborhood,
        address_line=rest.address_line,
        distance_km=round(dist, 2),
        avg_rating=rest.avg_rating,
        image_url=rest.image_url,
        is_sponsored=rest.is_sponsored,
        platforms=summaries,
        menu_items=menu_dtos,
    )
