"""Handlers globais de erro estruturado com sanitização de detalhes."""

from __future__ import annotations

import logging
from typing import Any

from fastapi import FastAPI, HTTPException, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse

from app.core.logging import get_correlation_id

logger = logging.getLogger(__name__)


def _sanitize_validation_errors(errors: list[Any]) -> list[dict[str, Any]]:
    sanitized: list[dict[str, Any]] = []
    for err in errors:
        if not isinstance(err, dict):
            continue
        sanitized.append(
            {
                "loc": err.get("loc", []),
                "msg": str(err.get("msg", "Valor inválido.")),
                "type": str(err.get("type", "value_error")),
            }
        )
    return sanitized


def register_exception_handlers(app: FastAPI) -> None:
    """Registra handlers padronizados mantendo compatibilidade com `detail`."""

    @app.exception_handler(HTTPException)
    async def http_exception_handler(request: Request, exc: HTTPException) -> JSONResponse:
        cid = getattr(request.state, "correlation_id", None) or get_correlation_id()
        message = exc.detail if isinstance(exc.detail, str) else "Erro na requisição."
        return JSONResponse(
            status_code=exc.status_code,
            headers=exc.headers,
            content={
                "detail": exc.detail,
                "error": {
                    "code": f"HTTP_{exc.status_code}",
                    "message": message,
                    "correlation_id": cid,
                },
            },
        )

    @app.exception_handler(RequestValidationError)
    async def validation_exception_handler(
        request: Request,
        exc: RequestValidationError,
    ) -> JSONResponse:
        cid = getattr(request.state, "correlation_id", None) or get_correlation_id()
        sanitized = _sanitize_validation_errors(list(exc.errors()))
        return JSONResponse(
            status_code=422,
            content={
                "detail": sanitized,
                "error": {
                    "code": "VALIDATION_ERROR",
                    "message": "Dados de entrada inválidos.",
                    "correlation_id": cid,
                },
            },
        )

    @app.exception_handler(Exception)
    async def unhandled_exception_handler(request: Request, exc: Exception) -> JSONResponse:
        cid = getattr(request.state, "correlation_id", None) or get_correlation_id()
        logger.exception("Erro interno não tratado na rota %s", request.url.path, exc_info=exc)
        return JSONResponse(
            status_code=500,
            content={
                "detail": "Erro interno do servidor.",
                "error": {
                    "code": "INTERNAL_SERVER_ERROR",
                    "message": "Erro interno do servidor.",
                    "correlation_id": cid,
                },
            },
        )
