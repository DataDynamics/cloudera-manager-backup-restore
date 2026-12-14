#!/bin/bash

CM_HOST="cm01.example.com"
CM_PORT="7183"
BACKUP_ROOT="/backup/cloudera/configuration"

usage() {
    cat <<USAGE
Cloudera Manager Configuration을 API로 백업한다.

사용법:
  $(basename "$0") backup    백업을 실행한다.
  $(basename "$0") --help    도움말을 출력한다.

현재 설정 (스크립트 상단의 변수에서 변경):
  Cloudera Manager : https://${CM_HOST}:${CM_PORT}
  백업 경로        : ${BACKUP_ROOT}/YYYYMMDD

인증 정보: /root/.cm-credentials (CM_USER, CM_PASSWORD)
USAGE
}

case "${1:-}" in
    backup) ;;
    -h|--help) usage; exit 0 ;;
    "") usage >&2; exit 1 ;;
    *) echo "ERROR: Unknown command: $1" >&2; usage >&2; exit 1 ;;
esac

# CM_USER, CM_PASSWORD를 읽는다. (README.md 30번 참고)
source /root/.cm-credentials || exit 1

API_VERSION=$(curl -ks \
    -u "${CM_USER}:${CM_PASSWORD}" \
    "https://${CM_HOST}:${CM_PORT}/api/version")

DATE=$(date '+%Y%m%d')
TIME=$(date '+%H%M%S')

BACKUP_DIR="${BACKUP_ROOT}/${DATE}"
BACKUP_FILE="${BACKUP_DIR}/cm-deployment-${TIME}.json"

mkdir -p "${BACKUP_DIR}"

curl --fail --silent --show-error \
    -k \
    -u "${CM_USER}:${CM_PASSWORD}" \
    "https://${CM_HOST}:${CM_PORT}/api/${API_VERSION}/cm/deployment" \
    -o "${BACKUP_FILE}"

if ! jq empty "${BACKUP_FILE}" >/dev/null 2>&1; then

    echo "[ERROR] Invalid JSON"
    rm -f "${BACKUP_FILE}"

    exit 1
fi

chmod 600 "${BACKUP_FILE}"

REDACTED_COUNT=$(grep -o 'REDACTED' "${BACKUP_FILE}" | wc -l)

echo "Backup: ${BACKUP_FILE}"
echo "REDACTED count: ${REDACTED_COUNT}"
