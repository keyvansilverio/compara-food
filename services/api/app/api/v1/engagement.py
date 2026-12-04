"""Rotas de favoritos, histórico de buscas e alertas de preço/frete grátis."""

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import delete, select
from sqlalchemy.orm import Session

from app.api.deps import ActorContext, get_required_actor
from app.core.database import get_db
from app.models.entities import (
    CanonicalMenuItem,
    CanonicalRestaurant,
    Favorite,
    PriceAlert,
    SearchHistory,
)
from app.schemas.engagement import (
    FavoriteCreateRequest,
    FavoriteItemDTO,
    PriceAlertCreateRequest,
    PriceAlertDTO,
    PriceAlertUpdateRequest,
    SearchHistoryDTO,
)

router = APIRouter(tags=["engagement"])


@router.get("/favorites", response_model=list[FavoriteItemDTO])
def list_favorites(
    actor: ActorContext = Depends(get_required_actor),
    db: Session = Depends(get_db),
) -> list[FavoriteItemDTO]:
    stmt = (
        select(Favorite, CanonicalRestaurant)
        .join(CanonicalRestaurant, Favorite.canonical_restaurant_id == CanonicalRestaurant.id)
        .where(Favorite.owner_type == actor.owner_type, Favorite.owner_id == actor.owner_id)
        .order_by(Favorite.created_at.desc())
    )
    rows = db.execute(stmt).all()
    return [
        FavoriteItemDTO(
            id=fav.id,
            canonical_restaurant_id=rest.id,
            restaurant_name=rest.name,
            neighborhood=rest.neighborhood,
            avg_rating=rest.avg_rating,
            created_at=fav.created_at,
        )
        for fav, rest in rows
    ]


@router.post("/favorites", response_model=FavoriteItemDTO, status_code=status.HTTP_201_CREATED)
def add_favorite(
    payload: FavoriteCreateRequest,
    actor: ActorContext = Depends(get_required_actor),
    db: Session = Depends(get_db),
) -> FavoriteItemDTO:
    rest = db.get(CanonicalRestaurant, payload.canonical_restaurant_id)
    if rest is None or not rest.is_active:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Restaurante não encontrado.")

    existing = db.scalar(
        select(Favorite).where(
            Favorite.owner_type == actor.owner_type,
            Favorite.owner_id == actor.owner_id,
            Favorite.canonical_restaurant_id == rest.id,
        )
    )
    if existing is None:
        existing = Favorite(
            owner_type=actor.owner_type,
            owner_id=actor.owner_id,
            canonical_restaurant_id=rest.id,
        )
        db.add(existing)
        db.commit()
        db.refresh(existing)

    return FavoriteItemDTO(
        id=existing.id,
        canonical_restaurant_id=rest.id,
        restaurant_name=rest.name,
        neighborhood=rest.neighborhood,
        avg_rating=rest.avg_rating,
        created_at=existing.created_at,
    )


@router.delete("/favorites/{canonical_restaurant_id}", status_code=status.HTTP_204_NO_CONTENT)
def remove_favorite(
    canonical_restaurant_id: str,
    actor: ActorContext = Depends(get_required_actor),
    db: Session = Depends(get_db),
) -> None:
    db.execute(
        delete(Favorite).where(
            Favorite.owner_type == actor.owner_type,
            Favorite.owner_id == actor.owner_id,
            Favorite.canonical_restaurant_id == canonical_restaurant_id,
        )
    )
    db.commit()


@router.get("/history", response_model=list[SearchHistoryDTO])
def list_search_history(
    actor: ActorContext = Depends(get_required_actor),
    db: Session = Depends(get_db),
) -> list[SearchHistoryDTO]:
    rows = db.scalars(
        select(SearchHistory)
        .where(SearchHistory.owner_type == actor.owner_type, SearchHistory.owner_id == actor.owner_id)
        .order_by(SearchHistory.created_at.desc())
        .limit(30)
    ).all()
    return [
        SearchHistoryDTO(
            id=row.id,
            query_text=row.query_text,
            neighborhood=row.neighborhood,
            created_at=row.created_at,
        )
        for row in rows
    ]


@router.delete("/history", status_code=status.HTTP_204_NO_CONTENT)
def clear_search_history(
    actor: ActorContext = Depends(get_required_actor),
    db: Session = Depends(get_db),
) -> None:
    db.execute(
        delete(SearchHistory).where(
            SearchHistory.owner_type == actor.owner_type,
            SearchHistory.owner_id == actor.owner_id,
        )
    )
    db.commit()


