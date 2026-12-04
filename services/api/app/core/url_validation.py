"""Validação allowlist de URLs de clickout (deep link e fallback web)."""

import re
from urllib.parse import urlparse

ALLOWED_DEEP_LINK_SCHEMES: dict[str, frozenset[str]] = {
    "ifood": frozenset({"ifood"}),
    "99food": frozenset({"ninety9food", "99food"}),
    "keeta": frozenset({"keeta"}),
}

ALLOWED_WEB_HOSTS: dict[str, frozenset[str]] = {
    "ifood": frozenset({"ifood.com.br"}),
    "99food": frozenset({"99app.com"}),
    "keeta": frozenset({"mykeeta.com"}),
}

_SAFE_NETLOC_RE = re.compile(r"^[A-Za-z0-9._-]+$")
_CONTROL_CHAR_RE = re.compile(r"[\x00-\x1f\x7f]")


class UnsafeClickoutURLError(ValueError):
    """Erro disparado quando uma URL de redirecionamento viola a allowlist."""


def _assert_no_control_or_userinfo(raw_url: str) -> None:
    if not raw_url or len(raw_url) > 2048:
        raise UnsafeClickoutURLError("URL de redirecionamento vazia ou excede limite.")
    if _CONTROL_CHAR_RE.search(raw_url):
        raise UnsafeClickoutURLError("URL contém caracteres de controle inválidos.")
    parsed = urlparse(raw_url)
    if parsed.username is not None or parsed.password is not None:
        raise UnsafeClickoutURLError("URL com credenciais embutidas não é permitida.")


def validate_deep_link_url(platform: str, url: str) -> str:
    """Garante que deep_link_url usa apenas o esquema nativo permitido para a plataforma."""
    _assert_no_control_or_userinfo(url)
    parsed = urlparse(url)
    scheme = parsed.scheme.lower()
    allowed_schemes = ALLOWED_DEEP_LINK_SCHEMES.get(platform)
    if not allowed_schemes or scheme not in allowed_schemes:
        raise UnsafeClickoutURLError(f"Esquema de deep link não permitido para {platform}: {scheme!r}")
    if not parsed.netloc or not _SAFE_NETLOC_RE.match(parsed.netloc):
        raise UnsafeClickoutURLError("Destino de deep link inválido.")
    return url


def validate_web_fallback_url(platform: str, url: str) -> str:
    """Garante que web_fallback_url usa HTTPS e domínio oficial da plataforma."""
    _assert_no_control_or_userinfo(url)
    parsed = urlparse(url)
    if parsed.scheme.lower() != "https":
        raise UnsafeClickoutURLError("Fallback web deve usar exclusivamente HTTPS.")
    hostname = (parsed.hostname or "").lower().rstrip(".")
    allowed_domains = ALLOWED_WEB_HOSTS.get(platform)
    if not hostname or not allowed_domains:
        raise UnsafeClickoutURLError("Host de fallback web ausente ou plataforma inválida.")

    is_allowed = any(
        hostname == domain or hostname.endswith(f".{domain}")
        for domain in allowed_domains
    )
    if not is_allowed:
        raise UnsafeClickoutURLError(f"Domínio de fallback web não autorizado: {hostname!r}")
    return url
