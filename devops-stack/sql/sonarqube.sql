-- Инициализация окружения SonarQube.
-- Схему таблиц SonarQube создаёт сам при первом старте — здесь её НЕТ и быть не должно.
-- Скрипт идемпотентен: если база/роль уже есть, ошибки не будет.
-- Переменные подставляются через psql -v (см. prepare-postgres.sh)

-- 1. Роль sonar
DO $$
DECLARE
    s_user TEXT := :'sonar_user';
    s_pass TEXT := :'sonar_pass';
BEGIN
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = s_user) THEN
        EXECUTE format('CREATE ROLE %I LOGIN PASSWORD %L', s_user, s_pass);
    ELSE
        EXECUTE format('ALTER ROLE %I PASSWORD %L', s_user, s_pass);
    END IF;
END $$;

-- 2. База: если её нет — создаём в UTF8 (у Postgres Pro локаль кластера может быть иной,
--    поэтому явно задаём template0 + C, иначе SonarQube может ругнуться на кодировку)
SELECT 'CREATE DATABASE ' || quote_ident(:'sonar_db') ||
       ' OWNER ' || quote_ident(:'sonar_user') ||
       ' ENCODING ''UTF8'' TEMPLATE template0 LC_COLLATE ''C'' LC_CTYPE ''C'''
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = :'sonar_db')\gexec

-- 3. Владелец базы — строго sonar (на случай, если базу создал кто-то другой)
ALTER DATABASE :'sonar_db' OWNER TO :'sonar_user';

-- 4. Права: доступ только для владельца, у остальных убрать connect
REVOKE ALL ON DATABASE :'sonar_db' FROM PUBLIC;
GRANT ALL PRIVILEGES ON DATABASE :'sonar_db' TO :'sonar_user';
