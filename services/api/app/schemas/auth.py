"""Schemas de autenticação guest e upgrade de conta."""

from pydantic import BaseModel, Field


class GuestAuthRequest(BaseModel):
    device_fingerprint: str = Field(min_length=6, max_length=128)
    platform: str = Field(default="android", pattern="^(android|ios)$")
    push_token: str | None = None


class UpgradeAccountRequest(BaseModel):
    email: str = Field(min_length=5, max_length=255)
    password: str = Field(min_length=6, max_length=128)
    name: str | None = Field(default=None, max_length=120)


class LoginRequest(BaseModel):
    email: str = Field(min_length=5, max_length=255)
    password: str = Field(min_length=6, max_length=128)
    device_fingerprint: str | None = Field(default=None, min_length=6, max_length=128)
    push_token: str | None = None


class PushTokenRequest(BaseModel):
    push_token: str = Field(min_length=8, max_length=255)
    device_fingerprint: str | None = Field(default=None, min_length=6, max_length=128)
    platform: str | None = Field(default=None, pattern="^(android|ios)$")


class AuthTokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    owner_type: str
    owner_id: str
    is_guest: bool
