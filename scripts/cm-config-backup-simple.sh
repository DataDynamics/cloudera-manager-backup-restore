#!/bin/bash

CM_HOST="cm01.example.com"
CM_PORT="7183"
CM_USER="admin"
CM_PASSWORD="password"

API_VERSION="v49"

BACKUP_DIR="/backup/cloudera-manager"

usage() {
    cat <<USAGE
Cloudera Manager Configuration을 API로 백업한다. (간단한 예제)

사용법:
  $(basename "$0") backup    백업을 실행한다.
  $(basename "$0") --help    도움말을 출력한다.

현재 설정 (스크립트 상단의 변수에서 변경):
  Cloudera Manager : https://${CM_HOST}:${CM_PORT} (API ${API_VERSION})
  백업 경로        : ${BACKUP_DIR}

인증 정보: 스크립트의 CM_USER, CM_PASSWORD
USAGE
}

case "${1:-}" in
    backup) ;;
    -h|--help) usage; exit 0 ;;
    "") usage >&2; exit 1 ;;
    *) echo "ERROR: Unknown command: $1" >&2; usage >&2; exit 1 ;;
esac

DATE=$(date '+%Y%m%d-%H%M%S')

BACKUP_FILE="${BACKUP_DIR}/cm-deployment-${DATE}.json"

mkdir -p "${BACKUP_DIR}"

curl --fail --silent --show-error \
    -u "${CM_USER}:${CM_PASSWORD}" \
    "https://${CM_HOST}:${CM_PORT}/api/${API_VERSION}/cm/deployment" \
    -o "${BACKUP_FILE}"

if [ $? -ne 0 ]; then
    echo "ERROR: Cloudera Manager configuration backup failed."
    exit 1
fi

if ! jq empty "${BACKUP_FILE}" >/dev/null 2>&1; then
    echo "ERROR: Invalid JSON file."
    exit 1
fi

chmod 600 "${BACKUP_FILE}"

echo "Backup completed:"
echo "${BACKUP_FILE}"
