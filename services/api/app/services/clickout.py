"""Serviço de geração de deep links e registro de clickout."""

import uuid

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.connectors.registry import ConnectorRegistry
from app.models.entities import ClickoutEvent, PlatformListing
from app.schemas.engagement import ClickoutRequest, ClickoutResponse


def register_clickout(
    db: Session,
    registry: ConnectorRegistry,
    owner_type: str,
    owner_id: str,
    payload: ClickoutRequest,
) -> ClickoutResponse | None:
    """Registra o redirecionamento para o app de destino com tracking de afiliado."""
    stmt = select(PlatformListing).where(
        PlatformListing.canonical_restaurant_id == payload.canonical_restaurant_id,
        PlatformListing.platform == payload.platform,
    )
    listing = db.scalar(stmt)
    if listing is None:
        return None

    clickout_id = str(uuid.uuid4())
    connector = registry.get(payload.platform)
    deep_link, web_fallback = connector.build_deep_link(listing, clickout_id=clickout_id)

    event = ClickoutEvent(
        id=clickout_id,
        owner_type=owner_type,
        owner_id=owner_id,
        canonical_restaurant_id=payload.canonical_restaurant_id,
        platform=payload.platform,
        estimated_total_cents=payload.estimated_total_cents,
        target_url=deep_link,
    )
    db.add(event)
    db.commit()

    return ClickoutResponse(
        clickout_id=clickout_id,
        platform=payload.platform,
        deep_link_url=deep_link,
        web_fallback_url=web_fallback,
    )
