"""Contratos abstratos que todo conector (simulado ou real) deve implementar."""

from abc import ABC, abstractmethod
from dataclasses import dataclass

from app.models.entities import PlatformListing


@dataclass(slots=True)
class PlatformQuoteResult:
    """Resultado de cotação dinâmica de entrega/taxas para uma loja e coordenada."""

    platform: str
    delivery_fee_cents: int
    service_fee_cents: int
    min_order_cents: int
    free_delivery_over_cents: int | None
    eta_min_minutes: int
    eta_max_minutes: int
    is_open: bool
    deep_link_url: str
    web_fallback_url: str


class DeliveryPlatformConnector(ABC):
    """Interface padrão para adaptadores de iFood, 99 Food e Keeta."""

    platform: str

    @abstractmethod
    async def quote_delivery(
        self,
        listing: PlatformListing,
        distance_km: float,
    ) -> PlatformQuoteResult:
        """Calcula/consulta taxa de entrega, taxa de serviço e ETA para a distância."""

    @abstractmethod
    def build_deep_link(
        self,
        listing: PlatformListing,
        clickout_id: str | None = None,
    ) -> tuple[str, str]:
        """Retorna (deep_link_url, web_fallback_url) com parâmetros de afiliado."""

    @abstractmethod
    async def health_check(self) -> bool:
        """Verifica se o conector está saudável."""
