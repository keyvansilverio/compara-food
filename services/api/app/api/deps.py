"""Dependências compartilhadas da camada HTTP com validação de sessão ativa no banco."""

from dataclasses import dataclass

import jwt
from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.security import decode_access_token
from app.models.entities import GuestDevice, User

_bearer = HTTPBearer(auto_error=False)
_ALLOWED_OWNER_TYPES = frozenset({"guest", "user"})


@dataclass(frozen=True, slots=True)
class ActorContext:
    owner_type: str  # guest | user
    owner_id: str

    @property
    def is_guest(self) -> bool:
        return self.owner_type == "guest"


def _unauthorized(detail: str = "Token de sessão inválido ou expirado.") -> HTTPException:
    return HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail=detail,
        headers={"WWW-Authenticate": "Bearer"},
    )


def get_optional_actor(
    creds: HTTPAuthorizationCredentials | None = Depends(_bearer),
    db: Session = Depends(get_db),
) -> ActorContext | None:
    """Extrai ator autenticado (guest ou user) e valida existência ativa da sessão."""
    if creds is None:
        return None
    try:
        payload = decode_access_token(creds.credentials)
        owner_type = str(payload["owner_type"])
        owner_id = str(payload["sub"])
    except (jwt.PyJWTError, KeyError, TypeError, ValueError) as exc:
        raise _unauthorized() from exc

    if owner_type not in _ALLOWED_OWNER_TYPES or not owner_id or len(owner_id) > 36:
        raise _unauthorized()

    if owner_type == "guest":
        device = db.get(GuestDevice, owner_id)
        # Sessão guest deixa de ser válida após exclusão ou upgrade para conta
        if device is None or device.user_id is not None:
            raise _unauthorized()
    else:
        user = db.get(User, owner_id)
        if user is None:
            raise _unauthorized()

    return ActorContext(owner_type=owner_type, owner_id=owner_id)


def get_required_actor(
    actor: ActorContext | None = Depends(get_optional_actor),
) -> ActorContext:
    """Exige uma sessão guest ou conta autenticada."""
    if actor is None:
        raise _unauthorized("Sessão necessária. Crie uma sessão guest em /v1/auth/guest.")
    return actor
