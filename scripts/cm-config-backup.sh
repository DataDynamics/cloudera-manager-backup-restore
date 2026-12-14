#!/bin/bash

CM_HOST="cm01.example.com"
CM_PORT="7183"

# CM_USER, CM_PASSWORD를 읽는다. (README.md 30번 참고)
source /root/.cm-credentials || exit 1

API_VERSION=$(curl -ks \
    -u "${CM_USER}:${CM_PASSWORD}" \
    "https://${CM_HOST}:${CM_PORT}/api/version")

BACKUP_ROOT="/backup/cloudera/configuration"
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
