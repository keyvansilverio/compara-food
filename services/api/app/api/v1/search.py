"""Rotas de busca unificada e detalhamento comparativo de restaurantes."""

import math

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.orm import Session

from app.api.deps import ActorContext, get_optional_actor
from app.connectors.registry import ConnectorRegistry, get_connector_registry
from app.core.database import get_db
from app.models.entities import SearchHistory
from app.schemas.search import RestaurantDetailResponse, SearchResponse
from app.services.comparison import get_restaurant_detail, search_restaurants
from app.services.geo import is_within_sao_paulo

router = APIRouter(tags=["search"])


@router.get("/search", response_model=SearchResponse)
async def search_delivery_offers(
    lat: float = Query(default=-23.5632, description="Latitude em São Paulo"),
    lng: float = Query(default=-46.6542, description="Longitude em São Paulo"),
    q: str | None = Query(default=None, max_length=120, description="Prato, restaurante ou bairro"),
    cuisine: str | None = Query(default=None, max_length=60),
    sort: str = Query(default="best_price", pattern="^(best_price|fastest|free_delivery|rating)$"),
    radius_km: float = Query(default=12.0, ge=1.0, le=30.0),
    limit: int = Query(default=20, ge=1, le=50),
    actor: ActorContext | None = Depends(get_optional_actor),
    db: Session = Depends(get_db),
    registry: ConnectorRegistry = Depends(get_connector_registry),
) -> SearchResponse:
    """Busca unificada nas plataformas iFood, 99 Food e Keeta em São Paulo."""
    if not (math.isfinite(lat) and math.isfinite(lng)) or not is_within_sao_paulo(lat, lng):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Coordenadas fora da área de cobertura em São Paulo.",
        )

    if q and q.strip() and actor is not None:
        db.add(
            SearchHistory(
                owner_type=actor.owner_type,
                owner_id=actor.owner_id,
                query_text=q.strip()[:120],
            )
        )
        db.commit()

    return await search_restaurants(
        db=db,
        registry=registry,
        lat=lat,
        lng=lng,
        query=q,
        cuisine=cuisine,
        sort=sort,
        radius_km=radius_km,
        limit=limit,
    )


@router.get("/restaurants/{canonical_id}", response_model=RestaurantDetailResponse)
async def restaurant_detail(
    canonical_id: str,
    lat: float = Query(default=-23.5632, ge=-90.0, le=90.0),
    lng: float = Query(default=-46.6542, ge=-180.0, le=180.0),
    db: Session = Depends(get_db),
    registry: ConnectorRegistry = Depends(get_connector_registry),
) -> RestaurantDetailResponse:
    """Retorna cardápio unificado com comparação de preço por item nas 3 plataformas."""
    if not (math.isfinite(lat) and math.isfinite(lng)):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Coordenadas inválidas.",
        )

    detail = await get_restaurant_detail(
        db=db,
        registry=registry,
        canonical_id=canonical_id,
        lat=lat,
        lng=lng,
    )
    if detail is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Restaurante não encontrado.")
    return detail
