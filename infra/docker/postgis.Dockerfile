# PostgreSQL 16 + PostGIS 3 nativo para linux/arm64 (OCI Ampere A1) e linux/amd64
FROM postgres:16-bookworm

RUN apt-get update && apt-get install -y --no-install-recommends \
    postgresql-16-postgis-3 \
    postgresql-16-postgis-3-scripts \
    && rm -rf /var/lib/apt/lists/*

COPY infra/docker/init-postgis.sql /docker-entrypoint-initdb.d/01-init-postgis.sql
