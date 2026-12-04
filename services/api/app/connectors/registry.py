"""Registro central de conectores com execução paralela, timeout e circuit breaker."""

import asyncio
import logging
import time
from dataclasses import dataclass
from functools import lru_cache

from app.connectors.base import DeliveryPlatformConnector, PlatformQuoteResult
from app.connectors.simulated import SimulatedSPConnector
from app.core.config import get_settings
from app.models.entities import PlatformListing

logger = logging.getLogger(__name__)


@dataclass
class _CircuitState:
    consecutive_failures: int = 0
    open_until_monotonic: float = 0.0


class ConnectorRegistry:
    """Orquestra consultas paralelas nos conectores configurados com resiliência."""

    def __init__(
        self,
        timeout_seconds: float = 2.5,
        failure_threshold: int = 3,
        recovery_seconds: float = 30.0,
    ) -> None:
        self.timeout_seconds = timeout_seconds
        self.failure_threshold = failure_threshold
        self.recovery_seconds = recovery_seconds
        self._connectors: dict[str, DeliveryPlatformConnector] = {
            "ifood": SimulatedSPConnector("ifood"),
            "99food": SimulatedSPConnector("99food"),
            "keeta": SimulatedSPConnector("keeta"),
        }
        self._circuits: dict[str, _CircuitState] = {
            platform: _CircuitState() for platform in self._connectors
        }

    def get(self, platform: str) -> DeliveryPlatformConnector:
        if platform not in self._connectors:
            raise ValueError(f"Plataforma não suportada: {platform}")
        return self._connectors[platform]

    def _is_circuit_open(self, platform: str) -> bool:
        state = self._circuits.get(platform)
        if state is None:
            return False
        if state.open_until_monotonic > time.monotonic():
            return True
        if state.open_until_monotonic > 0.0:
            state.open_until_monotonic = 0.0
            state.consecutive_failures = 0
        return False

    def _record_success(self, platform: str) -> None:
        state = self._circuits.setdefault(platform, _CircuitState())
        state.consecutive_failures = 0
        state.open_until_monotonic = 0.0

    def _record_failure(self, platform: str) -> None:
        state = self._circuits.setdefault(platform, _CircuitState())
        state.consecutive_failures += 1
        if state.consecutive_failures >= self.failure_threshold:
            state.open_until_monotonic = time.monotonic() + self.recovery_seconds
            logger.warning(
                "Circuit breaker aberto para plataforma %s por %.0fs",
                platform,
                self.recovery_seconds,
            )

    async def _quote_single(
        self,
        listing: PlatformListing,
        distance_km: float,
    ) -> PlatformQuoteResult:
        connector = self.get(listing.platform)
        return await asyncio.wait_for(
            connector.quote_delivery(listing, distance_km),
            timeout=self.timeout_seconds,
        )

    async def quote_listings(
        self,
        listings: list[PlatformListing],
        distance_km: float,
    ) -> tuple[dict[str, PlatformQuoteResult], list[str]]:
        """Executa cotações em paralelo; retorna resultados e plataformas degradadas."""
        active_listings: list[PlatformListing] = []
        degraded: list[str] = []

        for listing in listings:
            if listing.platform not in self._connectors or self._is_circuit_open(listing.platform):
                if listing.platform not in degraded:
                    degraded.append(listing.platform)
                continue
            active_listings.append(listing)

        tasks = [self._quote_single(listing, distance_km) for listing in active_listings]
        results = await asyncio.gather(*tasks, return_exceptions=True)

        quotes: dict[str, PlatformQuoteResult] = {}
        for listing, outcome in zip(active_listings, results, strict=True):
            if isinstance(outcome, Exception):
                self._record_failure(listing.platform)
                logger.warning(
                    "Falha ao cotar plataforma %s para loja %s: %s",
                    listing.platform,
                    listing.external_store_id,
                    outcome,
                )
                if listing.platform not in degraded:
                    degraded.append(listing.platform)
                continue
            self._record_success(listing.platform)
            quotes[listing.platform] = outcome
        return quotes, degraded


@lru_cache
def get_connector_registry() -> ConnectorRegistry:
    """Retorna registro singleton configurado via Settings."""
    settings = get_settings()
    return ConnectorRegistry(timeout_seconds=settings.connector_timeout_seconds)
