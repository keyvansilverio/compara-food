"""Schemas de endereços e geocodificação em São Paulo."""

from pydantic import BaseModel, Field


class AddressResolveRequest(BaseModel):
    cep: str | None = Field(default=None, max_length=10)
    query: str | None = Field(default=None, max_length=180)
    latitude: float | None = None
    longitude: float | None = None
    label: str = Field(default="Meu endereço", max_length=60)
    number: str | None = Field(default=None, max_length=24)
    save: bool = True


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
