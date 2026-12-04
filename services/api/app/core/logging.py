"""Configuração de logging estruturado em JSON com correlation ID contextual."""

import json
import logging
import sys
from contextvars import ContextVar, Token
from datetime import UTC, datetime

_correlation_id_ctx: ContextVar[str | None] = ContextVar("correlation_id", default=None)


def set_correlation_id(correlation_id: str | None) -> Token[str | None]:
    """Associa correlation_id ao contexto assíncrono/thread atual."""
    return _correlation_id_ctx.set(correlation_id)


def get_correlation_id() -> str | None:
    """Obtém correlation_id do contexto atual."""
    return _correlation_id_ctx.get()


def reset_correlation_id(token: Token[str | None]) -> None:
    """Restaura o contexto anterior de correlation_id."""
    _correlation_id_ctx.reset(token)


class JsonFormatter(logging.Formatter):
    """Formata registros de log em JSON para fácil ingestão na OCI/observabilidade."""

    def format(self, record: logging.LogRecord) -> str:
        payload: dict[str, object] = {
            "timestamp": datetime.now(UTC).isoformat(),
            "level": record.levelname,
            "logger": record.name,
            "message": record.getMessage(),
        }
        cid = getattr(record, "correlation_id", None) or get_correlation_id()
        if cid:
            payload["correlation_id"] = cid
        if record.exc_info:
            payload["exception"] = self.formatException(record.exc_info)
        return json.dumps(payload, ensure_ascii=False)


def configure_logging(level: str = "INFO") -> None:
    """Configura logger raiz com saída JSON no stdout."""
    handler = logging.StreamHandler(sys.stdout)
    handler.setFormatter(JsonFormatter())
    root = logging.getLogger()
    root.handlers = [handler]
    root.setLevel(level.upper())
