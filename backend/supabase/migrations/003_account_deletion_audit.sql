-- =============================================================================
-- El Mercadito (app_mercadito) — Migración 003: Auditoría Legal sin PII para
-- Eliminación Definitiva de Cuentas (Cláusula 15 Términos y Política Privacidad)
-- Motor: Supabase PostgreSQL 17
-- =============================================================================

CREATE TABLE IF NOT EXISTS private.account_deletion_audit (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    deleted_user_id UUID NOT NULL,
    auth_provider TEXT NOT NULL DEFAULT 'email',
    deleted_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE private.account_deletion_audit ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.account_deletion_audit FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.auth_record_account_deletion(
    p_user_id UUID,
    p_auth_provider TEXT DEFAULT 'email'
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    IF p_user_id IS NULL THEN
        RAISE EXCEPTION 'p_user_id cannot be null';
    END IF;

    INSERT INTO private.account_deletion_audit (
        deleted_user_id,
        auth_provider,
        deleted_at
    )
    VALUES (
        p_user_id,
        COALESCE(NULLIF(trim(p_auth_provider), ''), 'email'),
        now()
    );
END;
$$;

REVOKE ALL ON FUNCTION public.auth_record_account_deletion(UUID, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.auth_record_account_deletion(UUID, TEXT) TO service_role;
