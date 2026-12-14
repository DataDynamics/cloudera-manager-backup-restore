#!/bin/bash
set -euo pipefail
umask 077

DB_HOST="db01.example.com"
DB_PORT="5432"
DB_NAME="scm"
DB_USER="scm"

BACKUP_DIR="/backup/cloudera/database"
RETENTION_DAYS=30

BACKUP_FILE="${BACKUP_DIR}/${DB_NAME}-$(date '+%Y%m%d-%H%M%S').dump"
TMP_FILE="${BACKUP_FILE}.tmp"

mkdir -p "${BACKUP_DIR}"
trap 'rm -f "${TMP_FILE}"' EXIT

# Password는 ~/.pgpass에서 읽는다.
pg_dump -h "${DB_HOST}" -p "${DB_PORT}" -U "${DB_USER}" -d "${DB_NAME}" \
    --format=custom --no-password --file="${TMP_FILE}"

# 전체 데이터를 읽어 손상 여부를 확인한다.
pg_restore --file=/dev/null "${TMP_FILE}"

mv "${TMP_FILE}" "${BACKUP_FILE}"

# 백업이 성공한 경우에만 오래된 백업을 삭제한다.
find "${BACKUP_DIR}" -maxdepth 1 -type f -name "${DB_NAME}-*.dump" \
    -mtime "+${RETENTION_DAYS}" -delete

echo "$(date '+%F %T') Backup completed: ${BACKUP_FILE}"
