"""Conectores simulados realistas para São Paulo (iFood, 99 Food, Keeta)."""

from urllib.parse import urlencode

from app.connectors.base import DeliveryPlatformConnector, PlatformQuoteResult
from app.core.url_validation import validate_deep_link_url, validate_web_fallback_url
from app.models.entities import PlatformListing


class SimulatedSPConnector(DeliveryPlatformConnector):
    """Adaptador simulado com cálculo realista de frete e ETA por distância em SP."""

    def __init__(self, platform: str) -> None:
        self.platform = platform

    async def quote_delivery(
        self,
        listing: PlatformListing,
        distance_km: float,
    ) -> PlatformQuoteResult:
        # Ajuste realista de frete e ETA conforme distância até o cliente em São Paulo
        extra_km = max(0.0, distance_km - 1.5)
        per_km_cents = {
            "ifood": 180,
            "99food": 140,
            "keeta": 120,
        }.get(self.platform, 150)

        delivery_fee = listing.base_delivery_fee_cents + int(round(extra_km * per_km_cents))
        eta_extra = int(round(extra_km * 3))

        deep_link, web_fallback = self.build_deep_link(listing)
        return PlatformQuoteResult(
            platform=self.platform,
            delivery_fee_cents=delivery_fee,
            service_fee_cents=listing.service_fee_cents,
            min_order_cents=listing.min_order_cents,
            free_delivery_over_cents=listing.free_delivery_over_cents,
            eta_min_minutes=listing.eta_min_minutes + eta_extra,
            eta_max_minutes=listing.eta_max_minutes + eta_extra,
            is_open=listing.is_open,
            deep_link_url=deep_link,
            web_fallback_url=web_fallback,
        )

    def build_deep_link(
        self,
        listing: PlatformListing,
        clickout_id: str | None = None,
    ) -> tuple[str, str]:
        safe_deep_base = validate_deep_link_url(self.platform, listing.deep_link_url)
        safe_web_base = validate_web_fallback_url(self.platform, listing.web_fallback_url)

        params = {
            "utm_source": "comparafood",
            "utm_medium": "aggregator",
            "utm_campaign": "sp_delivery",
        }
        if clickout_id:
            params["clickout_id"] = clickout_id
        qs = urlencode(params)
        sep_deep = "&" if "?" in safe_deep_base else "?"
        sep_web = "&" if "?" in safe_web_base else "?"
        return (
            validate_deep_link_url(self.platform, f"{safe_deep_base}{sep_deep}{qs}"),
            validate_web_fallback_url(self.platform, f"{safe_web_base}{sep_web}{qs}"),
        )

    async def health_check(self) -> bool:
        return True
