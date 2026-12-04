"""Schemas de endereços e geocodificação em São Paulo."""

import math
import re

from pydantic import BaseModel, Field, field_validator

_CONTROL_CHAR_RE = re.compile(r"[\x00-\x1f\x7f]")


class AddressResolveRequest(BaseModel):
    cep: str | None = Field(default=None, max_length=10)
    query: str | None = Field(default=None, max_length=180)
    latitude: float | None = Field(default=None, ge=-90.0, le=90.0)
    longitude: float | None = Field(default=None, ge=-180.0, le=180.0)
    label: str = Field(default="Meu endereço", min_length=1, max_length=60)
    number: str | None = Field(default=None, max_length=24)
    save: bool = True

    @field_validator("latitude", "longitude")
    @classmethod
    def check_finite_coord(cls, v: float | None) -> float | None:
        if v is not None and not math.isfinite(v):
            raise ValueError("Coordenada inválida.")
        return v

    @field_validator("query", "label", "number")
    @classmethod
    def check_no_control_chars(cls, v: str | None) -> str | None:
        if v is not None and _CONTROL_CHAR_RE.search(v):
            raise ValueError("Texto contém caracteres de controle inválidos.")
        return v


class AddressResponse(BaseModel):
    id: str | None = None
    label: str
    cep: str | None = None
    street: str
    number: str | None = None
    neighborhood: str
    city: str
    state: str
    latitude: float
    longitude: float
    is_default: bool = True
