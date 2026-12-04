"""Probes de saúde para Docker, OCI Load Balancer e monitoramento."""

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.connectors.registry import ConnectorRegistry, get_connector_registry
from app.core.database import get_db

router = APIRouter(prefix="/health", tags=["health"])


@router.get("/live")
async def liveness() -> dict[str, str]:
    """Liveness probe simples e rápida."""
    return {"status": "ok"}


@router.get("/ready")
async def readiness(
    db: Session = Depends(get_db),
    registry: ConnectorRegistry = Depends(get_connector_registry),
) -> dict[str, object]:
    """Readiness probe validando banco de dados e conectores."""
    try:
        db.execute(text("SELECT 1"))
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Banco de dados indisponível",
        ) from exc

    connectors_status = {
        platform: await registry.get(platform).health_check() for platform in ("ifood", "99food", "keeta")
    }
    return {
        "status": "ready",
        "database": "up",
        "connectors": connectors_status,
    }
