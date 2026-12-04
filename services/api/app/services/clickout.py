"""Serviço de geração de deep links e registro de clickout com validação allowlist."""

import uuid

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.connectors.registry import ConnectorRegistry
from app.core.url_validation import validate_deep_link_url, validate_web_fallback_url
from app.models.entities import ClickoutEvent, PlatformListing
from app.schemas.engagement import ClickoutRequest, ClickoutResponse


def register_clickout(
    db: Session,
    registry: ConnectorRegistry,
    owner_type: str,
    owner_id: str,
    payload: ClickoutRequest,
) -> ClickoutResponse | None:
    """Registra o redirecionamento validando esquema/host antes de persistir."""
    stmt = select(PlatformListing).where(
        PlatformListing.canonical_restaurant_id == payload.canonical_restaurant_id,
        PlatformListing.platform == payload.platform,
    )
    listing = db.scalar(stmt)
    if listing is None:
        return None

    clickout_id = str(uuid.uuid4())
    connector = registry.get(payload.platform)
    raw_deep_link, raw_web_fallback = connector.build_deep_link(listing, clickout_id=clickout_id)

    # Defesa em profundidade contra open redirect / URI injection
    deep_link = validate_deep_link_url(payload.platform, raw_deep_link)
    web_fallback = validate_web_fallback_url(payload.platform, raw_web_fallback)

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
