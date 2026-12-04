#!/usr/bin/env bash
# Backup diário do PostgreSQL (Compara Food) com upload opcional para OCI Object Storage
set -euo pipefail
umask 077

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
COMPOSE_FILE="${COMPOSE_FILE:-${ROOT_DIR}/infra/compose/docker-compose.oci.yml}"
BACKUP_DIR="${BACKUP_DIR:-/data/backups}"
RETENTION_DAYS="${BACKUP_RETENTION_DAYS:-14}"

if [[ -f "${ROOT_DIR}/.env" ]]; then
  set -a
  # shellcheck disable=SC1091
  source "${ROOT_DIR}/.env"
  set +a
fi

POSTGRES_USER="${POSTGRES_USER:-comparafood}"
POSTGRES_DB="${POSTGRES_DB:-comparafood}"
TIMESTAMP="$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -p "${BACKUP_DIR}"
chmod 700 "${BACKUP_DIR}"

RAW_FILE="${BACKUP_DIR}/comparafood_${TIMESTAMP}.sql.gz"
TARGET_FILE="${RAW_FILE}"

echo "==> Gerando dump compactado de ${POSTGRES_DB}..."
docker compose -f "${COMPOSE_FILE}" exec -T postgis \
  pg_dump -U "${POSTGRES_USER}" -d "${POSTGRES_DB}" --clean --if-exists | gzip > "${RAW_FILE}"

if [[ -n "${BACKUP_ENCRYPTION_KEY:-}" ]]; then
  echo "==> Criptografando backup com AES-256-CBC..."
  ENC_FILE="${RAW_FILE}.enc"
  openssl enc -aes-256-cbc -salt -pbkdf2 -pass env:BACKUP_ENCRYPTION_KEY -in "${RAW_FILE}" -out "${ENC_FILE}"
  rm -f "${RAW_FILE}"
  TARGET_FILE="${ENC_FILE}"
fi

if command -v oci >/dev/null 2>&1 && [[ -n "${OCI_BACKUP_BUCKET:-}" ]]; then
  echo "==> Enviando $(basename "${TARGET_FILE}") para bucket OCI ${OCI_BACKUP_BUCKET}..."
  NS_ARG=()
  if [[ -n "${OCI_BACKUP_NAMESPACE:-}" ]]; then
    NS_ARG=(--namespace-name "${OCI_BACKUP_NAMESPACE}")
  fi
  oci os object put \
    "${NS_ARG[@]}" \
    --bucket-name "${OCI_BACKUP_BUCKET}" \
    --file "${TARGET_FILE}" \
    --name "postgres/$(basename "${TARGET_FILE}")" \
    --force
else
  echo "==> OCI CLI ou OCI_BACKUP_BUCKET não configurados; mantendo backup local em ${TARGET_FILE}"
fi

echo "==> Limpando backups locais com mais de ${RETENTION_DAYS} dias..."
find "${BACKUP_DIR}" -type f -name 'comparafood_*' -mtime +"${RETENTION_DAYS}" -delete
echo "==> Backup concluído: ${TARGET_FILE}"
