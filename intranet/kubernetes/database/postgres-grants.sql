\set ON_ERROR_STOP on

BEGIN;

DO $guard$
BEGIN
  IF current_database() <> 'signalecho_dev' THEN
    RAISE EXCEPTION 'Connect to the reserved signalecho_dev database before applying grants';
  END IF;

  IF (
    SELECT count(*) FROM pg_roles
    WHERE rolname IN ('signalecho_dev_migration', 'signalecho_dev_runtime')
      AND rolcanlogin AND NOT (rolsuper OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls)
  ) <> 2 THEN
    RAISE EXCEPTION 'The two development login roles must exist without administrative privileges';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_auth_members
    WHERE member IN ('signalecho_dev_migration'::regrole, 'signalecho_dev_runtime'::regrole)
  ) THEN
    RAISE EXCEPTION 'The development login roles must not inherit other roles';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_database
    WHERE datdba IN ('signalecho_dev_migration'::regrole, 'signalecho_dev_runtime'::regrole)
  ) THEN
    RAISE EXCEPTION 'The development login roles must not own databases';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_namespace
    WHERE nspname = 'signalecho_community' AND nspowner <> 'signalecho_dev_migration'::regrole
  ) THEN
    RAISE EXCEPTION 'The existing community schema is not owned by the development migration role';
  END IF;
END
$guard$;

REVOKE ALL ON DATABASE signalecho_dev FROM PUBLIC;
GRANT CONNECT, CREATE ON DATABASE signalecho_dev TO signalecho_dev_migration;
GRANT CONNECT ON DATABASE signalecho_dev TO signalecho_dev_runtime;

CREATE SCHEMA IF NOT EXISTS signalecho_community AUTHORIZATION signalecho_dev_migration;
REVOKE ALL ON SCHEMA signalecho_community FROM PUBLIC;
GRANT USAGE ON SCHEMA signalecho_community TO signalecho_dev_runtime;

ALTER DEFAULT PRIVILEGES FOR ROLE signalecho_dev_migration IN SCHEMA signalecho_community
  GRANT SELECT, INSERT, UPDATE ON TABLES TO signalecho_dev_runtime;

DO $verify$
BEGIN
  IF has_database_privilege('signalecho_dev_runtime', 'signalecho_dev', 'CREATE')
     OR has_schema_privilege('signalecho_dev_runtime', 'signalecho_community', 'CREATE') THEN
    RAISE EXCEPTION 'The development runtime role has unexpected create privileges';
  END IF;

  IF to_regclass('signalecho_community.alerts') IS NOT NULL THEN
    IF EXISTS (
      SELECT 1 FROM pg_class WHERE oid = 'signalecho_community.alerts'::regclass
        AND relowner <> 'signalecho_dev_migration'::regrole
    ) THEN
      RAISE EXCEPTION 'The existing alerts table is not owned by the development migration role';
    END IF;

    IF has_table_privilege('signalecho_dev_runtime', 'signalecho_community.alerts', 'DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN') THEN
      RAISE EXCEPTION 'The development runtime role has unexpected alerts table privileges';
    END IF;

    GRANT SELECT, INSERT, UPDATE ON TABLE signalecho_community.alerts TO signalecho_dev_runtime;
  END IF;
END
$verify$;

COMMIT;
