#!/bin/bash

CM_HOST="cm01.example.com"
CM_PORT="7183"
CM_USER="admin"
CM_PASSWORD="password"

API_VERSION="v49"

BACKUP_DIR="/backup/cloudera-manager"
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
