"""Worker periódico de verificação de alertas de preço e frete grátis com push FCM."""

import logging
import time
from datetime import UTC, datetime, timedelta

from redis import Redis
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.database import SessionLocal
from app.core.logging import configure_logging
from app.models.entities import (
    CanonicalMenuItem,
    CanonicalRestaurant,
    GuestDevice,
    PlatformListing,
    PlatformMenuItem,
    PriceAlert,
)
from app.services.push import FCMClient, PushMessage

logger = logging.getLogger(__name__)

_PLATFORM_LABELS = {
    "ifood": "iFood",
    "99food": "99 Food",
    "keeta": "Keeta",
}


def _format_brl(cents: int) -> str:
    reais = cents / 100.0
    return f"R$ {reais:,.2f}".replace(",", "X").replace(".", ",").replace("X", ".")


def _resolve_target_devices(db: Session, owner_type: str, owner_id: str) -> list[GuestDevice]:
    if owner_type == "guest":
        stmt = select(GuestDevice).where(
            GuestDevice.id == owner_id,
            GuestDevice.push_token.is_not(None),
        )
    else:
        stmt = select(GuestDevice).where(
            GuestDevice.user_id == owner_id,
            GuestDevice.push_token.is_not(None),
        )
    return list(db.scalars(stmt).all())


def evaluate_alerts_once(db: Session, push_client: FCMClient | None = None) -> int:
    """Avalia alertas ativos, envia push FCM e retorna quantidade disparada."""
    settings = get_settings()
    now = datetime.now(UTC)
    cooldown = now - timedelta(hours=settings.alert_cooldown_hours)

    client = push_client or FCMClient(settings=settings)
    owns_client = push_client is None

    try:
        alerts = db.scalars(select(PriceAlert).where(PriceAlert.is_active.is_(True))).all()
        triggered = 0
        dirty_tokens = False

        for alert in alerts:
            if alert.last_triggered_at is not None:
                last_dt = alert.last_triggered_at
                if last_dt.tzinfo is None:
                    last_dt = last_dt.replace(tzinfo=UTC)
                if last_dt > cooldown:
                    continue

            restaurant = db.get(CanonicalRestaurant, alert.canonical_restaurant_id)
            if restaurant is None or not restaurant.is_active:
                continue

            matched_platform: str | None = None
            title = ""
            body = ""

            if alert.alert_type == "free_delivery":
                listings = db.scalars(
                    select(PlatformListing).where(
                        PlatformListing.canonical_restaurant_id == alert.canonical_restaurant_id,
                        PlatformListing.is_open.is_(True),
                        PlatformListing.base_delivery_fee_cents <= alert.target_value_cents,
                    )
                ).all()
                if listings:
                    best_listing = min(listings, key=lambda lst: lst.base_delivery_fee_cents)
                    matched_platform = best_listing.platform
                    plat_label = _PLATFORM_LABELS.get(matched_platform, matched_platform)
                    title = f"Frete baixo em {restaurant.name}"
                    if best_listing.base_delivery_fee_cents == 0:
                        body = f"Frete grátis disponível no {plat_label}!"
                    else:
                        body = (
                            f"Entrega por {_format_brl(best_listing.base_delivery_fee_cents)} "
                            f"no {plat_label}!"
                        )
            elif alert.alert_type == "price_drop" and alert.canonical_menu_item_id:
                menu_item = db.get(CanonicalMenuItem, alert.canonical_menu_item_id)
                rows = db.execute(
                    select(PlatformMenuItem, PlatformListing)
                    .join(PlatformListing, PlatformMenuItem.platform_listing_id == PlatformListing.id)
                    .where(
                        PlatformMenuItem.canonical_menu_item_id == alert.canonical_menu_item_id,
                        PlatformMenuItem.is_available.is_(True),
                        PlatformListing.is_open.is_(True),
                    )
                ).all()
                best_eff: int | None = None
                for p_item, listing in rows:
                    eff = (
                        p_item.promo_price_cents
                        if p_item.promo_price_cents is not None
                        else p_item.price_cents
                    )
                    if eff <= alert.target_value_cents and (best_eff is None or eff < best_eff):
                        best_eff = eff
                        matched_platform = listing.platform
                if matched_platform is not None and best_eff is not None:
                    plat_label = _PLATFORM_LABELS.get(matched_platform, matched_platform)
                    item_name = menu_item.name if menu_item else "Prato monitorado"
                    title = f"Preço caiu em {restaurant.name}"
                    body = f"{item_name} por {_format_brl(best_eff)} no {plat_label}!"

            if matched_platform is None:
                continue

            devices = _resolve_target_devices(db, alert.owner_type, alert.owner_id)
            for device in devices:
                if not device.push_token:
                    continue
                result = client.send(
                    PushMessage(
                        token=device.push_token,
                        title=title,
                        body=body,
                        data={
                            "route": f"/restaurant/{alert.canonical_restaurant_id}",
                            "alert_id": alert.id,
                            "restaurant_id": alert.canonical_restaurant_id,
                            "platform": matched_platform,
                        },
                    )
                )
                if result.invalid_token:
                    device.push_token = None
                    dirty_tokens = True

            alert.last_triggered_at = now
            triggered += 1
            logger.info(
                "Alerta disparado: alert_id=%s owner=%s:%s platform=%s devices=%s",
                alert.id,
                alert.owner_type,
                alert.owner_id,
                matched_platform,
                len(devices),
            )

        if triggered or dirty_tokens:
            db.commit()
        return triggered
    finally:
        if owns_client:
            client.close()


def _record_heartbeat(redis_url: str, interval_seconds: int) -> None:
    try:
        with Redis.from_url(redis_url, socket_connect_timeout=2, socket_timeout=2) as r:
            r.setex(
                "compara_food:worker:heartbeat",
                max(interval_seconds * 2, 120),
                datetime.now(UTC).isoformat(),
            )
    except Exception:
        logger.debug("Redis indisponível para registrar heartbeat do worker", exc_info=True)


def main() -> None:
    settings = get_settings()
    configure_logging(settings.log_level)
    interval = max(settings.alert_poll_interval_seconds, 15)
    logger.info(
        "Worker de alertas iniciado (intervalo=%ss, fcm_enabled=%s)",
        interval,
        settings.fcm_enabled,
    )
    push_client = FCMClient(settings=settings)
    try:
        while True:
            try:
                with SessionLocal() as db:
                    count = evaluate_alerts_once(db, push_client=push_client)
                    logger.info("Ciclo de alertas concluído. Disparos=%s", count)
                _record_heartbeat(settings.redis_url, interval)
            except Exception:
                logger.exception("Erro ao avaliar alertas de preço")
            time.sleep(interval)
    finally:
        push_client.close()


if __name__ == "__main__":
    main()
