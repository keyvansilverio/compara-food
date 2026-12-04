# PostgreSQL 16 + PostGIS 3 nativo para linux/arm64 (OCI Ampere A1) e linux/amd64
FROM postgres:16.16-bookworm

RUN apt-get update && apt-get install -y --no-install-recommends \
    postgresql-16-postgis-3 \
    postgresql-16-postgis-3-scripts \
    && rm -rf /var/lib/apt/lists/*

COPY --chown=postgres:postgres infra/docker/init-postgis.sql /docker-entrypoint-initdb.d/01-init-postgis.sql

USER postgres

HEALTHCHECK --interval=10s --timeout=5s --start-period=15s --retries=5 \
    CMD pg_isready -U "${POSTGRES_USER:-postgres}" -d "${POSTGRES_DB:-postgres}" || exit 1
