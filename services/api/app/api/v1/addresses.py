"""Rotas de resolução e gestão de endereços em São Paulo."""

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select, update
from sqlalchemy.orm import Session

from app.api.deps import ActorContext, get_optional_actor, get_required_actor
from app.core.database import get_db
from app.models.entities import UserAddress
from app.schemas.address import AddressResolveRequest, AddressResponse
from app.services.geo import resolve_sp_location

router = APIRouter(prefix="/addresses", tags=["addresses"])


@router.post("/resolve", response_model=AddressResponse)
def resolve_and_optionally_save_address(
    payload: AddressResolveRequest,
    actor: ActorContext | None = Depends(get_optional_actor),
    db: Session = Depends(get_db),
) -> AddressResponse:
    """Resolve CEP, texto de endereço ou GPS em São Paulo e salva se houver sessão."""
    try:
        loc = resolve_sp_location(
            cep=payload.cep,
            query=payload.query,
            latitude=payload.latitude,
            longitude=payload.longitude,
        )
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail=str(exc),
        ) from exc

    saved_id: str | None = None
    if payload.save and actor is not None:
        db.execute(
            update(UserAddress)
            .where(UserAddress.owner_type == actor.owner_type, UserAddress.owner_id == actor.owner_id)
            .values(is_default=False)
        )
        addr = UserAddress(
            owner_type=actor.owner_type,
            owner_id=actor.owner_id,
            label=payload.label,
            cep=loc.cep,
            street=loc.street,
            number=payload.number,
            neighborhood=loc.neighborhood,
            city=loc.city,
            state=loc.state,
            latitude=loc.latitude,
            longitude=loc.longitude,
            is_default=True,
        )
        db.add(addr)
        db.commit()
        db.refresh(addr)
        saved_id = addr.id

    return AddressResponse(
        id=saved_id,
        label=payload.label,
        cep=loc.cep,
        street=loc.street,
        number=payload.number,
        neighborhood=loc.neighborhood,
        city=loc.city,
        state=loc.state,
        latitude=loc.latitude,
        longitude=loc.longitude,
        is_default=True,
    )


@router.get("", response_model=list[AddressResponse])
def list_saved_addresses(
    actor: ActorContext = Depends(get_required_actor),
    db: Session = Depends(get_db),
) -> list[AddressResponse]:
    """Lista endereços salvos do dispositivo guest ou usuário."""
    rows = db.scalars(
        select(UserAddress)
        .where(UserAddress.owner_type == actor.owner_type, UserAddress.owner_id == actor.owner_id)
        .order_by(UserAddress.is_default.desc(), UserAddress.created_at.desc())
    ).all()
    return [
        AddressResponse(
            id=row.id,
            label=row.label,
            cep=row.cep,
            street=row.street,
            number=row.number,
            neighborhood=row.neighborhood,
            city=row.city,
            state=row.state,
            latitude=row.latitude,
            longitude=row.longitude,
            is_default=row.is_default,
        )
        for row in rows
    ]
