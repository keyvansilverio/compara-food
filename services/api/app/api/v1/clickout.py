"""Rota de geração de deep link e registro de clickout."""

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session

from app.api.deps import ActorContext, get_optional_actor
from app.connectors.registry import ConnectorRegistry, get_connector_registry
from app.core.database import get_db
from app.core.url_validation import UnsafeClickoutURLError
from app.schemas.engagement import ClickoutRequest, ClickoutResponse
from app.services.clickout import register_clickout

router = APIRouter(tags=["clickout"])


@router.post("/clickout", response_model=ClickoutResponse)
def create_clickout(
    payload: ClickoutRequest,
    actor: ActorContext | None = Depends(get_optional_actor),
    db: Session = Depends(get_db),
    registry: ConnectorRegistry = Depends(get_connector_registry),
) -> ClickoutResponse:
    """Registra redirecionamento e devolve deep link + fallback web com afiliação."""
    owner_type = actor.owner_type if actor else "anonymous"
    owner_id = actor.owner_id if actor else "anonymous"
    try:
        result = register_clickout(
            db=db,
            registry=registry,
            owner_type=owner_type,
            owner_id=owner_id,
            payload=payload,
        )
    except UnsafeClickoutURLError as exc:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Destino de redirecionamento inválido ou não autorizado.",
        ) from exc

    if result is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Oferta não encontrada para esta plataforma e restaurante.",
        )
    return result
