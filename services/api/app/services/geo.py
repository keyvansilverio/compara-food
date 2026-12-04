"""Utilitários geoespaciais e resolvedor de endereços para São Paulo."""

import math
import re
import unicodedata
from dataclasses import dataclass


@dataclass(frozen=True, slots=True)
class ResolvedSPLocation:
    cep: str | None
    street: str
    neighborhood: str
    city: str
    state: str
    latitude: float
    longitude: float


# Coordenadas reais de referência para bairros e CEPs de São Paulo
SP_NEIGHBORHOODS: dict[str, ResolvedSPLocation] = {
    "pinheiros": ResolvedSPLocation(
        "05422-001", "Rua dos Pinheiros", "Pinheiros", "São Paulo", "SP", -23.5663, -46.6828
    ),
    "vila mariana": ResolvedSPLocation(
        "04101-000", "Rua Domingos de Morais", "Vila Mariana", "São Paulo", "SP", -23.5895, -46.6347
    ),
    "moema": ResolvedSPLocation(
        "04077-000", "Avenida Ibirapuera", "Moema", "São Paulo", "SP", -23.6012, -46.6634
    ),
    "bela vista": ResolvedSPLocation(
        "01310-100", "Avenida Paulista", "Bela Vista", "São Paulo", "SP", -23.5632, -46.6542
    ),
    "paulista": ResolvedSPLocation(
        "01310-100", "Avenida Paulista", "Bela Vista", "São Paulo", "SP", -23.5632, -46.6542
    ),
    "itaim bibi": ResolvedSPLocation(
        "04538-132", "Rua Joaquim Floriano", "Itaim Bibi", "São Paulo", "SP", -23.5844, -46.6784
    ),
    "jardins": ResolvedSPLocation(
        "01414-001", "Rua Haddock Lobo", "Jardins", "São Paulo", "SP", -23.5618, -46.6645
    ),
    "tatuape": ResolvedSPLocation(
        "03308-000", "Rua Tuiuti", "Tatuapé", "São Paulo", "SP", -23.5404, -46.5761
    ),
    "santana": ResolvedSPLocation(
        "02011-000", "Rua Voluntários da Pátria", "Santana", "São Paulo", "SP", -23.5026, -46.6254
    ),
    "centro": ResolvedSPLocation("01001-000", "Praça da Sé", "Centro", "São Paulo", "SP", -23.5505, -46.6333),
}

SP_CEP_PREFIX_MAP: dict[str, str] = {
    "010": "centro",
    "013": "bela vista",
    "014": "jardins",
    "020": "santana",
    "033": "tatuape",
    "040": "moema",
    "041": "vila mariana",
    "045": "itaim bibi",
    "054": "pinheiros",
}


def normalize_text(value: str) -> str:
    """Remove acentos e normaliza texto para buscas tolerantes."""
    decomposed = unicodedata.normalize("NFKD", value.strip().lower())
    without_accents = "".join(ch for ch in decomposed if not unicodedata.combining(ch))
    return re.sub(r"\s+", " ", without_accents)


def haversine_km(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    """Calcula distância geodésica em quilômetros entre duas coordenadas."""
    earth_radius_km = 6371.0
    d_lat = math.radians(lat2 - lat1)
    d_lon = math.radians(lon2 - lon1)
    a = (
        math.sin(d_lat / 2) ** 2
        + math.cos(math.radians(lat1)) * math.cos(math.radians(lat2)) * math.sin(d_lon / 2) ** 2
    )
    return earth_radius_km * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))


def is_within_sao_paulo(lat: float, lng: float) -> bool:
    """Valida se a coordenada pertence à área de cobertura em São Paulo."""
    return -24.05 <= lat <= -23.30 and -46.90 <= lng <= -46.30


def resolve_sp_location(
    cep: str | None = None,
    query: str | None = None,
    latitude: float | None = None,
    longitude: float | None = None,
) -> ResolvedSPLocation:
    """Resolve CEP, texto de endereço ou GPS para uma localização válida em São Paulo."""
    if latitude is not None and longitude is not None:
        if not is_within_sao_paulo(latitude, longitude):
            raise ValueError("No momento o Compara Food atende apenas a cidade de São Paulo.")
        nearest = min(
            SP_NEIGHBORHOODS.values(),
            key=lambda loc: haversine_km(latitude, longitude, loc.latitude, loc.longitude),
        )
        return ResolvedSPLocation(
            cep=cep or nearest.cep,
            street=query or f"Localização GPS próxima a {nearest.street}",
            neighborhood=nearest.neighborhood,
            city="São Paulo",
            state="SP",
            latitude=latitude,
            longitude=longitude,
        )

    if cep:
        digits = re.sub(r"\D", "", cep)
        if len(digits) != 8 or not digits.startswith("0"):
            raise ValueError("Informe um CEP válido da Grande São Paulo (8 dígitos começando com 0).")
        prefix3 = digits[:3]
        key = SP_CEP_PREFIX_MAP.get(prefix3, "bela vista")
        base = SP_NEIGHBORHOODS[key]
        formatted_cep = f"{digits[:5]}-{digits[5:]}"
        return ResolvedSPLocation(
            cep=formatted_cep,
            street=query or base.street,
            neighborhood=base.neighborhood,
            city=base.city,
            state=base.state,
            latitude=base.latitude,
            longitude=base.longitude,
        )

    if query:
        norm = normalize_text(query)
        for key, loc in SP_NEIGHBORHOODS.items():
            if key in norm:
                return ResolvedSPLocation(
                    cep=loc.cep,
                    street=query,
                    neighborhood=loc.neighborhood,
                    city=loc.city,
                    state=loc.state,
                    latitude=loc.latitude,
                    longitude=loc.longitude,
                )
        # Fallback para região central/Paulista quando endereço em SP é livre
        fallback = SP_NEIGHBORHOODS["bela vista"]
        return ResolvedSPLocation(
            cep=fallback.cep,
            street=query,
            neighborhood=fallback.neighborhood,
            city=fallback.city,
            state=fallback.state,
            latitude=fallback.latitude,
            longitude=fallback.longitude,
        )

    raise ValueError("Informe um CEP, endereço ou coordenadas GPS em São Paulo.")
