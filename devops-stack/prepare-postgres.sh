#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"
source .env

run_psql() {
    docker run --rm -i \
        -e PGPASSWORD="$POSTGRES_PASSWORD" \
        postgres:16 psql \
        -h "$POSTGRES_HOST" -p "$POSTGRES_PORT" \
        -U "$POSTGRES_SUPERUSER" -d postgres -v ON_ERROR_STOP=1 "$@"
}

echo "==> Проверка соединения с Postgres Pro ${POSTGRES_HOST}:${POSTGRES_PORT}"
run_psql -c "SELECT version();"

echo "==> Создание роли и базы для Gitea, проверка прав SonarQube"
run_psql \
    -v gitea_user="$GITEA_DB_USER" \
    -v gitea_pass="$GITEA_DB_PASSWORD" \
    -v gitea_db="$GITEA_DB_NAME" \
    -v sonar_db="$SONAR_DB_NAME" \
    -v sonar_user="$SONAR_DB_USER" \
    -f - <<'SQL'
DO $$
DECLARE
    g_user TEXT := :'gitea_user';
    g_pass TEXT := :'gitea_pass';
BEGIN
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = g_user) THEN
        EXECUTE format('CREATE ROLE %I LOGIN PASSWORD %L', g_user, g_pass);
    ELSE
        EXECUTE format('ALTER ROLE %I PASSWORD %L', g_user, g_pass);
    END IF;
END $$;

SELECT 'CREATE DATABASE ' || quote_ident(:'gitea_db') ||
       ' OWNER ' || quote_ident(:'gitea_user')
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = :'gitea_db')\gexec

GRANT ALL PRIVILEGES ON DATABASE :'sonar_db' TO :'sonar_user';
GRANT ALL PRIVILEGES ON DATABASE :'gitea_db' TO :'gitea_user';
SQL

echo "==> Готово. Базы:"
run_psql -c "\l"
