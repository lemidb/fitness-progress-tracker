-- Audit auth.users references and ensure application-owned references cascade.
-- Supabase-managed auth schema constraints (for example SCIM SET NULL) are left intact.
BEGIN;

SELECT
    source_ns.nspname AS schema_name,
    source_table.relname AS table_name,
    constraint_row.conname AS constraint_name,
    pg_get_constraintdef(constraint_row.oid) AS definition
FROM pg_constraint AS constraint_row
JOIN pg_class AS source_table ON source_table.oid = constraint_row.conrelid
JOIN pg_namespace AS source_ns ON source_ns.oid = source_table.relnamespace
WHERE constraint_row.contype = 'f'
  AND constraint_row.confrelid = 'auth.users'::regclass
ORDER BY source_ns.nspname, source_table.relname, constraint_row.conname;

DO $$
DECLARE
    foreign_key RECORD;
    definition TEXT;
BEGIN
    FOR foreign_key IN
        SELECT constraint_row.oid, source_ns.nspname, source_table.relname, constraint_row.conname
        FROM pg_constraint AS constraint_row
        JOIN pg_class AS source_table ON source_table.oid = constraint_row.conrelid
        JOIN pg_namespace AS source_ns ON source_ns.oid = source_table.relnamespace
        WHERE constraint_row.contype = 'f'
          AND constraint_row.confrelid = 'auth.users'::regclass
          AND source_ns.nspname = 'public'
          AND constraint_row.confdeltype <> 'c'
    LOOP
        definition := pg_get_constraintdef(foreign_key.oid);
        IF definition ~* ' ON DELETE ' THEN
            definition := regexp_replace(
                definition,
                ' ON DELETE (NO ACTION|RESTRICT|CASCADE|SET NULL|SET DEFAULT)( \([^)]*\))?',
                ' ON DELETE CASCADE',
                'i'
            );
        ELSE
            definition := definition || ' ON DELETE CASCADE';
        END IF;

        EXECUTE format(
            'ALTER TABLE %I.%I DROP CONSTRAINT %I',
            foreign_key.nspname,
            foreign_key.relname,
            foreign_key.conname
        );
        EXECUTE format(
            'ALTER TABLE %I.%I ADD CONSTRAINT %I %s',
            foreign_key.nspname,
            foreign_key.relname,
            foreign_key.conname,
            definition
        );
    END LOOP;
END
$$;

COMMIT;
