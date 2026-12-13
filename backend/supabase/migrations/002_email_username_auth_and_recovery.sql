-- =============================================================================
-- El Mercadito (app_mercadito) — Migración 002: Registro Correo/Usuario,
-- Confirmación de Correo y Recuperación Segura de Contraseña
-- Motor: Supabase PostgreSQL 17
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Tabla privada de códigos de recuperación (solo accesible por service_role)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS private.user_recovery_codes (
    user_id UUID PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
    code_hash TEXT NOT NULL,
    failed_attempts INT NOT NULL DEFAULT 0,
    locked_until TIMESTAMPTZ NULL,
    rotated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE private.user_recovery_codes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.user_recovery_codes FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_user_recovery_codes_updated_at ON private.user_recovery_codes;
CREATE TRIGGER trg_user_recovery_codes_updated_at
    BEFORE UPDATE ON private.user_recovery_codes
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

-- -----------------------------------------------------------------------------
-- 2. Sincronización automática INSERT y UPDATE desde auth.users -> public.users
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION private.handle_new_auth_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_raw_provider TEXT;
    v_auth_provider TEXT;
    v_google_sub TEXT;
    v_full_name TEXT;
    v_avatar_url TEXT;
    v_username TEXT;
    v_is_synthetic_email BOOLEAN;
    v_public_email TEXT;
    v_is_email_verified BOOLEAN;
BEGIN
    v_raw_provider := lower(COALESCE(NEW.raw_app_meta_data ->> 'provider', 'email'));
    v_is_synthetic_email := COALESCE((NEW.raw_user_meta_data ->> 'is_synthetic_email')::boolean, false)
        OR (NEW.email IS NOT NULL AND NEW.email LIKE '%@username.elmercadito.local');

    v_username := NULLIF(trim(COALESCE(NEW.raw_user_meta_data ->> 'username', '')), '');
    IF v_username IS NOT NULL AND v_username !~ '^[a-zA-Z0-9_]{4,15}$' THEN
        v_username := NULL;
    END IF;

    v_auth_provider := CASE
        WHEN v_raw_provider = 'google' THEN 'google'
        WHEN v_raw_provider = 'username' OR (v_username IS NOT NULL AND v_is_synthetic_email) THEN 'username'
        ELSE 'email'
    END;

    v_public_email := CASE
        WHEN v_auth_provider = 'username' OR v_is_synthetic_email THEN NULL
        ELSE NEW.email
    END;

    v_google_sub := CASE
        WHEN v_auth_provider = 'google' THEN NULLIF(
            COALESCE(NEW.raw_user_meta_data ->> 'provider_id', NEW.raw_user_meta_data ->> 'sub'),
            ''
        )
        ELSE NULL
    END;

    v_full_name := NULLIF(
        trim(COALESCE(NEW.raw_user_meta_data ->> 'full_name', NEW.raw_user_meta_data ->> 'name', '')),
        ''
    );

    v_avatar_url := NULLIF(
        trim(COALESCE(NEW.raw_user_meta_data ->> 'avatar_url', NEW.raw_user_meta_data ->> 'picture', '')),
        ''
    );

    v_is_email_verified := CASE
        WHEN v_auth_provider = 'username' OR v_is_synthetic_email THEN false
        ELSE (NEW.email_confirmed_at IS NOT NULL)
            OR COALESCE((NEW.raw_user_meta_data ->> 'email_verified')::boolean, false)
    END;

    INSERT INTO public.users (
        id,
        auth_provider,
        google_sub,
        full_name,
        email,
        username,
        is_email_verified,
        profile_picture_url
    )
    VALUES (
        NEW.id,
        v_auth_provider,
        v_google_sub,
        v_full_name,
        v_public_email,
        v_username,
        v_is_email_verified,
        v_avatar_url
    )
    ON CONFLICT (id) DO UPDATE SET
        auth_provider = COALESCE(EXCLUDED.auth_provider, public.users.auth_provider),
        google_sub = COALESCE(public.users.google_sub, EXCLUDED.google_sub),
        full_name = COALESCE(public.users.full_name, EXCLUDED.full_name),
        email = COALESCE(EXCLUDED.email, public.users.email),
        username = COALESCE(public.users.username, EXCLUDED.username),
        is_email_verified = public.users.is_email_verified OR EXCLUDED.is_email_verified,
        profile_picture_url = COALESCE(public.users.profile_picture_url, EXCLUDED.profile_picture_url),
        updated_at = now();

    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.handle_new_auth_user() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION private.handle_auth_user_updated()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_is_synthetic_email BOOLEAN;
    v_public_email TEXT;
    v_email_confirmed BOOLEAN;
BEGIN
    v_is_synthetic_email := COALESCE((NEW.raw_user_meta_data ->> 'is_synthetic_email')::boolean, false)
        OR (NEW.email IS NOT NULL AND NEW.email LIKE '%@username.elmercadito.local');

    v_public_email := CASE
        WHEN v_is_synthetic_email THEN NULL
        ELSE NEW.email
    END;

    v_email_confirmed := (NOT v_is_synthetic_email) AND (NEW.email_confirmed_at IS NOT NULL);

    UPDATE public.users
    SET
        email = COALESCE(v_public_email, public.users.email),
        is_email_verified = public.users.is_email_verified OR v_email_confirmed,
        updated_at = now()
    WHERE id = NEW.id;

    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.handle_auth_user_updated() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS on_auth_user_updated ON auth.users;
CREATE TRIGGER on_auth_user_updated
    AFTER UPDATE OF email_confirmed_at, email, raw_user_meta_data, raw_app_meta_data ON auth.users
    FOR EACH ROW EXECUTE FUNCTION private.handle_auth_user_updated();

-- -----------------------------------------------------------------------------
-- 3. RPCs internas restringidas exclusivamente a service_role (Edge Functions)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.auth_lookup_user_for_username(p_username TEXT)
RETURNS TABLE (
    user_id UUID,
    auth_provider TEXT,
    public_email TEXT,
    auth_email TEXT,
    username TEXT
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    RETURN QUERY
    SELECT
        u.id,
        u.auth_provider,
        u.email,
        au.email::TEXT,
        u.username
    FROM public.users u
    JOIN auth.users au ON au.id = u.id
    WHERE lower(u.username) = lower(trim(COALESCE(p_username, '')))
      AND au.deleted_at IS NULL
    LIMIT 1;
END;
$$;

REVOKE ALL ON FUNCTION public.auth_lookup_user_for_username(TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.auth_lookup_user_for_username(TEXT) TO service_role;

CREATE OR REPLACE FUNCTION public.auth_upsert_recovery_code(
    p_user_id UUID,
    p_raw_code TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_clean_code TEXT;
BEGIN
    v_clean_code := upper(regexp_replace(COALESCE(p_raw_code, ''), '[^A-Za-z0-9]', '', 'g'));
    IF length(v_clean_code) < 8 THEN
        RAISE EXCEPTION 'Recovery code too short';
    END IF;

    INSERT INTO private.user_recovery_codes (
        user_id,
        code_hash,
        failed_attempts,
        locked_until,
        rotated_at
    )
    VALUES (
        p_user_id,
        extensions.crypt(v_clean_code, extensions.gen_salt('bf', 10)),
        0,
        NULL,
        now()
    )
    ON CONFLICT (user_id) DO UPDATE SET
        code_hash = EXCLUDED.code_hash,
        failed_attempts = 0,
        locked_until = NULL,
        rotated_at = now(),
        updated_at = now();
END;
$$;

REVOKE ALL ON FUNCTION public.auth_upsert_recovery_code(UUID, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.auth_upsert_recovery_code(UUID, TEXT) TO service_role;

CREATE OR REPLACE FUNCTION public.auth_verify_and_rotate_recovery_code(
    p_username TEXT,
    p_raw_code TEXT,
    p_new_raw_code TEXT
)
RETURNS TABLE (
    ok BOOLEAN,
    user_id UUID,
    reason TEXT,
    locked_until TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_user_id UUID;
    v_auth_provider TEXT;
    v_public_email TEXT;
    v_clean_code TEXT;
    v_clean_new TEXT;
    v_rec private.user_recovery_codes%ROWTYPE;
    v_next_attempts INT;
    v_lock_until TIMESTAMPTZ;
BEGIN
    SELECT u.id, u.auth_provider, u.email
    INTO v_user_id, v_auth_provider, v_public_email
    FROM public.users u
    WHERE lower(u.username) = lower(trim(COALESCE(p_username, '')))
    LIMIT 1;

    IF v_user_id IS NULL THEN
        RETURN QUERY SELECT false, NULL::UUID, 'invalid_credentials'::TEXT, NULL::TIMESTAMPTZ;
        RETURN;
    END IF;

    IF v_public_email IS NOT NULL AND v_auth_provider <> 'username' THEN
        RETURN QUERY SELECT false, v_user_id, 'email_recovery_required'::TEXT, NULL::TIMESTAMPTZ;
        RETURN;
    END IF;

    SELECT *
    INTO v_rec
    FROM private.user_recovery_codes rc
    WHERE rc.user_id = v_user_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RETURN QUERY SELECT false, v_user_id, 'no_recovery_code'::TEXT, NULL::TIMESTAMPTZ;
        RETURN;
    END IF;

    IF v_rec.locked_until IS NOT NULL AND v_rec.locked_until > now() THEN
        RETURN QUERY SELECT false, v_user_id, 'locked'::TEXT, v_rec.locked_until;
        RETURN;
    END IF;

    v_clean_code := upper(regexp_replace(COALESCE(p_raw_code, ''), '[^A-Za-z0-9]', '', 'g'));
    v_clean_new := upper(regexp_replace(COALESCE(p_new_raw_code, ''), '[^A-Za-z0-9]', '', 'g'));

    IF length(v_clean_code) < 8 OR v_rec.code_hash <> extensions.crypt(v_clean_code, v_rec.code_hash) THEN
        v_next_attempts := CASE
            WHEN v_rec.locked_until IS NOT NULL AND v_rec.locked_until <= now() THEN 1
            ELSE v_rec.failed_attempts + 1
        END;
        v_lock_until := CASE
            WHEN v_next_attempts >= 5 THEN now() + interval '15 minutes'
            ELSE NULL
        END;

        UPDATE private.user_recovery_codes
        SET
            failed_attempts = v_next_attempts,
            locked_until = v_lock_until,
            updated_at = now()
        WHERE private.user_recovery_codes.user_id = v_user_id;

        IF v_lock_until IS NOT NULL THEN
            RETURN QUERY SELECT false, v_user_id, 'locked'::TEXT, v_lock_until;
        ELSE
            RETURN QUERY SELECT false, v_user_id, 'invalid_credentials'::TEXT, NULL::TIMESTAMPTZ;
        END IF;
        RETURN;
    END IF;

    IF length(v_clean_new) < 8 THEN
        RAISE EXCEPTION 'New recovery code too short';
    END IF;

    UPDATE private.user_recovery_codes
    SET
        code_hash = extensions.crypt(v_clean_new, extensions.gen_salt('bf', 10)),
        failed_attempts = 0,
        locked_until = NULL,
        rotated_at = now(),
        updated_at = now()
    WHERE private.user_recovery_codes.user_id = v_user_id;

    RETURN QUERY SELECT true, v_user_id, 'ok'::TEXT, NULL::TIMESTAMPTZ;
END;
$$;

REVOKE ALL ON FUNCTION public.auth_verify_and_rotate_recovery_code(TEXT, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.auth_verify_and_rotate_recovery_code(TEXT, TEXT, TEXT) TO service_role;
