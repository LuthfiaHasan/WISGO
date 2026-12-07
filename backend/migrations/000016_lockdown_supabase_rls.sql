-- 000016_lockdown_supabase_rls.sql
-- Mengunci akses langsung Supabase Data API (PostgREST) dari role anon & authenticated.
-- Backend Go terhubung sebagai role postgres (usebypassrls = true) sehingga tetap berjalan normal.

-- 1. Aktifkan RLS pada seluruh tabel aplikasi di schema public milik role saat ini (kecuali PostGIS spatial_ref_sys).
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

-- 2. Cabut privilege role anon & authenticated pada seluruh objek aplikasi milik current_user di schema public
--    serta kunci default privileges untuk tabel/sequence/function yang dibuat di masa depan.
DO $$
DECLARE
    r TEXT;
    rel RECORD;
    fn RECORD;
BEGIN
    FOREACH r IN ARRAY ARRAY['anon', 'authenticated']
    LOOP
        IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r) THEN
            -- Cabut privilege tabel & view milik current_user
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

            -- Cabut privilege sequence milik current_user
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

            -- Cabut privilege function milik current_user
            FOR fn IN
                SELECT n.nspname, p.proname, pg_get_function_identity_arguments(p.oid) AS args
                FROM pg_proc p
                JOIN pg_namespace n ON n.oid = p.pronamespace
                WHERE n.nspname = 'public'
                  AND pg_get_userbyid(p.proowner) = current_user
            LOOP
                EXECUTE format('REVOKE ALL PRIVILEGES ON FUNCTION %I.%I(%s) FROM %I', fn.nspname, fn.proname, fn.args, r);
            END LOOP;

            -- Cabut privilege schema public (jika current_user memiliki hak)
            BEGIN
                EXECUTE format('REVOKE ALL PRIVILEGES ON SCHEMA public FROM %I', r);
            EXCEPTION WHEN insufficient_privilege THEN
                RAISE NOTICE 'Skip REVOKE ON SCHEMA public for role % (insufficient_privilege)', r;
            END;

            -- Kunci default privileges untuk objek baru di masa depan
            EXECUTE format('ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE ALL ON TABLES FROM %I', r);
            EXECUTE format('ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE ALL ON SEQUENCES FROM %I', r);
            EXECUTE format('ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE ALL ON FUNCTIONS FROM %I', r);
        END IF;
    END LOOP;
END
$$;
