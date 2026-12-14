# Cloudera Manager PostgreSQL Database Backup & Restore

## 목차

- [1. 개요](#1-개요)
- [2. DB 접속 정보 확인](#2-db-접속-정보-확인)
- [3. 사전 준비](#3-사전-준비)
- [4. Backup](#4-backup)
- [5. Backup 검증](#5-backup-검증)
- [6. 자동 Backup](#6-자동-backup)
- [7. Restore](#7-restore)
- [8. 함께 백업할 항목](#8-함께-백업할-항목)
- [9. 주의 사항](#9-주의-사항)

---

## 1. 개요

Cloudera Manager는 Cluster, Host, Service, Role, Configuration, 사용자, 명령 실행 이력 등의 정보를 Database에 저장한다. 이 문서는 해당 Database로 PostgreSQL을 사용하는 환경에서 `pg_dump`로 백업하고 `pg_restore`로 복원하는 방법을 설명한다.

REST API를 이용한 Configuration 백업은 [README.md](README.md)를 참고한다. 두 백업은 서로를 대체하지 않으므로 함께 보관하는 것을 권장한다.

| 구분 | API Export | PostgreSQL Backup |
|---|---|---|
| 대상 | Deployment Configuration | Cloudera Manager Database 전체 |
| 결과물 | JSON | PostgreSQL dump |
| 민감 정보 | 설정에 따라 REDACTED 처리 | 그대로 포함 |
| 복원 조건 | Cloudera Manager가 기동 중이어야 함 | Cloudera Manager Server를 중지해야 함 |
| 주 용도 | 구성 비교, 구성 복원 | 장애 복구, Upgrade 실패 시 원복 |

이 문서의 예제는 다음 값을 사용한다. 실제 환경에 맞게 변경한다.

| 항목 | 예제 값 |
|---|---|
| DB Host | `db01.example.com` |
| DB Port | `5432` |
| DB 이름 | `scm` |
| DB 사용자 | `scm` |
| 백업 경로 | `/backup/cloudera/database` |

---

## 2. DB 접속 정보 확인

Cloudera Manager Server 호스트에서 접속 정보를 확인한다.

```bash
sudo grep -v password /etc/cloudera-scm-server/db.properties
```

예:

```text
com.cloudera.cmf.db.type=postgresql
com.cloudera.cmf.db.host=db01.example.com:5432
com.cloudera.cmf.db.name=scm
com.cloudera.cmf.db.user=scm
com.cloudera.cmf.db.setupType=EXTERNAL
```

`db.host`에 Port가 없으면 PostgreSQL 기본 Port인 `5432`를 사용한다. Password는 같은 파일의 `com.cloudera.cmf.db.password`에서 확인할 수 있다.

### Embedded PostgreSQL을 사용하는 경우

`setupType`이 `EMBEDDED`이면 Cloudera Manager에 포함된 PostgreSQL을 사용하는 환경이다. 백업 명령은 동일하지만 다음 사항이 다르다.

- 기본 Port는 `7432`이다.
- Database 서비스 이름은 `cloudera-scm-server-db`이다.
- 백업 및 복원 중에도 `cloudera-scm-server-db`는 기동되어 있어야 한다.

Embedded PostgreSQL은 운영 환경 용도로 권장되지 않는다.

---

## 3. 사전 준비

### 3.1 pg_dump 버전 확인

`pg_dump`의 Major Version은 PostgreSQL Server와 같거나 높아야 한다. 낮으면 백업이 실패한다.

```bash
pg_dump --version
psql -h db01.example.com -p 5432 -U scm -d scm -c "SHOW server_version;"
```

### 3.2 Password 파일 생성

명령행이나 Script에 Password를 적지 않도록 백업을 실행하는 OS 사용자의 홈 디렉터리에 `~/.pgpass`를 만든다.

```text
db01.example.com:5432:scm:scm:<password>
```

형식은 `host:port:database:user:password`이다. Password에 `:` 또는 `\`가 있으면 앞에 `\`를 붙인다.

```bash
chmod 600 ~/.pgpass
```

권한이 `600`보다 넓으면 이 파일은 무시된다.

### 3.3 백업 디렉터리 생성

```bash
install -d -m 700 /backup/cloudera/database
```

### 3.4 DB 크기 확인

```bash
psql -h db01.example.com -U scm -d scm \
  -c "SELECT pg_size_pretty(pg_database_size('scm'));"
df -h /backup/cloudera/database
```

---

## 4. Backup

### 4.1 온라인 백업

`pg_dump`는 시작 시점의 일관된 Snapshot을 백업하므로 Cloudera Manager를 중지하지 않고 실행할 수 있다. 정기 백업에 적합하다.

```bash
umask 077

pg_dump -h db01.example.com -p 5432 -U scm -d scm \
  --format=custom --no-password \
  --file="/backup/cloudera/database/scm-$(date '+%Y%m%d-%H%M%S').dump"
```

Custom Format(`--format=custom`)은 압축되며 `pg_restore`로 복원한다.

### 4.2 Cloudera Manager 중지 후 백업

Upgrade나 Database 이전 직전에는 백업 이후의 변경이 유실되지 않도록 Cloudera Manager를 중지하고 백업한다.

1. 실행 중인 Command가 없는지 확인한다.
2. Cloudera Manager UI에서 Cloudera Management Service를 중지한다.
3. Cloudera Manager Server를 중지한다.

   ```bash
   sudo systemctl stop cloudera-scm-server
   ```

4. [4.1](#41-온라인-백업)의 `pg_dump` 명령을 실행하고 [5. Backup 검증](#5-backup-검증)을 수행한다.
5. 계획한 작업을 진행한다. 백업만 하는 경우에는 다시 기동하고, UI에서 Cloudera Management Service도 시작한다.

   ```bash
   sudo systemctl start cloudera-scm-server
   ```

Cloudera Manager Server를 중지해도 Cluster의 서비스는 계속 동작한다. 다만 그동안 관리와 모니터링 기능은 사용할 수 없다.

### 4.3 Role 백업

`pg_dump`에는 PostgreSQL Role(사용자)이 포함되지 않는다. PostgreSQL 서버를 새로 구축하는 상황에 대비하여 PostgreSQL 호스트에서 관리자 계정으로 별도 백업한다.

```bash
umask 077
sudo -u postgres pg_dumpall --globals-only \
  > "/backup/cloudera/database/globals-$(date '+%Y%m%d-%H%M%S').sql"
```

이 파일에는 Role의 Password Hash가 포함된다.

---

## 5. Backup 검증

파일의 목차를 읽을 수 있는지 확인한다.

```bash
pg_restore --list scm-20261215-020000.dump | head -20
```

`--list`는 목차만 확인하므로 데이터 손상까지 검출하지는 못한다. 전체 데이터를 읽어 확인하려면 다음과 같이 실행한다.

```bash
pg_restore --file=/dev/null scm-20261215-020000.dump && echo OK
```

가장 확실한 방법은 실제 복원이다. 정기적으로 운영 DB와 분리된 PostgreSQL에 복원해 본다.

```bash
createdb -h testdb.example.com -U postgres -T template0 -E UTF8 scm_verify

pg_restore -h testdb.example.com -U postgres -d scm_verify \
  --no-owner --no-privileges --exit-on-error \
  scm-20261215-020000.dump

psql -h testdb.example.com -U postgres -d scm_verify \
  -c "SELECT count(*) FROM hosts;" \
  -c "SELECT count(*) FROM services;"

dropdb -h testdb.example.com -U postgres scm_verify
```

---

## 6. 자동 Backup

### 6.1 Script

`/opt/scripts/cm-db-backup.sh`:

```bash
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
```

백업 또는 검증이 실패하면 Script는 0이 아닌 값으로 종료되고 기존 백업은 삭제되지 않는다.

```bash
chmod 700 /opt/scripts/cm-db-backup.sh
```

### 6.2 Cron 등록

`~/.pgpass`를 만든 사용자의 Crontab에 등록한다. 매주 일요일 02:00에 실행하는 예이다.

```cron
0 2 * * 0 /opt/scripts/cm-db-backup.sh backup >> /var/log/cm-db-backup.log 2>&1
```

Cron은 `PATH`가 제한적이므로 `pg_dump`를 찾지 못하면 Script에 PostgreSQL 실행 파일 경로를 추가한다.

---

## 7. Restore

> 주의  
> 복원하면 백업 이후의 Cloudera Manager 변경 사항은 사라진다.  
> 백업 당시와 같은 버전의 Cloudera Manager에서 복원한다. Upgrade 이후 원복하는 경우에는 Cloudera Manager 패키지도 이전 버전으로 되돌려야 한다.

### 7.1 Cloudera Manager 중지

가능하면 UI에서 Cloudera Management Service를 먼저 중지한 후 Server를 중지한다.

```bash
sudo systemctl stop cloudera-scm-server
```

### 7.2 기존 DB 보존

기존 DB를 삭제하지 않고 이름을 변경하면 복원에 실패했을 때 되돌릴 수 있다. PostgreSQL 관리자 계정으로 실행한다.

```bash
psql -h db01.example.com -U postgres -d postgres
```

남아 있는 접속이 있는지 확인한다. 접속이 있으면 이름을 변경할 수 없으므로 해당 프로그램을 먼저 종료한다.

```sql
SELECT pid, usename, client_addr, application_name
FROM pg_stat_activity
WHERE datname = 'scm';
```

기존 DB의 이름을 변경하고 빈 DB를 만든다.

```sql
ALTER DATABASE scm RENAME TO scm_before_restore;
CREATE DATABASE scm OWNER scm ENCODING 'UTF8' TEMPLATE template0;
```

새 PostgreSQL 서버에 복원하는 경우에는 이름 변경 대신 `scm` Role을 먼저 만든다. `\password`는 Password를 화면과 이력에 남기지 않고 입력받는다.

```sql
CREATE ROLE scm LOGIN;
\password scm
CREATE DATABASE scm OWNER scm ENCODING 'UTF8' TEMPLATE template0;
```

### 7.3 복원

```bash
pg_restore -h db01.example.com -p 5432 -U scm -d scm \
  --no-owner --no-privileges --single-transaction \
  /backup/cloudera/database/scm-20261215-020000.dump
```

`--single-transaction`을 사용하면 중간에 오류가 발생했을 때 전체가 취소된다. 복원 후 통계 정보를 갱신한다.

```bash
psql -h db01.example.com -U scm -d scm -c "ANALYZE;"
```

시스템 카탈로그에 대해 `permission denied to analyze` 경고가 표시될 수 있으나, 일반 사용자로 실행했기 때문이므로 무시해도 된다.

### 7.4 접속 정보 변경

DB Host, 이름, 사용자, Password가 바뀐 경우에만 `/etc/cloudera-scm-server/db.properties`를 수정한다.

### 7.5 기동 및 확인

```bash
sudo systemctl start cloudera-scm-server
sudo tail -f /var/log/cloudera-scm-server/cloudera-scm-server.log
```

로그에 `Started Jetty server`가 표시되면 UI에 접속하여 다음을 확인한다.

- 모든 Host의 Heartbeat가 정상인지
- Cluster, Service, Role 구성이 백업 시점과 일치하는지
- Configuration Staleness 표시가 예상한 범위인지
- Cloudera Management Service를 시작한 후 Health 상태가 정상인지

### 7.6 복원 실패 시 원복

Cloudera Manager Server를 중지하고 이름을 되돌린다.

```sql
ALTER DATABASE scm RENAME TO scm_restore_failed;
ALTER DATABASE scm_before_restore RENAME TO scm;
```

복원 결과를 충분히 확인한 후에 보존해 둔 `scm_before_restore`를 삭제한다.

---

## 8. 함께 백업할 항목

`scm` Database만으로 전체 환경을 복구할 수는 없다.

| 항목 | 내용 |
|---|---|
| `/etc/cloudera-scm-server` | `db.properties` 등 Cloudera Manager Server 설정 |
| `/etc/default/cloudera-scm-server` | JVM Option |
| `/var/lib/cloudera-scm-server` | Server 상태 정보, Auto-TLS 사용 시 인증서 관련 파일(기본 경로) |
| Reports Manager DB | Cloudera Management Service가 사용하는 Database |
| 서비스별 DB | Hive Metastore, Ranger, Hue, Oozie 등 |
| PostgreSQL 설정 | `postgresql.conf`, `pg_hba.conf` |

다른 Database가 PostgreSQL에 있다면 DB 이름과 사용자만 바꾸어 같은 방법으로 백업한다. 서비스별 DB를 복원할 때는 해당 서비스를 먼저 중지해야 한다.

---

## 9. 주의 사항

- **보안:** dump에는 Password 등의 민감 정보가 포함될 수 있다. 파일 권한을 `600`으로 제한하고 암호화하여 보관한다.
- **보관 위치:** PostgreSQL 서버와 다른 장비에도 사본을 보관한다.
- **백업 시점:** 정기 백업 외에 Cloudera Manager 또는 Runtime Upgrade, 대규모 설정 변경, Host나 Service 추가 및 삭제 전에 백업한다.
- **복구 시점:** `pg_dump`는 백업 시점으로만 복원할 수 있다. 임의 시점 복구가 필요하면 `pg_basebackup`과 WAL Archiving을 이용한 PITR 구성을 검토한다.
- **DB 직접 수정 금지:** Cloudera Manager Database의 데이터를 SQL로 직접 수정하지 않는다.
