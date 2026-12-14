#!/bin/bash
set -euo pipefail
umask 077

DB_HOST="db01.example.com"
DB_PORT="5432"
DB_NAME="scm"
DB_USER="scm"

BACKUP_DIR="/backup/cloudera/database"
RETENTION_DAYS=30

usage() {
    cat <<USAGE
Cloudera Manager PostgreSQL Database를 백업한다.

사용법:
  $(basename "$0") backup    백업을 실행한다.
  $(basename "$0") --help    도움말을 출력한다.

현재 설정 (스크립트 상단의 변수에서 변경):
  Database  : ${DB_USER}@${DB_HOST}:${DB_PORT}/${DB_NAME}
  백업 경로 : ${BACKUP_DIR}
  보관 기간 : ${RETENTION_DAYS}일 (지난 백업은 삭제)

인증 정보: ~/.pgpass
USAGE
}

case "${1:-}" in
    backup) ;;
    -h|--help) usage; exit 0 ;;
    "") usage >&2; exit 1 ;;
    *) echo "ERROR: Unknown command: $1" >&2; usage >&2; exit 1 ;;
esac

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
