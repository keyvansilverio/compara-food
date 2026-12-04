"""Camada modular de conectores para plataformas de delivery."""

from app.connectors.base import DeliveryPlatformConnector, PlatformQuoteResult
from app.connectors.registry import ConnectorRegistry, get_connector_registry

__all__ = [
    "DeliveryPlatformConnector",
    "PlatformQuoteResult",
    "ConnectorRegistry",
    "get_connector_registry",
]
