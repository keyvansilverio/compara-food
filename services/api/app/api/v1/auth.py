"""Rotas de sessão anônima (guest-first) e upgrade opcional para conta."""

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import delete, select, update
from sqlalchemy.orm import Session

from app.api.deps import ActorContext, get_required_actor
from app.core.database import get_db
from app.core.security import DUMMY_PASSWORD_HASH, create_access_token, hash_password, verify_password
from app.models.entities import (
    ClickoutEvent,
    Favorite,
    GuestDevice,
    PriceAlert,
    SearchHistory,
    User,
    UserAddress,
)
from app.schemas.auth import (
    AuthTokenResponse,
    GuestAuthRequest,
    LoginRequest,
    PushTokenRequest,
    UpgradeAccountRequest,
)

router = APIRouter(prefix="/auth", tags=["auth"])


@router.post("/guest", response_model=AuthTokenResponse)
def create_or_resume_guest_session(
    payload: GuestAuthRequest,
    db: Session = Depends(get_db),
) -> AuthTokenResponse:
    """Cria ou retoma sessão anônima vinculada ao dispositivo (sem emitir token de conta)."""
    device = db.scalar(
        select(GuestDevice).where(GuestDevice.device_fingerprint == payload.device_fingerprint)
    )
    if device is None:
        device = GuestDevice(
            device_fingerprint=payload.device_fingerprint,
            platform=payload.platform,
            push_token=payload.push_token,
        )
        db.add(device)
        db.commit()
        db.refresh(device)
    else:
        # Nunca emitir token de usuário via /auth/guest para evitar takeover por fingerprint
        if device.user_id is not None:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Este dispositivo já está vinculado a uma conta. Faça login com e-mail e senha.",
            )
        if payload.push_token and device.push_token != payload.push_token:
            device.push_token = payload.push_token
            db.commit()

    token = create_access_token(device.id, "guest")
    return AuthTokenResponse(
        access_token=token,
        owner_type="guest",
        owner_id=device.id,
        is_guest=True,
    )


@router.post("/upgrade", response_model=AuthTokenResponse, status_code=status.HTTP_201_CREATED)
def upgrade_guest_to_user(
    payload: UpgradeAccountRequest,
    actor: ActorContext = Depends(get_required_actor),
    db: Session = Depends(get_db),
) -> AuthTokenResponse:
    """Converte sessão guest em conta sincronizada, migrando dados do dispositivo."""
    if not actor.is_guest:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="A sessão atual já pertence a uma conta autenticada.",
        )

    existing = db.scalar(select(User).where(User.email == payload.email))
    if existing is not None:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Este e-mail já está cadastrado.",
        )

    user = User(
        email=payload.email,
        name=payload.name,
        password_hash=hash_password(payload.password),
    )
    db.add(user)
    db.flush()

    device = db.get(GuestDevice, actor.owner_id)
    if device is not None:
        device.user_id = user.id

    # Migra todos os dados do dispositivo guest para a conta (incluindo clickouts p/ LGPD)
    for model in (UserAddress, Favorite, SearchHistory, PriceAlert, ClickoutEvent):
        db.execute(
            update(model)
            .where(model.owner_type == "guest", model.owner_id == actor.owner_id)
            .values(owner_type="user", owner_id=user.id)
        )

    db.commit()
    token = create_access_token(user.id, "user")
    return AuthTokenResponse(
        access_token=token,
        owner_type="user",
        owner_id=user.id,
        is_guest=False,
    )


@router.post("/login", response_model=AuthTokenResponse)
def login(payload: LoginRequest, db: Session = Depends(get_db)) -> AuthTokenResponse:
    """Autentica conta existente e vincula dispositivo atual se permitido."""
    user = db.scalar(select(User).where(User.email == payload.email))
    if user is None:
        verify_password(payload.password, DUMMY_PASSWORD_HASH)
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="E-mail ou senha inválidos.",
        )
    if not verify_password(payload.password, user.password_hash):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="E-mail ou senha inválidos.",
        )

    if payload.device_fingerprint:
        device = db.scalar(
            select(GuestDevice).where(GuestDevice.device_fingerprint == payload.device_fingerprint)
        )
        if device is None:
            device = GuestDevice(
                device_fingerprint=payload.device_fingerprint,
                user_id=user.id,
                push_token=payload.push_token,
            )
            db.add(device)
            db.commit()
        else:
            if device.user_id is not None and device.user_id != user.id:
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="Este dispositivo já pertence a outra conta.",
                )
            if device.user_id is None:
                device.user_id = user.id
            if payload.push_token:
                device.push_token = payload.push_token
            db.commit()

    token = create_access_token(user.id, "user")
    return AuthTokenResponse(
        access_token=token,
        owner_type="user",
        owner_id=user.id,
        is_guest=False,
    )


@router.post("/push-token")
def register_push_token(
    payload: PushTokenRequest,
    actor: ActorContext = Depends(get_required_actor),
    db: Session = Depends(get_db),
) -> dict[str, str]:
    """Registra ou atualiza token FCM/APNs no dispositivo do guest ou usuário."""
    if actor.is_guest:
        device = db.get(GuestDevice, actor.owner_id)
        if device is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Dispositivo não encontrado.")
        device.push_token = payload.push_token
        if payload.platform:
            device.platform = payload.platform
        db.commit()
        return {"status": "ok"}

    device: GuestDevice | None = None
    if payload.device_fingerprint:
        device = db.scalar(
            select(GuestDevice).where(GuestDevice.device_fingerprint == payload.device_fingerprint)
        )
        if device is None:
            device = GuestDevice(
                device_fingerprint=payload.device_fingerprint,
                platform=payload.platform or "android",
                push_token=payload.push_token,
                user_id=actor.owner_id,
            )
            db.add(device)
        else:
            if device.user_id != actor.owner_id:
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="Dispositivo não pertence à conta autenticada.",
                )
            device.push_token = payload.push_token
            if payload.platform:
                device.platform = payload.platform
    else:
        device = db.scalar(
            select(GuestDevice)
            .where(GuestDevice.user_id == actor.owner_id)
            .order_by(GuestDevice.created_at.desc())
        )
        if device is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Nenhum dispositivo vinculado à conta. Informe device_fingerprint.",
            )
        device.push_token = payload.push_token
        if payload.platform:
            device.platform = payload.platform

    db.commit()
    return {"status": "ok"}


@router.delete("/me", status_code=status.HTTP_204_NO_CONTENT)
def delete_current_account(
    actor: ActorContext = Depends(get_required_actor),
    db: Session = Depends(get_db),
) -> None:
    """Remove todos os dados pessoais e sessão/conta atual (conformidade LGPD)."""
    models = (UserAddress, Favorite, SearchHistory, PriceAlert, ClickoutEvent)
    for model in models:
        db.execute(
            delete(model).where(model.owner_type == actor.owner_type, model.owner_id == actor.owner_id)
        )

    if actor.is_guest:
        db.execute(delete(GuestDevice).where(GuestDevice.id == actor.owner_id))
    else:
        linked_device_ids = db.scalars(
            select(GuestDevice.id).where(GuestDevice.user_id == actor.owner_id)
        ).all()
        if linked_device_ids:
            for model in models:
                db.execute(
                    delete(model).where(
                        model.owner_type == "guest",
                        model.owner_id.in_(linked_device_ids),
                    )
                )
        db.execute(delete(GuestDevice).where(GuestDevice.user_id == actor.owner_id))
        db.execute(delete(User).where(User.id == actor.owner_id))

    db.commit()
