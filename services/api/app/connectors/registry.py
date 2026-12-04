"""Registro central de conectores com execução paralela e proteção de timeout."""

import asyncio
import logging
from functools import lru_cache

from app.connectors.base import DeliveryPlatformConnector, PlatformQuoteResult
from app.connectors.simulated import SimulatedSPConnector
from app.core.config import get_settings
from app.models.entities import PlatformListing

logger = logging.getLogger(__name__)


class ConnectorRegistry:
    """Orquestra consultas paralelas nos conectores configurados."""

    def __init__(self, timeout_seconds: float = 2.5) -> None:
        self.timeout_seconds = timeout_seconds
        self._connectors: dict[str, DeliveryPlatformConnector] = {
            "ifood": SimulatedSPConnector("ifood"),
            "99food": SimulatedSPConnector("99food"),
            "keeta": SimulatedSPConnector("keeta"),
        }

    def get(self, platform: str) -> DeliveryPlatformConnector:
        if platform not in self._connectors:
            raise ValueError(f"Plataforma não suportada: {platform}")
        return self._connectors[platform]

    async def quote_listings(
        self,
        listings: list[PlatformListing],
        distance_km: float,
    ) -> tuple[dict[str, PlatformQuoteResult], list[str]]:
        """Executa cotações em paralelo; retorna resultados e plataformas degradadas."""
        tasks = [
            asyncio.wait_for(
                self.get(listing.platform).quote_delivery(listing, distance_km),
                timeout=self.timeout_seconds,
            )
            for listing in listings
        ]
        results = await asyncio.gather(*tasks, return_exceptions=True)

        quotes: dict[str, PlatformQuoteResult] = {}
        degraded: list[str] = []
        for listing, outcome in zip(listings, results, strict=True):
            if isinstance(outcome, Exception):
                logger.warning(
                    "Falha ao cotar plataforma %s para loja %s: %s",
                    listing.platform,
                    listing.external_store_id,
                    outcome,
                )
                if listing.platform not in degraded:
                    degraded.append(listing.platform)
                continue
            quotes[listing.platform] = outcome
        return quotes, degraded


@lru_cache
def get_connector_registry() -> ConnectorRegistry:
    """Retorna registro singleton configurado via Settings."""
    settings = get_settings()
    return ConnectorRegistry(timeout_seconds=settings.connector_timeout_seconds)