@router.get("/alerts", response_model=list[PriceAlertDTO])
def list_alerts(
    actor: ActorContext = Depends(get_required_actor),
    db: Session = Depends(get_db),
) -> list[PriceAlertDTO]:
    stmt = (
        select(PriceAlert, CanonicalRestaurant)
        .join(CanonicalRestaurant, PriceAlert.canonical_restaurant_id == CanonicalRestaurant.id)
        .where(PriceAlert.owner_type == actor.owner_type, PriceAlert.owner_id == actor.owner_id)
        .order_by(PriceAlert.created_at.desc())
    )
    rows = db.execute(stmt).all()
    return [
        PriceAlertDTO(
            id=alert.id,
            canonical_restaurant_id=rest.id,
            restaurant_name=rest.name,
            canonical_menu_item_id=alert.canonical_menu_item_id,
            alert_type=alert.alert_type,
            target_value_cents=alert.target_value_cents,
            is_active=alert.is_active,
            last_triggered_at=alert.last_triggered_at,
            created_at=alert.created_at,
        )
        for alert, rest in rows
    ]


@router.post("/alerts", response_model=PriceAlertDTO, status_code=status.HTTP_201_CREATED)
def create_alert(
    payload: PriceAlertCreateRequest,
    actor: ActorContext = Depends(get_required_actor),
    db: Session = Depends(get_db),
) -> PriceAlertDTO:
    rest = db.get(CanonicalRestaurant, payload.canonical_restaurant_id)
    if rest is None or not rest.is_active:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Restaurante não encontrado.")

    if payload.canonical_menu_item_id is not None:
        item = db.scalar(
            select(CanonicalMenuItem).where(
                CanonicalMenuItem.id == payload.canonical_menu_item_id,
                CanonicalMenuItem.canonical_restaurant_id == rest.id,
            )
        )
        if item is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Item do cardápio não encontrado para este restaurante.",
            )

    alert = PriceAlert(
        owner_type=actor.owner_type,
        owner_id=actor.owner_id,
        canonical_restaurant_id=rest.id,
        canonical_menu_item_id=payload.canonical_menu_item_id,
        alert_type=payload.alert_type,
        target_value_cents=payload.target_value_cents,
        is_active=True,
    )
    db.add(alert)
    db.commit()
    db.refresh(alert)

    return PriceAlertDTO(
        id=alert.id,
        canonical_restaurant_id=rest.id,
        restaurant_name=rest.name,
        canonical_menu_item_id=alert.canonical_menu_item_id,
        alert_type=alert.alert_type,
        target_value_cents=alert.target_value_cents,
        is_active=alert.is_active,
        last_triggered_at=alert.last_triggered_at,
        created_at=alert.created_at,
    )


@router.patch("/alerts/{alert_id}", response_model=PriceAlertDTO)
def update_alert(
    alert_id: str,
    payload: PriceAlertUpdateRequest,
    actor: ActorContext = Depends(get_required_actor),
    db: Session = Depends(get_db),
) -> PriceAlertDTO:
    alert = db.scalar(
        select(PriceAlert).where(
            PriceAlert.id == alert_id,
            PriceAlert.owner_type == actor.owner_type,
            PriceAlert.owner_id == actor.owner_id,
        )
    )
    if alert is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Alerta não encontrado.")

    if payload.is_active is not None:
        alert.is_active = payload.is_active
    if payload.target_value_cents is not None:
        alert.target_value_cents = payload.target_value_cents
    db.commit()
    db.refresh(alert)

    rest = db.get(CanonicalRestaurant, alert.canonical_restaurant_id)
    rest_name = rest.name if rest is not None else "Restaurante"
    return PriceAlertDTO(
        id=alert.id,
        canonical_restaurant_id=alert.canonical_restaurant_id,
        restaurant_name=rest_name,
        canonical_menu_item_id=alert.canonical_menu_item_id,
        alert_type=alert.alert_type,
        target_value_cents=alert.target_value_cents,
        is_active=alert.is_active,
        last_triggered_at=alert.last_triggered_at,
        created_at=alert.created_at,
    )


@router.delete("/alerts/{alert_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_alert(
    alert_id: str,
    actor: ActorContext = Depends(get_required_actor),
    db: Session = Depends(get_db),
) -> None:
    alert = db.scalar(
        select(PriceAlert).where(
            PriceAlert.id == alert_id,
            PriceAlert.owner_type == actor.owner_type,
            PriceAlert.owner_id == actor.owner_id,
        )
    )
    if alert is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Alerta não encontrado.")
    db.delete(alert)
    db.commit()
