-- Роль и база Gitea, идемпотентно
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

ALTER DATABASE :'gitea_db' OWNER TO :'gitea_user';
GRANT ALL PRIVILEGES ON DATABASE :'gitea_db' TO :'gitea_user';
REVOKE ALL ON DATABASE :'gitea_db' FROM PUBLIC;
