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

echo "==> SonarQube: роль, база, права"
run_psql \
    -v sonar_db="$SONAR_DB_NAME" \
    -v sonar_user="$SONAR_DB_USER" \
    -v sonar_pass="$SONAR_DB_PASSWORD" \
    -f sql/sonarqube.sql

echo "==> Gitea: роль, база, права"
run_psql \
    -v gitea_db="$GITEA_DB_NAME" \
    -v gitea_user="$GITEA_DB_USER" \
    -v gitea_pass="$GITEA_DB_PASSWORD" \
    -f sql/gitea.sql

echo "==> Готово. Базы:"
run_psql -c "\l"
