"""Schemas de autenticação guest e upgrade de conta."""

import re

from pydantic import BaseModel, Field, field_validator

_EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")
_FINGERPRINT_RE = re.compile(r"^[A-Za-z0-9._:-]{6,128}$")
_CONTROL_CHAR_RE = re.compile(r"[\x00-\x1f\x7f]")


def _validate_email(value: str) -> str:
    normalized = value.strip().lower()
    if len(normalized) < 5 or len(normalized) > 255 or not _EMAIL_RE.match(normalized):
        raise ValueError("Informe um e-mail válido.")
    return normalized


def _validate_fingerprint(value: str) -> str:
    cleaned = value.strip()
    if not _FINGERPRINT_RE.match(cleaned):
        raise ValueError("Identificador de dispositivo inválido.")
    return cleaned


def _validate_push_token(value: str) -> str:
    cleaned = value.strip()
    if len(cleaned) < 8 or len(cleaned) > 255 or _CONTROL_CHAR_RE.search(cleaned):
        raise ValueError("Push token inválido.")
    return cleaned


class GuestAuthRequest(BaseModel):
    device_fingerprint: str = Field(min_length=6, max_length=128)
    platform: str = Field(default="android", pattern="^(android|ios)$")
    push_token: str | None = Field(default=None, min_length=8, max_length=255)

    @field_validator("device_fingerprint")
    @classmethod
    def check_fingerprint(cls, v: str) -> str:
        return _validate_fingerprint(v)

    @field_validator("push_token")
    @classmethod
    def check_push_token(cls, v: str | None) -> str | None:
        return _validate_push_token(v) if v is not None else None


class UpgradeAccountRequest(BaseModel):
    email: str = Field(min_length=5, max_length=255)
    password: str = Field(min_length=8, max_length=128)
    name: str | None = Field(default=None, max_length=120)

    @field_validator("email")
    @classmethod
    def check_email(cls, v: str) -> str:
        return _validate_email(v)

    @field_validator("name")
    @classmethod
    def check_name(cls, v: str | None) -> str | None:
        if v is None:
            return None
        cleaned = v.strip()
        if _CONTROL_CHAR_RE.search(cleaned):
            raise ValueError("Nome contém caracteres inválidos.")
        return cleaned or None


class LoginRequest(BaseModel):
    email: str = Field(min_length=5, max_length=255)
    password: str = Field(min_length=1, max_length=128)
    device_fingerprint: str | None = Field(default=None, min_length=6, max_length=128)
    push_token: str | None = Field(default=None, min_length=8, max_length=255)

    @field_validator("email")
    @classmethod
    def check_email(cls, v: str) -> str:
        return _validate_email(v)

    @field_validator("device_fingerprint")
    @classmethod
    def check_fingerprint(cls, v: str | None) -> str | None:
        return _validate_fingerprint(v) if v is not None else None

    @field_validator("push_token")
    @classmethod
    def check_push_token(cls, v: str | None) -> str | None:
        return _validate_push_token(v) if v is not None else None


class PushTokenRequest(BaseModel):
    push_token: str = Field(min_length=8, max_length=255)
    device_fingerprint: str | None = Field(default=None, min_length=6, max_length=128)
    platform: str | None = Field(default=None, pattern="^(android|ios)$")

    @field_validator("push_token")
    @classmethod
    def check_push_token(cls, v: str) -> str:
        return _validate_push_token(v)

    @field_validator("device_fingerprint")
    @classmethod
    def check_fingerprint(cls, v: str | None) -> str | None:
        return _validate_fingerprint(v) if v is not None else None


class AuthTokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    owner_type: str
    owner_id: str
    is_guest: bool
