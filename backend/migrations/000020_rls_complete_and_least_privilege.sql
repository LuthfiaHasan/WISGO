-- 000020_rls_complete_and_least_privilege.sql
-- Mengunci penuh seluruh tabel aplikasi (termasuk tabel pasca-000016: open_trip_organizer_kyc,
-- user_sessions, password_reset_tokens, encrypted_error_logs, sos_news, dll.) agar tidak pernah
-- terekspos melalui Supabase PostgREST Data API (role anon & authenticated).

-- 1. Aktifkan Row Level Security (RLS) pada seluruh tabel aplikasi di schema public
DO $$
DECLARE
    tbl RECORD;
BEGIN
    FOR tbl IN
        SELECT schemaname, tablename
        FROM pg_tables
        WHERE schemaname = 'public'
          AND tableowner = current_user
          AND tablename <> 'spatial_ref_sys'
        ORDER BY tablename
    LOOP
        EXECUTE format('ALTER TABLE %I.%I ENABLE ROW LEVEL SECURITY', tbl.schemaname, tbl.tablename);
    END LOOP;
END
$$;

-- 2. Cabut seluruh privilege role anon & authenticated pada seluruh tabel, sequence, dan function baru
DO $$
DECLARE
    r TEXT;
    rel RECORD;
    fn RECORD;
BEGIN
    FOREACH r IN ARRAY ARRAY['anon', 'authenticated']
    LOOP
        IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r) THEN
            FOR rel IN
                SELECT n.nspname, c.relname
                FROM pg_class c
                JOIN pg_namespace n ON n.oid = c.relnamespace
                WHERE n.nspname = 'public'
                  AND c.relkind IN ('r', 'p', 'v', 'm')
                  AND pg_get_userbyid(c.relowner) = current_user
                  AND c.relname <> 'spatial_ref_sys'
            LOOP
                EXECUTE format('REVOKE ALL PRIVILEGES ON TABLE %I.%I FROM %I', rel.nspname, rel.relname, r);
            END LOOP;

            FOR rel IN
                SELECT n.nspname, c.relname
                FROM pg_class c
                JOIN pg_namespace n ON n.oid = c.relnamespace
                WHERE n.nspname = 'public'
                  AND c.relkind = 'S'
                  AND pg_get_userbyid(c.relowner) = current_user
            LOOP
                EXECUTE format('REVOKE ALL PRIVILEGES ON SEQUENCE %I.%I FROM %I', rel.nspname, rel.relname, r);
            END LOOP;

            FOR fn IN
                SELECT n.nspname, p.proname, pg_get_function_identity_arguments(p.oid) AS args
                FROM pg_proc p
                JOIN pg_namespace n ON n.oid = p.pronamespace
                WHERE n.nspname = 'public'
                  AND pg_get_userbyid(p.proowner) = current_user
            LOOP
                EXECUTE format('REVOKE ALL PRIVILEGES ON FUNCTION %I.%I(%s) FROM %I', fn.nspname, fn.proname, fn.args, r);
            END LOOP;

            EXECUTE format('ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE ALL ON TABLES FROM %I', r);
            EXECUTE format('ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE ALL ON SEQUENCES FROM %I', r);
            EXECUTE format('ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE ALL ON FUNCTIONS FROM %I', r);
        END IF;
    END LOOP;
END
$$;

-- ==============================================================================================
-- PANDUAN DBA PRODUKSI: ROLE LEAST-PRIVILEGE & IP ALLOWLIST (Jalankan sekali via SQL Editor)
-- ==============================================================================================
-- 1) Buat role runtime aplikasi tanpa SUPERUSER/CREATEDB/CREATEROLE/DDL (hanya CRUD):
--    CREATE ROLE wisgo_app_user LOGIN PASSWORD '<GANTI_PASSWORD_ACAK_32_KARAKTER>' NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT BYPASSRLS;
--    GRANT USAGE ON SCHEMA public TO wisgo_app_user;
--    GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO wisgo_app_user;
--    GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO wisgo_app_user;
--    ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO wisgo_app_user;
--    ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT USAGE, SELECT ON SEQUENCES TO wisgo_app_user;
--    REVOKE CREATE ON SCHEMA public FROM wisgo_app_user;
--
-- 2) Kunci akses jaringan hanya ke IP server backend produksi:
--    Buka Supabase Dashboard -> Project Settings -> Database -> Network Restrictions
--    Tambahkan CIDR IP egress server backend (contoh: 203.0.113.10/32) & nonaktifkan 0.0.0.0/0.
-- ==============================================================================================
