"""Rota do simulador de carrinho multi-itens entre plataformas."""

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session

from app.connectors.registry import ConnectorRegistry, get_connector_registry
from app.core.database import get_db
from app.schemas.cart import CartCompareRequest, CartCompareResponse
from app.services.cart import compare_cart

router = APIRouter(prefix="/cart", tags=["cart"])


@router.post("/compare", response_model=CartCompareResponse)
async def compare_cart_across_platforms(
    payload: CartCompareRequest,
    db: Session = Depends(get_db),
    registry: ConnectorRegistry = Depends(get_connector_registry),
) -> CartCompareResponse:
    """Simula carrinho completo e calcula economia entre iFood, 99 Food e Keeta."""
    result = await compare_cart(db=db, registry=registry, payload=payload)
    if result is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Restaurante não encontrado.")
    return result
