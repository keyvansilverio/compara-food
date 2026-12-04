"""Utilitários de autenticação JWT e hashing de senhas com hardening."""

import hashlib
import secrets
import uuid
from datetime import UTC, datetime, timedelta
from typing import Any

import jwt

from app.core.config import get_settings

_SCRYPT_N = 16384
_SCRYPT_R = 8
_SCRYPT_P = 1


def create_access_token(
    subject_id: str,
    owner_type: str,
    extra: dict[str, Any] | None = None,
    expires_delta: timedelta | None = None,
) -> str:
    """Gera token JWT assinado com claims padrão (iss, aud, jti, nbf, iat, exp)."""
    settings = get_settings()
    now = datetime.now(UTC)
    exp = now + (expires_delta or timedelta(minutes=settings.jwt_expire_minutes))
    payload: dict[str, Any] = {
        "sub": subject_id,
        "owner_type": owner_type,
        "iss": settings.jwt_issuer,
        "aud": settings.jwt_audience,
        "jti": str(uuid.uuid4()),
        "iat": int(now.timestamp()),
        "nbf": int(now.timestamp()),
        "exp": int(exp.timestamp()),
    }
    if extra:
        payload.update(extra)
    return jwt.encode(payload, settings.jwt_secret_key, algorithm=settings.jwt_algorithm)


def decode_access_token(token: str) -> dict[str, Any]:
    """Decodifica e valida token JWT (assinatura, algoritmo, iss, aud e expiração)."""
    settings = get_settings()
    return jwt.decode(
        token,
        settings.jwt_secret_key,
        algorithms=[settings.jwt_algorithm],
        issuer=settings.jwt_issuer,
        audience=settings.jwt_audience,
        options={
            "require": ["sub", "owner_type", "iss", "aud", "jti", "iat", "nbf", "exp"],
        },
    )


def hash_password(password: str) -> str:
    """Gera hash scrypt com parâmetros versionados e salt criptográfico aleatório."""
    salt = secrets.token_hex(16)
    derived = hashlib.scrypt(
        password.encode("utf-8"),
        salt=salt.encode("utf-8"),
        n=_SCRYPT_N,
        r=_SCRYPT_R,
        p=_SCRYPT_P,
    )
    return f"scrypt${_SCRYPT_N}${_SCRYPT_R}${_SCRYPT_P}${salt}${derived.hex()}"


def verify_password(password: str, stored_hash: str) -> bool:
    """Valida senha em tempo constante contra hash scrypt versionado ou legado."""
    if not password or not stored_hash:
        return False

    parts = stored_hash.split("$")
    try:
        if len(parts) == 6 and parts[0] == "scrypt":
            n, r, p = int(parts[1]), int(parts[2]), int(parts[3])
            salt, expected_hex = parts[4], parts[5]
            if n < 1024 or n > 131072 or r < 1 or r > 16 or p < 1 or p > 4:
                return False
        elif len(parts) == 2:
            n, r, p = _SCRYPT_N, _SCRYPT_R, _SCRYPT_P
            salt, expected_hex = parts[0], parts[1]
        else:
            return False

        derived = hashlib.scrypt(
            password.encode("utf-8"),
            salt=salt.encode("utf-8"),
            n=n,
            r=r,
            p=p,
        )
        return secrets.compare_digest(derived.hex(), expected_hex)
    except (ValueError, TypeError):
        return False


# Hash fictício pré-computado para mitigação de enumeração por timing no login
DUMMY_PASSWORD_HASH = hash_password("comparafood-dummy-timing-guard-2026")
