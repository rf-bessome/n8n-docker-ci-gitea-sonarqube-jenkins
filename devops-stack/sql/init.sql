-- Пользователь и база для Gitea (выполняется многократно без ошибок)

DO $$
BEGIN
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = '${GITEA_DB_USER}') THEN
        CREATE ROLE ${GITEA_DB_USER} LOGIN PASSWORD '${GITEA_DB_PASSWORD}';
    ELSE
        ALTER ROLE ${GITEA_DB_USER} PASSWORD '${GITEA_DB_PASSWORD}';
    END IF;
END $$;

SELECT 'CREATE DATABASE ${GITEA_DB_NAME} OWNER ${GITEA_DB_USER}'
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = '${GITEA_DB_NAME}')\gexec

-- Права в существующей базе SonarQube: убедимся, что пользователь может в неё писать
GRANT ALL PRIVILEGES ON DATABASE ${SONAR_DB_NAME} TO ${SONAR_DB_USER};

-- Для Gitea
GRANT ALL PRIVILEGES ON DATABASE ${GITEA_DB_NAME} TO ${GITEA_DB_USER};
