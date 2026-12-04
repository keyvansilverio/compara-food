"""Dependências compartilhadas da camada HTTP."""

from dataclasses import dataclass

import jwt
from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from app.core.security import decode_access_token

_bearer = HTTPBearer(auto_error=False)


@dataclass(frozen=True, slots=True)
class ActorContext:
    owner_type: str  # guest | user
    owner_id: str

    @property
    def is_guest(self) -> bool:
        return self.owner_type == "guest"


def get_optional_actor(
    creds: HTTPAuthorizationCredentials | None = Depends(_bearer),
) -> ActorContext | None:
    """Extrai ator autenticado (guest ou user) quando o token é enviado."""
    if creds is None:
        return None
    try:
        payload = decode_access_token(creds.credentials)
        return ActorContext(
            owner_type=str(payload["owner_type"]),
            owner_id=str(payload["sub"]),
        )
    except (jwt.PyJWTError, KeyError) as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token de sessão inválido ou expirado.",
        ) from exc


def get_required_actor(
    actor: ActorContext | None = Depends(get_optional_actor),
) -> ActorContext:
    """Exige uma sessão guest ou conta autenticada."""
    if actor is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Sessão necessária. Crie uma sessão guest em /v1/auth/guest.",
        )
    return actor
